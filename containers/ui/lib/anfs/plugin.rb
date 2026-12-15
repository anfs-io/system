# frozen_string_literal: true

module Anfs
  # A ui plugin: pages another package adds to the ui (core AGENTS.md "pcm: containers",
  # container.yml plugins:). A package declares `meta: {ui: {plugin: <dir>}}`; pcm mounts each
  # installed one read-only at /plugins/<source>/<package> and lists them in ANFS_UI_PLUGINS. The
  # directory holds plugin.rb, which calls Anfs::Plugin.define once:
  #
  #   Anfs::Plugin.define("items", label: "Items") do
  #     nav "Items", "/items"
  #     nav "Waiting on you", "/items/waiting", count: -> { ... }   # a number beside it, or nil
  #     routes { |r| r.is { plugin_page("Items", Views::Items::List.new(...)) } }
  #     action("state") { |params| ["chorus", "state", params["id"], params["state"]] }  # nil: 422
  #   end
  #
  # and views/ (Phlex, reloaded in development), public/ (served at /plugins/<name>/: index.js and
  # plugin.css, added to every page when there), spec/. A plugin brings no gems: it uses the ui's.
  # Its routes run in the app (plugin_page, plugin, request); read(tool, *argv) is a tool's --json
  # through the toolkit API (any shape); an action's argv runs as a job (Activity lists it) through
  # the ui's action path (POST /<name>/action: same origin, local unless ANFS_UI_REMOTE_ACTIONS=1).
  class Plugin
    # What a plugin may not be called: the ui's own paths (and every kind's, checked at load)
    RESERVED = %w[stream events jobs up plugins vendor controllers app.js app.css favicon.svg].freeze
    NAME = /\A[a-z][a-z0-9-]*\z/
    # How long a read's answer is kept: a page's reads are not repeated per keystroke. A job's end
    # clears them.
    READ_TTL = 15
    COUNT_TTL = 30

    Nav = Data.define(:label, :path, :count)

    class Error < StandardError; end

    attr_reader :name, :label, :dir, :navs, :actions, :routes_block

    # The plugin a plugin.rb defines, while the loader loads it
    def self.define(name, label:, &)
      loading = Thread.current[:anfs_plugin_loading] or raise Error, "Anfs::Plugin.define outside a plugin load"
      raise Error, "#{loading.dir}: defines a second plugin (#{name})" if loading.plugin

      loading.plugin = new(name, label:, dir: loading.dir, cli: loading.cli).tap { it.instance_eval(&) }
    end

    def initialize(name, label:, dir:, cli: CLI.new)
      raise Error, "plugin name #{name.inspect}: lowercase letters, digits and -" unless NAME.match?(name.to_s)

      @name = name
      @label = label
      @dir = dir
      @cli = cli
      @navs = []
      @actions = {}
      @routes_block = nil
      @mutex = Mutex.new
      @cache = {}
    end

    # The DSL --------------------------------------------------------------------------------------

    def nav(label, path = "/#{name}", count: nil) = @navs << Nav.new(label:, path:, count:)

    def routes(&block) = (@routes_block = block)

    def action(verb, &block) = (@actions[verb.to_s] = block)

    # A tool's --json, parsed (Anfs::Result: rows is the value, any shape), kept READ_TTL seconds
    def read(tool, *argv) = cached([:read, tool, *argv], READ_TTL, keep: :ok?.to_proc) { @cli.read(tool, *argv) }

    # Forget what was read: a command run from here has changed something
    def changed! = @mutex.synchronize { @cache.clear }

    # The hub key its pages follow, and where a job's page links back to
    def key = "plugin:#{name}"
    def back = [home, "Back to #{label}"]

    # The ui's side ----------------------------------------------------------------------------------

    # The argv action verb gives for params, or nil when it refuses them
    def command(verb, params)
      block = @actions[verb.to_s] or return nil
      argv = block.call(params)
      argv if argv.is_a?(Array) && !argv.empty? && argv.all? { it.is_a?(String) && !it.empty? }
    end

    # A nav entry's count, kept COUNT_TTL seconds; nil when it has none or it failed
    def count(nav)
      return unless nav.count

      cached([:count, nav.path], COUNT_TTL) do
        nav.count.call
      rescue StandardError
        nil
      end
    end

    def public_dir = File.join(dir, "public")

    # The assets a page adds when the plugin has them: [index.js, plugin.css]
    def script? = File.file?(File.join(public_dir, "index.js"))
    def stylesheet? = File.file?(File.join(public_dir, "plugin.css"))

    # Where a job started from it goes back to
    def home = navs.first&.path || "/#{name}"

    private

    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    # The block's value, kept ttl seconds under key (when keep says so of it)
    def cached(key, ttl, keep: ->(_) { true })
      @mutex.synchronize do
        hit = @cache[key]
        return hit.last if hit && now - hit.first < ttl
      end
      value = yield
      @mutex.synchronize { @cache[key] = [now, value] } if keep.call(value)
      value
    end
  end

  # The plugins ANFS_UI_PLUGINS lists (colon-separated directories), loaded once at start. One that
  # fails to load is skipped and kept with its error, for the Overview; the ui runs on.
  class Plugins
    Loading = Struct.new(:dir, :cli, :plugin)
    Failure = Data.define(:dir, :error)

    include Enumerable

    attr_reader :failures

    def self.dirs(env = ENV) = env.fetch("ANFS_UI_PLUGINS", "").split(":").map(&:strip).reject(&:empty?)

    # reserved: names a plugin may not take beyond Plugin::RESERVED (the kinds' keys)
    def initialize(dirs = self.class.dirs, reserved: KINDS.keys, cli: CLI.new, reloader: nil)
      @plugins = {}
      @failures = []
      @reserved = reserved
      @cli = cli
      @reloader = reloader
      dirs.each { load_one(it) }
    end

    def [](name) = @plugins[name]
    def each(&) = @plugins.each_value(&)
    def empty? = @plugins.empty?

    private

    def load_one(dir)
      plugin = define(dir)
      clash = (Plugin::RESERVED + @reserved).include?(plugin.name) || @plugins.key?(plugin.name)
      raise Plugin::Error, "the name #{plugin.name} is taken (the ui's or another plugin's)" if clash

      @plugins[plugin.name] = plugin
    rescue StandardError, ScriptError => e
      @failures << Failure.new(dir:, error: "#{e.class}: #{e.message}")
    end

    def define(dir)
      file = File.join(dir, "plugin.rb")
      raise Plugin::Error, "no plugin.rb in #{dir}" unless File.file?(file)

      views(dir)
      loading = Loading.new(dir, @cli, nil)
      Thread.current[:anfs_plugin_loading] = loading
      Kernel.load(file)
      loading.plugin or raise Plugin::Error, "#{file} defines no plugin (Anfs::Plugin.define)"
    ensure
      Thread.current[:anfs_plugin_loading] = nil
    end

    # Its views first, as the ui's: reloaded on change in development (config.ru's Unreloader)
    def views(dir)
      views = File.join(dir, "views")
      return unless File.directory?(views)

      if @reloader
        @reloader.require(views)
      else
        Dir[File.join(views, "**", "*.rb")].each { require it }
      end
    end
  end
end
