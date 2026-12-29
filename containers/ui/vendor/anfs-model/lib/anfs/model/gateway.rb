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
    # The seam the models are built over: what it answers is item_type, store, stores, rows,
    # records and update (gateway_conformance_test.rb); call is any other method, counted (the
    # generated models' client: the Unit model's reads).
    class Gateway
      # The view a kind's rows are read through, the method its writes are, and its records' type
      # in the store engine, by kind (the tool that owns it declares the view: wim's views.sql)
      KINDS = {
        "item" => { view: "wim", update: "wim.item.update", type: "items" }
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

      # The store's item type (wim.item_type.show: Quire's type as the store applies it): a Hash
      def item_type(store:) = raw("wim.item_type.show", { "store" => store })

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
      # engine's: id=a,b,c the ids of a preload), in the view's order
      def rows(kind, store:, where: []) = rows_of(raw("dsm.record.list", rows_params(kind, store:, where:)))

      # The params of a rows read, unsent (Relation#to_cli prints them)
      def rows_params(kind, store:, where: [])
        params = { "store" => store, "view" => spec(kind).fetch(:view) }
        params["where"] = where unless where.empty?
        params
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
        raw(spec(kind).fetch(:update), params)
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

      def count! = @lock.synchronize { @calls += 1 }

      # A list's rows: an array, or a page's
      def rows_of(result) = result.is_a?(Hash) && result.key?("rows") ? Array(result["rows"]) : Array(result)
    end
  end
end
