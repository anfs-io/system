# frozen_string_literal: true

require_relative "kind"
require_relative "route_names"
require_relative "plugin_navs"
require_relative "plugin_sections"
require_relative "plugin_organizations"
require_relative "plugin_attentions"
require_relative "plugin_kinds"
require_relative "plugin_record_views"
require_relative "read_cache"
require_relative "concurrent"

module Anfs
  # A ui plugin: pages another package adds to the ui (core AGENTS.md "pcm: containers",
  # container.yml plugins:). A package declares `meta: {ui: {plugin: <dir>}}`; pcm mounts each
  # installed one read-only at /plugins/<source>/<package> and lists them in _ANFS_UI_PLUGINS. The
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
  #     action("state") do |params, anfs|                                           # nil: 422
  #       anfs.wim.item.update(id: params["subject"], assignment: ["state=#{params["state"]}"])
  #     end
  #     banner { Anfs::Banner.new(key: "items-stale", text: "...", href: "/items", tone: :warn) }  # or nil
  #     branch("units") { |r| r.get(:unit) { |unit| plugin_page(unit, ...) } }   # /units/...
  #     space_section("Records") { |space| Views::Items::SpaceSection.new(...) }   # or nil: none
  #     organization_pages "items", "units"                         # /<org>/items/...: its routes again
  #     record_view("anfs/report") { |record, context| Views::Report.new(record:) }   # a schema's pages
  #     record_list("anfs/report") { |records, context| ... }       # (PluginRecordViews), where a store has it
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
  # Its routes run in the app (plugin_page, plugin, request); read { |anfs| anfs.wim.item.list(...) } is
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
    include PluginKinds
    include PluginRecordViews

    # What a plugin may not be called: the toolkit's own paths (and every kind's, checked at load);
    # an app adds its own (Plugins.reserved: anfs's ui /admin/events, /<org>/spaces) and the words
    # its names list holds (Plugins.names: anfs's ui the kernel's reserved-names)
    RESERVED = %w[app.js app.css styles.css tokens.css tailwind.css favicon.svg
                  updates restart plugins commands up].freeze
    NAME = /\A[a-z][a-z0-9-]*\z/
    # How long a read's result is kept: a page's reads are not repeated per keystroke. A job's end
    # clears them. Past its time and within STALE_TTL, the result kept is still served and a new one
    # read in the background (stale while revalidate: the client's cache, Anfs::SDK::Cache, the ui's
    # own reads' too).
    READ_TTL = ReadCache::READ_TTL
    COUNT_TTL = 30
    STALE_TTL = ReadCache::STALE_TTL

    Nav = PluginNavs::Nav
    # What a plugin puts on Home's "needs you": a heading, its page, and the lines (each
    # {text:, href:, note:}: note a short word after it, as an age)
    Attention = Data.define(:label, :path, :rows)
    Line = Data.define(:text, :href, :note) do
      def initialize(text:, href:, note: nil) = super
    end
    # What a plugin puts among an organisation's Home's figures (figures label, path { [Figure] }):
    # a heading, its page, and the figures, each {label:, value:, href:, note:, tone:} (tone: warning,
    # destructive, success: its value's colour)
    Figures = Data.define(:label, :path, :rows)
    Figure = Data.define(:label, :value, :href, :note, :tone) do
      def initialize(label:, value:, href: nil, note: nil, tone: nil) = super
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
      @cache = ReadCache.new(clock:)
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
    # READ_TTL seconds under the request: a typed method (read { |anfs| anfs.wim.item.list(store:) }), or
    # any by name (read("tool.group.verb", key: value): a stack tool's)
    def read(method = nil, params = {}, &)
      request = @rpc.request(method, params, &) or raise Error, "#{name}: a read that makes no request"
      @rpc.cached(request)
    end

    # A read as read's, asked of the tool now and never kept: for what a plugin keeps itself, by
    # a version of its own (wim's lists, by their store's), which a cached read could answer from
    # before the version moved. Nothing else the cache holds is forgotten (changed! forgets it all)
    def read_now(method = nil, params = {}, &)
      request = @rpc.request(method, params, &) or raise Error, "#{name}: a read that makes no request"
      @rpc.read(request.method, request.params)
    end

    # Reads at once, each block a typed call as read's: their results in order (Anfs::Concurrent),
    # the page waiting for the slowest, not their sum
    #   show, graph = plugin.read_all(->(anfs) { anfs.wim.item.show(ref: id) }, ->(anfs) { anfs.wim.graph.show(id:) })
    def read_all(*calls) = Concurrent.map(calls) { |call| read(&call) }

    # Forget what was read: a command run from here has changed something (its counts, and the
    # client's reads: a write through it forgets them too)
    def changed!
      @cache.clear
      @rpc.changed!
    end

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

    # The block's value, kept ttl seconds under key (Anfs::ReadCache#cached): a plugin's own value,
    # or a read whose failure is to be kept too (a store show that says a space has none)
    def cached(key, ttl, keep: ReadCache::ALWAYS, &) = @cache.cached(key, ttl, keep:, &)
  end

  # The plugins _ANFS_UI_PLUGINS lists (colon-separated directories), loaded once at start. One that
  # fails to load is skipped and kept with its error, for the Overview; the ui runs on. In
  # development (a reloader given: config.ru's Unreloader) a plugin's views/ and lib/ reload as the
  # ui's views do, and its plugin.rb is loaded again when it changes (refresh, on every request), so
  # an edit to a plugin never needs a restart.
  class Plugins
    Loading = Struct.new(:dir, :rpc, :clock, :plugin)
    Failure = Data.define(:dir, :error)

    include Enumerable
    include RouteNames::Mount
    include PluginRecordViews::Host

    attr_reader :failures

    # The app's own words a plugin may not take (anfs's ui: system events spaces blueprints targets)
    @reserved = []
    # The app's list of reserved names (anfs's ui: Anfs::ReservedNames, the kernel's reserved-names):
    # all (the top level's words) and resources(rpc:) (a space's resources: {word => owner}); none by
    # default
    module NoNames
      module_function

      def all = []
      def resources(rpc:) = {} # rubocop:disable Lint/UnusedMethodArgument
    end
    @names = NoNames

    class << self
      attr_accessor :reserved, :names
    end

    def self.dirs(env = ENV) = env.fetch(UIKit.config.plugins_env, "").split(":").map(&:strip).reject(&:empty?)

    # reserved: names a plugin may not take beyond Plugin::RESERVED, the app's (Plugins.reserved)
    # and every kind's key (Anfs::KINDS, read as each plugin loads: an earlier plugin's kinds too)
    def initialize(dirs = self.class.dirs, reserved: [], rpc: RPC.new, reloader: nil, clock: Clock::REAL)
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
      (Plugin::RESERVED + self.class.reserved + self.class.names.all + @reserved + KINDS.keys).include?(prefix) ||
        taken.include?(prefix)
    end

    # Its organisation pages (/<org>/<space path>/items): each a space's resource (a kind of the
    # kinds register, or a resource line of reserved-names: Anfs::ReservedNames), so no space can
    # be named as one (anfs-r569a: a resource's name ends a space's path); not checked when the
    # register cannot be read
    def organization_pages_reserved(plugin)
      pages = plugin.respond_to?(:organization_pages_declared) ? plugin.organization_pages_declared : []
      return if pages.empty?

      words = self.class.names.resources(rpc: @rpc)
      word = pages.find { !words.key?(it) } unless words.empty?
      return unless word

      raise Plugin::Error, "organization_pages #{word}: not a space's resource (a space could be named so): " \
                           "declare it a kind in its package.yml (meta: kinds), or add `#{word} resource " \
                           "<package>` to the kernel's reserved-names"
    end

    def changed_libs(before, now)
      now.select { |file, mtime| mtime && before[file] != mtime && file.include?("/lib/") }.keys
    end

    def reload(dir, libs)
      @plugins.delete_if { |_, plugin| plugin.dir == dir }
      @failures.reject! { it.dir == dir }
      forget_kinds(dir)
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
      record_claims_free(plugin)
      register_kinds(plugin)
      @plugins[plugin.name] = plugin
      install(plugin)
    rescue StandardError, ScriptError => e
      @failures << Failure.new(dir:, error: "#{e.class}: #{e.message}")
    end

    # Its kinds (Anfs::Plugin#kind) into Anfs::KINDS, under its name: a key the app or another plugin
    # holds, or another plugin's name or branch, is refused (and so is the plugin, none of its kinds
    # registered)
    def register_kinds(plugin)
      plugin.kinds.each { kind_free(plugin, it.key) }
      # every key checked before any is registered: a refused plugin registers none
      plugin.kinds.each do |kind| # rubocop:disable Style/CombinableLoops
        KINDS.register(kind, owner: plugin.name)
        kinds_dir[kind.key] = plugin.dir
      end
    end

    def kind_free(plugin, key)
      owner = KINDS.owner(key)
      held = KINDS.key?(key) ? owner != plugin.name : taken?(key)
      return unless held || plugin.prefixes.include?(key)

      raise Plugin::Error,
            "the kind #{key}: the name is taken (#{owner ? "the plugin #{owner}'s" : "the app's or a plugin's"})"
    end

    def kinds_dir = (@kinds_dir ||= {})

    # The kinds a plugin's directory registered, out of Anfs::KINDS (it is loaded again)
    def forget_kinds(dir)
      kinds_dir.select { |_, from| from == dir }.each_key do |key|
        KINDS.unregister(key)
        kinds_dir.delete(key)
      end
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
