# frozen_string_literal: true

module Anfs
  module Model
    # The models' one way to anfsd (keel, anfs-klmu0 Q2; the contract's 7): every read and write the
    # models built from Quire make, each one call of the toolkit API through the SDK's client.
    # Whether dsmd answers a read or the tool does is anfsd's choice per call (its forward, the
    # tool when dsmd refuses), the answer the same either way: the models never choose, and
    # nothing here reaches a socket, a file or an index of its own.
    #
    # Reads are the store engine's methods with the view of the tool that owns the kind
    # (dsm.record.list {view: "wim", where:, store:}: wim list's rows), and its records' front
    # matter for the fields the view lacks (dsm.record.list {type:, where:, store:}); writes are
    # the tool's (wim.item.update with if: the version read). Every call is counted (calls): what
    # a page's call budget and strict_loading's tests read.
    #
    # The seam the models are built over: what it answers is item_type, types, store, stores,
    # rows, records and update (gateway_conformance_test.rb); call is any other method, counted
    # (the generated models' client).
    class Gateway
      # The view a kind's rows are read through, the method its writes are, and its records' type
      # in the store engine, by kind (the tool that owns it declares the view: wim's views.sql,
      # rsm's). A report has no write: rsm writes it once, from its definition (a snapshot); nor
      # has a unit (Quire's document of kind unit, cove: wim writes it; part: a document type's
      # kind). A view whose rows name their record otherwise than by id (wim.units: unit, wim list
      # --kind unit's key) says so (id:)
      KINDS = {
        "item" => { view: "wim", update: "wim.item.update", type: "items" },
        "report" => { view: "rsm", type: "reports" },
        "unit" => { view: "wim.units", type: "units", id: "unit", part: true }
      }.freeze

      # The kinds that are a document type's kind (part:), each a model of its own
      PARTS = KINDS.filter_map { |kind, spec| kind if spec[:part] }.freeze

      # The store's document types, each read once at load (Quire's type as the store applies
      # it), by name: the method of the tool that keeps it and its params. The item type is the
      # first (item_type); the document type gives the kinds of it the models build (unit: cove,
      # anfs-cfjg3), the report Quire 2's (rsm's)
      TYPES = {
        "item" => ["wim.type.show", {}],
        "document" => ["wim.type.show", { "type" => "document" }],
        "report" => ["rsm.report_type.show", {}]
      }.freeze

      # The exits that say a store is not reachable from here: not found, used wrongly (no store of
      # that name), not loaded
      UNREACHABLE = [1, 64, 69].freeze

      attr_reader :client

      def initialize(client = Model.client)
        @client = client
        @calls = 0
        @lock = Mutex.new
      end

      # The calls made so far
      def calls = @lock.synchronize { @calls }

      def url = client.url

      # Any method, typed as the SDK types it (the generated models' client), counted
      def call(method, params = {}, &)
        count!
        client.call(method, params, &)
      end

      # The store's item type (wim.type.show: Quire's type as the store applies it): a Hash
      def item_type(store:) = type("item", store:)

      # Its other types (TYPES: the document type, wim.type.show's; the report type,
      # rsm.report_type.show), each a Hash; a type whose tool is not installed here (its method
      # not found) is left out, and so are its kinds
      def types(store:)
        TYPES.keys.drop(1).filter_map do |name|
          type(name, store:)
        rescue ::Anfs::SDK::MethodNotFound
          nil
        end
      end

      # The store of a name (its id, wsm repository id or label; nil: the current directory's):
      # dsm.store.show's Hash; StoreNotReachable when no store of that name answers here
      def store(name)
        raw("dsm.store.show", name.nil? ? {} : { "store" => name.to_s })
      rescue ::Anfs::SDK::CallFailed => e
        raise unless UNREACHABLE.include?(e.exit_code)

        raise StoreNotReachable, "no store #{name} is reachable here (#{e.message.lines.first&.strip})"
      end

      # Every store this machine has: dsm.store.list's rows
      def stores = rows_of(raw("dsm.store.list", {}))

      # A kind's rows through its tool's view, the where's conditions (KEY=V[,V...], the store
      # engine's: id=a,b,c the ids of a preload), in the view's order; a view that names its
      # records by another key (id:) asked by it, each row's id its value
      def rows(kind, store:, where: [])
        rows = rows_of(raw("dsm.record.list", rows_params(kind, store:, where:)))
        key = spec(kind)[:id] or return rows
        rows.map { |row| row.to_h.transform_keys(&:to_s).then { { "id" => it[key], **it.except(key) } } }
      end

      # The params of a rows read, unsent (Relation#to_cli prints them)
      def rows_params(kind, store:, where: [])
        params = { "store" => store, "view" => spec(kind).fetch(:view) }
        key = spec(kind)[:id]
        where = where.map { it.sub(/\Aid=/, "#{key}=") } if key
        params["where"] = where unless where.empty?
        params
      end

      # A kind's view's keys as its rows come from here: its id key (id:) as id
      def view_keys(kind, keys)
        key = spec(kind)[:id] or return keys
        keys.map { it == key ? "id" : it }
      end

      # A kind's records as the store engine keeps them (dsm.record.list's rows: their front
      # matter in fields, as text where the index holds text): for the fields its view lacks
      def records(kind, store:, where: []) = rows_of(raw("dsm.record.list", records_params(kind, store:, where:)))

      def records_params(kind, store:, where: [])
        params = { "store" => store, "type" => spec(kind).fetch(:type) }
        params["where"] = where unless where.empty?
        params
      end

      # A record's changed fields written by its tool (KEY=VALUE assignments), checked against
      # the version it was read at (if:); Anfs::SDK::Stale when it changed since, CallFailed when
      # the tool refused it
      def update(kind, store:, id:, assignment:, version: nil)
        params = { "store" => store, "id" => id, "assignment" => assignment, "yes" => true }
        params["if"] = version if version
        method = spec(kind).fetch(:update) { raise NotSupported, "a #{kind} is written by its tool alone (read only)" }
        raw(method, params)
      end

      def inspect = "#<#{self.class.name} #{url} #{calls} calls>"

      private

      def spec(kind)
        KINDS.fetch(kind.to_s) do
          raise ArgumentError, "no view declared for #{kind}: the models read #{KINDS.keys.join(", ")}"
        end
      end

      def raw(method, params)
        count!
        client.call_raw(method, params)
      end

      def type(name, store:)
        method, params = TYPES.fetch(name)
        raw(method, params.merge("store" => store))
      end

      def count! = @lock.synchronize { @calls += 1 }

      # A list's rows: an array, or a page's
      def rows_of(result) = result.is_a?(Hash) && result.key?("rows") ? Array(result["rows"]) : Array(result)
    end
  end
end
