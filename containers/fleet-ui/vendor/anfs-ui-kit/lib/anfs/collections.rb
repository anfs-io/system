# frozen_string_literal: true

require "json"

module Anfs
  # The collections (anfs-0ha10): the menu's sections. A layer's door package declares its
  # collection in its package.yml (meta: {ui: {collection: {key, label, icon, order, layers,
  # dashboard}}}: anfs/core, anfs/agents, anfs/fleet), its members the packages whose layer mark is
  # one of its layers. The app is told them when it starts, as `anfs ui` lists them (anfs-ui
  # __serve: _ANFS_UI_COLLECTIONS, `anfs ui collections --json`; _ANFS_UI_PLUGIN_ROWS, `anfs ui
  # plugins --json`, each plugin's directory and collection): installed, a collection has its
  # section; its door not installed, none. Nothing here names a layer: the declarations do.
  #
  #   collections = Anfs::Collections.from_env
  #   collections.each { |c| c.key; c.label; c.tiles }   # in their order
  #   collections.of_dir(plugin.dir)                    # its collection's key, or nil
  class Collections
    include Enumerable

    # A dashboard's tile, from its door's declaration (data, no code): what it reads (a method of
    # the toolkit API and its params) and how it says it:
    #   count (the default)  the rows, or those where (every key one of its values) and not except;
    #                        of: true adds "of <all the rows>"; tone (warn, bad) when not zero
    #   field: <key>         a map's value (anfs.version.show's version)
    #   row: {key: value}    the first row matching: its status, its detail under it
    #   status: true         the read's own answer: OK, not OK (its exit 1, a check that failed),
    #                        or not installed (no such method)
    #   counts: true         what waits on you in the collection's plugins (their counted navs)
    # href: where it links (a page of the app's, under its top when it starts with /)
    Tile = Data.define(:label, :read, :params, :where, :except, :of, :tone, :field, :row, :status, :counts, :href,
                       :note) do
      def self.from(hash)
        h = hash.to_h.transform_keys(&:to_s)
        new(**members.to_h { [it, value(it, h[it.to_s])] })
      end

      def self.value(key, raw)
        case key
        when :label then raw.to_s
        when :tone then raw&.to_sym
        when :row then raw&.to_h
        when :params, :where, :except then raw.to_h
        when :of, :status, :counts then raw == true
        else raw&.to_s
        end
      end
    end

    # One collection: its key, its label (the section's heading), its icon (Views::Rail::ICONS'), its
    # order (lowest first), its door package, its layers, its dashboard's tiles, its plugins'
    # directories
    Collection = Data.define(:key, :label, :icon, :order, :door, :layers, :tiles, :plugins) do
      def initialize(key:, label: nil, layers: [], **)
        super(key:, label: (label || key).to_s, layers: Array(layers).map(&:to_s), **)
      end

      def self.from(hash, plugins: [])
        h = hash.to_h.transform_keys(&:to_s)
        key = h.fetch("collection") { h["key"] }.to_s
        new(key:, label: h["label"], icon: icon(h["icon"]), order: h["order"].to_i,
            door: h["door"].to_s, layers: h["layers"], tiles: parse_tiles(h["dashboard"]), plugins:)
      end

      def self.icon(value) = value.to_s.empty? ? nil : value.to_sym

      def self.parse_tiles(value)
        list = value.is_a?(String) ? JSON.parse(value) : value
        Array(list).map { Tile.from(it) }
      rescue JSON::ParserError
        []
      end

      # Where its dashboard is, under the app's top
      def path = Anfs.place(nil, "/collections/#{key}")
    end

    KEY = /\A[a-z][a-z0-9-]*\z/

    # From the app's environment (anfs-ui __serve's); none when it has none (the container, a test)
    def self.from_env(env = ENV)
      members = begin
        JSON.parse(env["_ANFS_UI_MEMBERS"].to_s.empty? ? "{}" : env["_ANFS_UI_MEMBERS"])
      rescue JSON::ParserError
        {}
      end
      new(parse(env["_ANFS_UI_COLLECTIONS"]), parse(env["_ANFS_UI_PLUGIN_ROWS"]), members.is_a?(Hash) ? members : {})
    end

    def self.parse(json)
      list = JSON.parse(json.to_s.empty? ? "[]" : json)
      list.is_a?(Array) ? list.grep(Hash) : []
    rescue JSON::ParserError
      []
    end

    # cols: `anfs ui collections --json`'s rows; plugins: `anfs ui plugins --json`'s (package,
    # collection, layer, dir); members: every installed package's collection ({"anfs/wsm" => "agents"})
    def initialize(cols = [], plugins = [], members = {})
      @members = members.transform_values(&:to_s)
      by = plugins.group_by { it["collection"].to_s }
      @list = cols.filter_map { collection(it, by) }.uniq(&:key).sort_by { [it.order, it.key] }
      @dirs = dirs(plugins)
    end

    def each(&) = @list.each(&)
    def [](key) = @list.find { it.key == key.to_s }
    def keys = @list.map(&:key)
    def empty? = @list.empty?

    # The collection a tool's package is in (a kind's: its tool, anfs's own the core package's), or
    # nil. A tool's package is the one of its name, anfs's first.
    def of_tool(tool)
      name = tool.to_s == "anfs" ? "core" : tool.to_s
      package = @members.key?("anfs/#{name}") ? "anfs/#{name}" : @members.keys.find { it.end_with?("/#{name}") }
      key = package && @members[package]
      key if key && self[key]
    end

    # The collection what is in none goes to: core's, else the first
    def fallback = (self["core"] || first)&.key

    # The collection a plugin's directory is in (its key; nil: none, or not one installed)
    def of_dir(dir)
      key = @dirs[real(dir)]
      key if key && self[key]
    end

    private

    # Each plugin's directory (resolved) => its collection's key
    def dirs(plugins)
      plugins.each_with_object({}) { |row, h| (dir = real(row["dir"])) && h[dir] = row["collection"].to_s }
    end

    def collection(row, plugins)
      key = (row["collection"] || row["key"]).to_s
      Collection.from(row, plugins: plugins.fetch(key, []).filter_map { real(it["dir"]) }) if KEY.match?(key)
    end

    def real(dir)
      return if dir.to_s.empty?

      File.realpath(dir)
    rescue SystemCallError
      dir.to_s
    end
  end
end
