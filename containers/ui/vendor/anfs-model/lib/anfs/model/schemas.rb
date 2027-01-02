# frozen_string_literal: true

require "digest"
require "json"
require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    # A store's schemas as dsm gives them (beret, 1z8u88k7lm; Decided 24-26): what the models are
    # built from at load, never generated into files. A schema is one class, shared by every store
    # that has it (Definition: dsm schema show's answer, the schema's own, beside its list row: its
    # content hash, its directory); what a store declares over a schema (states, moves, validates,
    # tags, defaults) is the store's values (Values: dsm schema show --store's), read at run time
    # from the record's store. The classes follow the index's tables as delegated types (Record by
    # type to Item and Document, Document by kind to the schemas built on it that have fields of
    # their own; a shared id; the parent's fields delegated).
    module Schemas
      # The core's: every store has them (dsm's SCH_CORE)
      RECORD = "anfs/record"
      CORE = [RECORD, "anfs/item", "anfs/document"].freeze

      # The module a schema's class is in, by its source's organisation (anfs/kernel: Anfs; cnfs's:
      # Cnfs), and the class's name, the schema's (daily-report: DailyReport)
      def self.module_name(org) = org.to_s.tr("-", "_").camelize
      def self.class_name(name) = name.to_s.tr("-", "_").camelize

      # One schema (dsm schema show <address> --json, its list row beside it: dsm schema list
      # --store --json's, whose hash is its content's): its address, version, hash, source, type
      # (item, document; nil for the record), the schema it builds on (parent: its depends'
      # first), its kinds, fields (the properties merged down what it builds on, each its
      # x-anfs-kinds), the fields of its own table (own: a kind's, as the index has them), its
      # capabilities, lifecycles, states (the schema's; a store's are its values) and ui hints
      class Definition
        attr_reader :address, :show, :row

        def initialize(show, row = {})
          @show = show.to_h.transform_keys(&:to_s)
          @row = row.to_h.transform_keys(&:to_s)
          @address = (@show["address"] || @row["schema"]).to_s
          raise ArgumentError, "a schema with no address: #{@show.keys.first(5).join(", ")}" if @address.empty?
        end

        def org = address.split("/", 2).first
        def name = address.split("/", 2).last
        def version = show["version"].to_s
        # Its content hash (the list's); without one, the show's own digest
        def hash_key = row["hash"].to_s.empty? ? Digest::SHA256.hexdigest(JSON.generate(show))[0, 16] : row["hash"]
        def key = [address, hash_key]
        def source = show["source"] || row["source"]
        def dir = row["dir"]
        def type = show["type"].to_s.empty? ? nil : show["type"]
        def depends = Array(show["depends"])
        def parent = depends.first
        def kinds = Array(show["kinds"]).map(&:to_s)
        def record? = address == RECORD
        # A type: built on the record alone (anfs/item, anfs/document)
        def type_schema? = !record? && depends == [RECORD]
        def capabilities = show["capabilities"] || {}
        def lifecycles = show["lifecycles"] || {}
        def ui = (show["ui"] || {}).transform_keys(&:to_s)
        def schema = show["schema"] || {}
        def properties = schema["properties"] || {}
        def module_name = Schemas.module_name(org)
        def class_name = "#{module_name}::#{Schemas.class_name(name)}"

        # The fields of its own table (the index's: a type's every field not the record's, a
        # kind's those its kinds alone have): a schema built on a type has fields of its own when
        # some field is of its kinds alone
        def own_fields
          return properties.keys if record?
          return properties.keys - Array(@record_fields) if type_schema?

          properties.filter_map do |f, prop|
            on = prop["x-anfs-kinds"]
            f if on.is_a?(Array) && !on.empty? && (on.map(&:to_s) - kinds).empty?
          end
        end

        # The record's fields (what a type's table leaves to the record), given once the record is read
        attr_writer :record_fields

        # Whether it is a class (Decided 25): the record, a type, or a schema with fields of its own
        def class? = record? || type_schema? || own_fields.any?

        def inspect = "#<#{self.class.name} #{address} #{version} #{hash_key}>"
      end

      # What a store declares over its types (dsm schema show anfs/item --store, anfs/document
      # --store: the schema's states with the store's, its moves, validates, tags, default state),
      # read once per store and kept under the hash of what its store.yml says (the list's
      # declared): one per type
      class Values
        State = Data.define(:name, :category)

        attr_reader :type, :states, :moves, :validates, :tags, :default_state, :categories, :kinds

        def initialize(type, show)
          @show = show.to_h.transform_keys(&:to_s)
          @type = type.to_s
          @states = Values.states_of(@show["states"])
          @categories = strings(@show["categories"])
          @kinds = strings(@show["kinds"])
          @moves = (@show["moves"] || {}).to_h { |k, v| [k.to_s, strings(v)] }.freeze
          @validates = (@show["validates"] || {}).to_h { |k, v| [k.to_s, v.to_h.transform_keys(&:to_s)] }.freeze
          @tags = Array(@show["tags"]).freeze
          @default_state = @show["default_state"]&.to_s.presence
        end

        def self.states_of(list)
          Array(list).map do |s|
            s = s.is_a?(Hash) ? s.transform_keys(&:to_s) : { "name" => s }
            State.new(name: s["name"].to_s, category: s["category"]&.to_s)
          end.freeze
        end

        def state_names = states.map(&:name)
        def category(state) = states.find { it.name == state.to_s }&.category
        def first_state(category) = states.find { it.category == category.to_s }&.name

        # Whether a move is one the store allows: none declared, any
        def move?(from, to)
          moves.empty? || from.nil? || from.to_s == to.to_s || Array(moves[from.to_s]).include?(to.to_s)
        end

        # The type as the store applies it (what Store's rules read: states, categories, fields)
        def to_h = @show
        def [](key) = @show[key.to_s]
        def fetch(...) = @show.fetch(...)
        def empty? = states.empty? && validates.empty? && moves.empty?

        private

        def strings(list) = Array(list).map(&:to_s).freeze
      end
    end
  end
end
