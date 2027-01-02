# frozen_string_literal: true

require "digest"
require "json"
require "monitor"

module Anfs
  module Model
    # The classes of every schema the stores an app reads have, one per schema version, shared by
    # every store that has it (beret, 1z8u88k7lm; Decided 25, Q13): Anfs::Item, Anfs::Report,
    # Cnfs::Proposal (<Source>::<Schema>: the schema's source's organisation, its name). One
    # catalog per client (Catalog.for): what its classes read through. It keeps
    #
    # - the classes, by schema address and content hash (dsm schema list --store's hash): a store
    #   whose schema has the same hash gets the same class, none built again; a schema changed (its
    #   hash moved) is built again and its constant points to the new class;
    # - each store's set (its schemas, dsm.schema.list) and its values (its types as it applies
    #   them, dsm.schema.show --store: states, moves, validates), kept by the store under the hash
    #   of its list (its schemas' hashes and what it declares over them);
    # - the stores (dsm.store.show's answer by each of its names) and the located records.
    #
    # The classes are delegated types over the index's tables (Rails' delegated_type): a Record's
    # recordable is its Item or Document (record.item, record.document?), a Document's
    # documentable its kind's class when that kind's schema has fields of its own (document.report);
    # each delegate has the parent's fields (report.title) and its parent (report.document,
    # item.record), the same id. A kind with no fields of its own (note, research) has no class:
    # its document is enough.
    class Catalog
      LOCK = Mutex.new
      @by_client = ObjectSpace::WeakKeyMap.new

      class << self
        # The catalog of a gateway's client (one per client: its classes read through it)
        def for(gateway)
          LOCK.synchronize { @by_client[gateway.client] ||= new(gateway) }
        end

        # The catalog a located record is found through (GlobalID's default locator): the last one loaded
        attr_accessor :current

        # The block's value for each item, the calls made at once (a thread each), in order; the
        # first error raised again
        def each_at_once(items, &block)
          return items.map(&block) if items.size < 2

          items.map { |item| Thread.new { block.call(item) } }.map(&:value)
        end
      end

      attr_reader :gateway, :locator, :store_class

      def initialize(gateway)
        @gateway = gateway
        @lock = Monitor.new
        @classes = {}      # [address, hash] => class
        @latest = {}       # address => class (the newest built)
        @sets = {}         # store id => [key, rows, definitions]
        @values = {}       # store id => [key, {type => Values}]
        @stores = {}
        @views = nil
        @store_class = Class.new(Store)
        @store_class.registry = self
        @locator = Quire::Locator.new(self)
        @current_id = nil
      end

      # --- the stores ---

      # The store what a class's all reads (the registry loaded last's: Store.current)
      attr_accessor :current_id

      def current_store_id = @current_id

      def current=(store)
        @current_id = store_id!(store)
      end

      # A store's id from any of its names (its id, wsm repository id or label) or a Store;
      # StoreNotReachable when none here has it. One call for a name not seen yet
      def store_id!(ref)
        ref = ref.id if ref.is_a?(Store)
        store_info(ref&.to_s).fetch("id")
      end

      # dsm.store.show's answer for a store, kept by each of its names (a store not reachable
      # here kept too: asked once)
      def store_info(name)
        found = @lock.synchronize do
          @stores.fetch(name) do
            info = begin
              @gateway.store(name)
            rescue StoreNotReachable => e
              e
            end
            remember_store(name, info)
          end
        end
        raise found if found.is_a?(StoreNotReachable)

        found
      end

      def reachable?(name)
        store_info(name.to_s)
        true
      rescue StoreNotReachable
        false
      end

      # Every store this machine has, by id (dsm.store.list)
      def stores = @gateway.stores.filter_map { it["id"] }

      # --- a store's schemas and values ---

      # A store's set: [its schemas' Definitions, dependency order; the key they are kept by]: its
      # list read (one call), each schema not built yet shown (one call each, at once), the classes
      # built or found. given: the schemas read already (dsm schema show's answers: no call)
      def load(store_id, given: nil)
        rows = given ? given.map { { "schema" => it["address"] } } : @gateway.schemas(store: store_id)
        rows = rows.select { (it["status"] || "ok") == "ok" }
        key = Digest::SHA256.hexdigest(JSON.generate(rows))[0, 16]
        kept = @lock.synchronize { @sets[store_id] }
        return kept[2] if kept && kept[0] == key

        definitions = definitions_of(rows, given)
        @lock.synchronize do
          build(definitions)
          @sets[store_id] = [key, rows, definitions]
          @values.delete(store_id) unless @values.dig(store_id, 0) == key
        end
        definitions
      end

      # Whether a store's schemas are read already (no call to ask)
      def loaded?(store_id) = @lock.synchronize { @sets.key?(store_id.to_s) }

      # The store's definitions (load's, else loaded now)
      def definitions(store_id) = @lock.synchronize { @sets[store_id]&.at(2) } || load(store_id)

      # Whether a store has a schema (its set names it)
      def has?(store_id, address) = definitions(store_id).any? { it.address == address.to_s }

      # A store's values, by type (item, document: Schemas::Values), read once (two calls) and
      # kept under its set's key
      def values(store_id)
        store_id = store_id.to_s
        definitions(store_id)
        key = @lock.synchronize { @sets.dig(store_id, 0) }
        kept = @lock.synchronize { @values[store_id] }
        return kept[1] if kept && kept[0] == key

        types = definitions(store_id).select(&:type_schema?)
        read = Catalog.each_at_once(types) { [it.type, Schemas::Values.new(it.type, @gateway.values(it.address, store: store_id))] }
        @lock.synchronize { @values[store_id] = [key, read.to_h] }[1]
      end

      # Values given (read already, as bin/models-dump's --schemas file holds them): no call
      def values!(store_id, by_type)
        key = @lock.synchronize { @sets.dig(store_id.to_s, 0) }
        @lock.synchronize { @values[store_id.to_s] = [key, by_type] }
      end

      # The tools' views this machine has (dsm.view.list, once); none when it cannot be read
      def views
        @views ||= begin
          @gateway.views
        rescue ::Anfs::SDK::Error
          []
        end
      end

      # --- the classes ---

      # Every class built, the newest of each schema
      def classes = @lock.synchronize { @latest.values }

      # A class by its schema's address (anfs/report), name (report, item) or a kind of it (feature:
      # anfs/unit's), the newest built; ArgumentError when none
      def model(name)
        name = name.to_s
        found = @lock.synchronize do
          @latest[name] || @latest.values.find { it.kind.name == name } ||
            @latest.values.find { !it.kind.definition.type_schema? && it.kind.kinds.include?(name) }
        end
        found or raise ArgumentError, "no model #{name}: the stores' schemas build #{@latest.keys.join(", ")}"
      end

      # The class of a record's type (item, document), and of a document's kind when its schema has
      # fields of its own (nil: the document is enough)
      def type_class(type)
        @lock.synchronize { @latest.values.find { it.kind.definition.type_schema? && it.kind.type == type.to_s } }
      end

      def kind_class(kind)
        @lock.synchronize do
          @latest.values.find do |k|
            d = k.kind.definition
            !d.type_schema? && !d.record? && d.kinds.include?(kind.to_s)
          end
        end
      end

      def record_class = @lock.synchronize { @latest[Schemas::RECORD] }

      # The class of a schema as a store's set has it (its version's), when the store's schemas are
      # read already; nil else (no call)
      def class_in(store_id, address)
        @lock.synchronize do
          d = @sets[store_id.to_s]&.at(2)&.find { it.address == address.to_s }
          d && @classes[d.key]
        end
      end

      # A class by its key ([address, hash]); nil when none was built
      def class_at(key) = @lock.synchronize { @classes[key] }

      # The key a class is kept by: [its schema's address, its content hash]; every class's
      def key_of(klass) = klass.kind.definition.key
      def keys = @lock.synchronize { @classes.keys }

      # The key a store's set and values are kept by (the hash of its list: its schemas' hashes
      # and what it declares over them)
      def store_key(store_id) = @lock.synchronize { @sets.dig(store_id.to_s, 0) }

      # How a class's rows are read in a store (Gateway::Read each): the record's, its types'; an
      # item type's, its tool's view (when the machine has it) or the records dsm keeps of it; a
      # document's, the store's documents and the records the register keeps of its kinds (a
      # report, a unit: their views when there); a schema built on it, those of its kinds
      def reads(kind, store_id)
        d = kind.definition
        return types_reads(store_id) if d.record?

        view = Gateway::VIEWS[d.address]
        return [Gateway::Read.new(view:, type: d.type, kind: d.kinds.first)] if view && views.include?(view)

        register = register_of(store_id).select { it[:type] == d.type }
        return register.map { Gateway::Read.new(register: it[:name]) } if d.type == "item"
        return [Gateway::Read.new(docs: true), *kept_reads(register, store_id)] if d.type_schema?

        kinds_reads(d, register)
      end

      # Forget what was located (a new request); the stores and the classes stay
      def reset! = @locator.reset!

      # A write went through: what was located may have changed
      def written! = @locator.reset!

      def inspect = "#<#{self.class.name} #{@latest.keys.join(" ")}>"

      private

      def remember_store(name, info)
        @stores[name] = info
        return info if info.is_a?(StoreNotReachable)

        [info["id"], info["store"], info.dig("source", "id")].compact.each { @stores[it] ||= info }
        info
      end

      # The schemas a set names, each its Definition: the kept one when its hash is built, else
      # shown (the new ones at once)
      def definitions_of(rows, given)
        shows = given ? given.to_h { [it["address"], it] } : {}
        todo = rows.reject { |r| shows.key?(r["schema"]) || built?(r) }
        Catalog.each_at_once(todo) { [it["schema"], @gateway.schema(it["schema"])] }.each { |a, show| shows[a] = show }
        rows.map do |row|
          klass = @lock.synchronize { @classes[[row["schema"], row["hash"].to_s]] }
          klass ? klass.kind.definition : Schemas::Definition.new(shows.fetch(row["schema"]), row)
        end
      end

      def built?(row)
        !row["hash"].to_s.empty? && @lock.synchronize { @classes.key?([row["schema"], row["hash"].to_s]) }
      end

      # The classes of definitions not built yet (Quire::Builder), each kept and named
      def build(definitions)
        record = definitions.find(&:record?)
        definitions.each { it.record_fields = record&.properties&.keys || [] }
        fresh = definitions.reject { @classes.key?(it.key) }
        return if fresh.empty?

        schema = Quire::Schema.new(*definitions)
        built = Quire::Builder.new(self, schema).build(fresh.map(&:address))
        built.each_value do |klass|
          @classes[klass.kind.definition.key] = klass
          @latest[klass.kind.definition.address] = klass
          Quire::Builder.name!(klass)
          define_store_method(klass)
        end
        Quire::Builder.link!(self, @latest.values)
        Quire::Builder.extend!(built.values)
      end

      # store.items, store.reports: the class in that store
      def define_store_method(klass)
        @store_class.define_method(klass.kind.plural) { klass.in(self) }
      end

      # The record types the store's register keeps (dsm.store.show's rules.kinds: reports, items,
      # units), each its schema's type and kind
      def register_of(store_id)
        Array(store_info(store_id).dig("rules", "kinds")).map do |k|
          q = k["quire"] || k["schema"] || {}
          { name: k["kind"], type: q["type"], kind: q["kind"] }
        end
      end

      # A schema built on the document's: the register's records of its kinds, the store's
      # documents of the others
      def kinds_reads(definition, register)
        kept = register.select { definition.kinds.include?(it[:kind]) }
        rest = definition.kinds - kept.map { it[:kind] }
        reads = kept.map { Gateway::Read.new(register: it[:name]) }
        rest.empty? ? reads : [*reads, Gateway::Read.new(docs: true, kinds: rest)]
      end

      def types_reads(store_id)
        definitions(store_id).select(&:type_schema?).flat_map do |d|
          klass = @lock.synchronize { @latest[d.address] }
          klass ? reads(klass.kind, store_id) : []
        end
      end

      # The register's types of document kinds, each's reads
      def kept_reads(register, store_id) = register.select { it[:kind] }.flat_map { kept_read(it, store_id) }

      # A register type's reads (a document kind it keeps): its class's view when there, else its records
      def kept_read(entry, store_id)
        klass = kind_class(entry[:kind])
        view = klass && Gateway::VIEWS[klass.kind.address]
        if view && views.include?(view) && has?(
          store_id, klass.kind.address
        )
          return [Gateway::Read.new(view:, type: entry[:type],
                                    kind: entry[:kind])]
        end

        [Gateway::Read.new(register: entry[:name])]
      end
    end
  end
end
