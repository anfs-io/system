# frozen_string_literal: true

module Anfs
  # A ui plugin's named matchers and paths (Anfs::Plugin's DSL), which are Roda's: Plugins#mount
  # registers them on the app with symbol_matcher and path (the anfs standard "Roda apps"), so a
  # route matches an id by name, r.is(:item_id), and builds its URL as item_path(id), placed where
  # the request is (/<org>/items/x, else /admin/items/x: App#place_path); a view reaches
  # the same paths through its context (context[:app].item_path(id)), and what a plugin computes
  # outside a request (an attention's lines) through paths (paths.item_path(id)). One definition.
  module RouteNames
    # A matcher's or a path's name: a Ruby method's (item_id; item: item_path)
    SYMBOL = /\A[a-z][a-z0-9_]*\z/
    # Roda's own symbol matchers (symbol_matchers), not a plugin's to take
    RODA_MATCHERS = %i[d w rest].freeze

    # A named matcher (Roda's symbol_matcher): regexp with one capture per value the route block gets,
    # convert (optional) turning them into the value (nil: no match, a 404)
    def matcher(name, regexp, &convert)
      name!(:matcher, name)
      unless regexp.is_a?(Regexp) && regexp.source.include?("(")
        raise Plugin::Error, "matcher #{name}: a Regexp with a capture"
      end

      matchers[name.to_sym] = [regexp, convert]
    end

    # A named path (Roda's path plugin): <name>_path(*args) in its routes, and paths.<name>_path
    def path(name, &block)
      name!(:path, name)
      raise Plugin::Error, "path #{name}: a block building it" unless block

      path_blocks[name.to_sym] = block
      paths.define_singleton_method(:"#{name}_path", &block)
    end

    # {name => [regexp, convert block]}
    def matchers = (@matchers ||= {})
    # {name => block}
    def path_blocks = (@path_blocks ||= {})
    # The same paths as methods, for what it computes outside a request
    def paths = (@paths ||= Module.new)

    private

    def name!(what, name)
      return if SYMBOL.match?(name.to_s)

      raise Plugin::Error, "#{what} #{name.inspect}: a name of lowercase letters, digits and _"
    end

    # Plugins' side: the names checked at load, registered on the app
    module Mount
      # Registers every plugin's matchers and paths with the app (Roda's symbol_matcher and path),
      # before it is frozen; a plugin loaded again later (refresh, in development) registers its own
      # again as it loads
      def mount(app)
        @app = app
        each { install(it) }
        self
      end

      private

      def install(plugin)
        return unless @app

        plugin.matchers.each { |name, (regexp, convert)| @app.symbol_matcher(name, regexp, &convert) }
        plugin.path_blocks.each { |name, block| @app.path(name, &placed(block, plugin)) }
      end

      # A path block whose path is where the request is (App#place_path: /<org>/items/x, else
      # /admin/items/x), when it is one of the plugin's own (Plugin#own_path?); another (a space's,
      # /anfs/items/x: anfs-r569a) as it is. Outside a request (paths.item_path) it is as declared
      def placed(block, plugin)
        proc { |*args, **opts|
          path = opts.empty? ? instance_exec(*args, &block) : instance_exec(*args, **opts, &block)
          plugin.own_path?(path) ? place_path(path) : path
        }
      end

      # Its matchers' and paths' names: not Roda's, not another plugin's
      def names_free(plugin)
        others = reject { it.name == plugin.name }
        matcher = (plugin.matchers.keys & (RODA_MATCHERS + others.flat_map { it.matchers.keys })).first
        raise Plugin::Error, "the matcher #{matcher} is taken (Roda's or another plugin's)" if matcher

        paths_free(plugin, others)
      end

      def paths_free(plugin, others)
        path = (plugin.path_blocks.keys & others.flat_map { it.path_blocks.keys }).first
        raise Plugin::Error, "the path #{path} is taken (another plugin's)" if path
      end
    end
  end
end
