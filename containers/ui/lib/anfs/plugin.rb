# frozen_string_literal: true

require_relative "kinds"
require_relative "help"
require_relative "reserved_names"
require_relative "route_names"
require_relative "plugin_navs"
require_relative "plugin_sections"
require_relative "plugin_organizations"
require_relative "plugin_attentions"

module Anfs
  # A ui plugin: pages another package adds to the ui (core AGENTS.md "pcm: containers",
  # container.yml plugins:). A package declares `meta: {ui: {plugin: <dir>}}`; pcm mounts each
  # installed one read-only at /plugins/<source>/<package> and lists them in ANFS_UI_PLUGINS. The
  # directory holds plugin.rb, which calls Anfs::Plugin.define once:
  #
  #   Anfs::Plugin.define("items", label: "Items") do
  #     nav "Items", "/items"
  #     nav "Waiting on you", "/items/waiting", count: -> { ... }   # a number beside it, or nil
  #     nav "Documents", "/docs", section: :work, icon: :docs do     # the rail's entry, its tree
  #       nav "Decisions", "/docs/decisions"                         # a child (any depth)
  #     end
  #     nav "Clusters", "/clusters", section: :toolkit, children: -> { [...] }   # read per page
  #     search "/items/search", label: "Search items"                # the top bar's box: GET ?q=<words>
  #     matcher :item_id, /([a-z]+-[a-z0-9]{4,})/                   # r.is(:item_id) { |id| ... }
  #     path(:item) { |id| "/items/#{id}" }                         # item_path(id)
  #     routes do |r|
  #       r.is { plugin_page("Items", Views::Items::List.new(...)) }
  #       r.is(:item_id) { |id| r.patch { plugin_act("state", id) } }   # PATCH /items/:id, a job
  #     end
  #     action("state") { |params, anfs| anfs.dsm.state(id: params["subject"], state: params["state"]) }  # nil: 422
  #     banner { Anfs::Banner.new(key: "items-stale", text: "...", href: "/items", tone: :warn) }  # or nil
  #     branch("units") { |r| r.get(:unit) { |unit| plugin_page(unit, ...) } }   # /units/...
  #     space_section("Records") { |space| Views::Items::SpaceSection.new(...) }   # or nil: none
  #     organization_pages "items", "units"                         # /<org>/items/...: its routes again
  #   end
  #
  # A plugin's routes run under its prefix (/<name>); branch(<name>) mounts another top-level
  # resource of its own (the Roda conventions: a resource with a page of its own is a top-level
  # path, /units/:unit, not /items/units/:unit), under the same rules as a plugin's name: not the
  # ui's, a kind's or another plugin's (or its branch's).
  #
  # Its matchers and paths are Roda's (symbol_matchers, path: Plugins#mount registers them on the
  # app), so its routes match by name (r.is :item_id) and build URLs as item_path(id); its views
  # reach the same through their context (context[:app].item_path(id)), and what it computes
  # outside a request (an attention's lines) through paths (paths.item_path(id)): one definition.
  # A matcher's or path's name is the plugin's own: another plugin's, or Roda's (d, w, rest), is
  # refused as a taken branch is.
  #
  # Inside an organisation (anfs-ky0g6): organization_pages names the prefixes (its name, its
  # branches) that answer under /<org>/ as well, the same routes run with the app's organization
  # set (an Anfs::Organizations::Organization; nil at the top), so its reads keep to the
  # organisation's resources and its paths (built in the app) start with /<org>. Its navs under
  # those prefixes are the organisation's rail entries, each path under /<org>; an attention block
  # that takes an argument is given the organisation (nil: every one's) for its Home.
  #
  # and views/ (reloaded in development, as are plugin.rb and lib/: Plugins#refresh), public/
  # (served at /plugins/<name>/: index.js and
  # plugin.css, added to every page when there), test/. A plugin brings no gems: it uses the ui's.
  # Its routes run in the app (plugin_page, plugin, request); read { |anfs| anfs.dsm.list(...) } is
  # a method's result through the toolkit API (any shape: the SDK's typed methods; a stack tool's by
  # name, read("tool.group.verb", key: value)); a write is a route of its own (PATCH, POST, DELETE on
  # the resource) that calls plugin_act(verb, subject): the action's request runs as a job (its page
  # /commands/<id>), with the ui's checks (same origin, the CSRF token, local unless ANFS_UI_REMOTE_ACTIONS=1).
  class Plugin
    include RouteNames
    include PluginBanners
    include PluginNavs
    include PluginSections
    include PluginOrganizations
    include PluginAttentions

    # What a plugin may not be called: the ui's own paths (and every kind's, checked at load)
    # beyond the kernel's reserved-names (the top level's: Anfs::ReservedNames): Admin's and an
    # organisation's own pages (/admin/system, /<org>/spaces, /<org>/blueprints), where its pages are
    RESERVED = %w[system events spaces blueprints targets app.js app.css favicon.svg].freeze
    NAME = /\A[a-z][a-z0-9-]*\z/
    # How long a read's result is kept: a page's reads are not repeated per keystroke. A job's end
    # clears them. Past its time and within STALE_TTL, the result kept is still served and a new one
    # read in the background (stale while revalidate), so a page waits for a tool (dsm list:
    # seconds) only on its first read, never on the ones after it.
    READ_TTL = 15
    COUNT_TTL = 30
    STALE_TTL = 600

    Nav = PluginNavs::Nav
    # What a plugin puts on Home's "needs you": a heading, its page, and the lines (each
    # {text:, href:, note:}: note a short word after it, as an age)
    Attention = Data.define(:label, :path, :rows)
    Line = Data.define(:text, :href, :note) do
      def initialize(text:, href:, note: nil) = super
    end

    class Error < StandardError; end

    attr_reader :name, :label, :dir, :actions, :routes_block

    # The plugin a plugin.rb defines, while the loader loads it
    def self.define(name, label:, &)
      loading = Thread.current[:anfs_plugin_loading] or raise Error, "Anfs::Plugin.define outside a plugin load"
      raise Error, "#{loading.dir}: defines a second plugin (#{name})" if loading.plugin

      loading.plugin = new(name, label:, **loading.to_h.slice(:dir, :rpc, :clock)).tap { it.instance_eval(&) }
    end

    # clock: what its cache's ages are measured on, and its background reads run on (Anfs::Clock)
    def initialize(name, label:, dir:, rpc: RPC.new, clock: Clock::REAL)
      raise Error, "plugin name #{name.inspect}: lowercase letters, digits and -" unless NAME.match?(name.to_s)

      @name = name
      @label = label
      @dir = dir
      @rpc = rpc
      @clock = clock
      @mutex = Mutex.new
      @cache = {} # key => [when, value]
      @entries = []
      @actions = {}
    end

    # Its other top-level resources: {prefix => routes block} (branch)
    def branches = (@branches ||= {})

    # The DSL --------------------------------------------------------------------------------------

    def routes(&block) = (@routes_block = block)

    # Another top-level resource's routes: /<prefix>/..., a block as routes' (the request)
    def branch(prefix, &block)
      raise Error, "branch #{prefix.inspect}: a name other than the plugin's" if !NAME.match?(prefix) || prefix == name

      branches[prefix] = block
    end

    # Every top-level path it answers: its name, then its branches
    def prefixes = [name, *branches.keys]

    def action(verb, &block) = (@actions[verb.to_s] = block)

    # A method's result through the toolkit API (Anfs::Result: rows is the value, any shape), kept
    # READ_TTL seconds under the request: a typed method (read { |anfs| anfs.dsm.list(repo:) }), or
    # any by name (read("tool.group.verb", key: value): a stack tool's)
    def read(method = nil, params = {}, &)
      request = @rpc.request(method, params, &) or raise Error, "#{name}: a read that makes no request"
      cached([:read, request], READ_TTL, keep: :ok?.to_proc) { @rpc.read(request.method, request.params) }
    end

    # Forget what was read: a command run from here has changed something
    def changed! = @mutex.synchronize { @cache.clear }

    # The hub key its pages follow, and where a job's page links back to
    def key = "plugin:#{name}"
    def back = [Anfs.place(nil, home), "Back to #{label}"]

    # The ui's side ----------------------------------------------------------------------------------

    # The request action verb makes for params (its block's typed call, given a client that records
    # it), or nil when it refuses them
    def action_call(verb, params) = (block = @actions[verb.to_s]) && @rpc.request { |anfs| block.call(params, anfs) }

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

    # The block's value, kept ttl seconds under key (when keep says so of it); older, up to
    # STALE_TTL, it is served while the block runs again in the background (once at a time)
    def cached(key, ttl, keep: ->(_) { true }, &block)
      hit = @mutex.synchronize { @cache[key] }
      if hit
        age = @clock.now - hit.first
        return hit.last if age < ttl
        return revalidate(key, keep, block) || hit.last if age < STALE_TTL
      end
      store(key, keep, block.call)
    end

    def store(key, keep, value)
      @mutex.synchronize { @cache[key] = [@clock.now, value] } if keep.call(value)
      value
    end

    # A new value for key, read by a thread; nil (the caller serves the old one)
    def revalidate(key, keep, block)
      # key => true while a thread reads it again
      return if @mutex.synchronize { (@refreshing ||= {})[key].tap { @refreshing[key] = true } }

      @clock.thread do
        store(key, keep, block.call)
      rescue StandardError
        nil
      ensure
        @mutex.synchronize { @refreshing.delete(key) }
      end
      nil
    end
  end

  # The plugins ANFS_UI_PLUGINS lists (colon-separated directories), loaded once at start. One that
  # fails to load is skipped and kept with its error, for the Overview; the ui runs on. In
  # development (a reloader given: config.ru's Unreloader) a plugin's views/ and lib/ reload as the
  # ui's views do, and its plugin.rb is loaded again when it changes (refresh, on every request), so
  # an edit to a plugin never needs a restart.
  class Plugins
    Loading = Struct.new(:dir, :rpc, :clock, :plugin)
    Failure = Data.define(:dir, :error)

    include Enumerable
    include RouteNames::Mount

    attr_reader :failures

    def self.dirs(env = ENV) = env.fetch("ANFS_UI_PLUGINS", "").split(":").map(&:strip).reject(&:empty?)

    # reserved: names a plugin may not take beyond Plugin::RESERVED (the kinds' keys)
    def initialize(dirs = self.class.dirs, reserved: KINDS.keys, rpc: RPC.new, reloader: nil, clock: Clock::REAL)
      @plugins = {}
      @failures = []
      @reserved = reserved
      @rpc = rpc
      @clock = clock
      @reloader = reloader
      @loaded = {}
      dirs.each { load_one(it) }
    end

    # In development: a plugin whose plugin.rb or lib/ changed since it was loaded (or that failed,
    # and changed since) is loaded again: its changed lib/ files first (plugin.rb's require_relative
    # of them is a no-op once loaded), then plugin.rb
    def refresh
      return unless @reloader

      @loaded.to_a.each do |dir, before|
        now = stamps(dir)
        reload(dir, changed_libs(before, now)) unless now == before
      end
    end

    def [](name) = @plugins[name]
    def each(&) = @plugins.each_value(&)

    # What answers a top-level path segment: [plugin, its routes block] (its name's routes, or a
    # branch's), nil none
    def at(segment)
      plugin = @plugins[segment]
      return [plugin, plugin.routes_block] if plugin

      plugin = @plugins.each_value.find { it.branches.key?(segment) }
      [plugin, plugin.branches[segment]] if plugin
    end

    def empty? = @plugins.empty?

    private

    # Every top-level path the loaded plugins answer
    def taken = @plugins.each_value.flat_map(&:prefixes)

    # Its name and its branches': not the ui's, a kind's or another plugin's
    def prefixes_free(plugin)
      raise Plugin::Error, "the name #{plugin.name} is taken (the ui's or another plugin's)" if taken?(plugin.name)

      prefix = plugin.branches.keys.find { taken?(it) }
      raise Plugin::Error, "the branch #{prefix} is taken (the ui's or another plugin's)" if prefix
    end

    def taken?(prefix)
      (Plugin::RESERVED + ReservedNames.all + @reserved).include?(prefix) || taken.include?(prefix)
    end

    # Its organisation pages (/<org>/<space path>/items): each a space's resource in reserved-names,
    # so no space can be named as one (anfs-r569a: a resource's name ends a space's path); not
    # checked when the file is not there
    def organization_pages_reserved(plugin)
      return if ReservedNames.resources.empty? || !plugin.respond_to?(:organization_pages_declared)

      word = plugin.organization_pages_declared.find { !ReservedNames.resource?(it) }
      return unless word

      raise Plugin::Error, "organization_pages #{word}: not a space's resource in the kernel's reserved-names " \
                           "(a space could be named so): add `#{word} resource <package>` there"
    end

    def changed_libs(before, now)
      now.select { |file, mtime| mtime && before[file] != mtime && file.include?("/lib/") }.keys
    end

    def reload(dir, libs)
      @plugins.delete_if { |_, plugin| plugin.dir == dir }
      @failures.reject! { it.dir == dir }
      libs.each { Kernel.load(it) }
      load_one(dir)
    rescue StandardError, ScriptError => e
      @loaded[dir] = stamps(dir)
      @failures << Failure.new(dir:, error: "#{e.class}: #{e.message}")
    end

    def load_one(dir)
      plugin = define(dir)
      prefixes_free(plugin)
      organization_pages_reserved(plugin)
      names_free(plugin)
      @plugins[plugin.name] = plugin
      install(plugin)
    rescue StandardError, ScriptError => e
      @failures << Failure.new(dir:, error: "#{e.class}: #{e.message}")
    end

    def define(dir)
      file = File.join(dir, "plugin.rb")
      raise Plugin::Error, "no plugin.rb in #{dir}" unless File.file?(file)

      @loaded[dir] = stamps(dir)

      views(dir)
      loading = Loading.new(dir, @rpc, @clock, nil)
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

    # What refresh compares: plugin.rb's and every lib/ file's modification time
    def stamps(dir)
      [File.join(dir, "plugin.rb"), *Dir[File.join(dir, "lib", "**", "*.rb")]].to_h do |file|
        [file, File.file?(file) ? File.mtime(file) : nil]
      end
    end
  end
end
