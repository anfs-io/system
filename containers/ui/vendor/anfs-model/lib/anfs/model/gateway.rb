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
    # generated models' client: the Unit model's reads). A generated model's list its tool also
    # declares a view of (VIEWS: wim unit list's rows, the view wim.units) is that view's rows
    # when the list asks only what the view's where answers alike (a store, its keys' exact
    # values): one store engine read, which anfsd keeps by the store's version and dsmd answers,
    # where the tool's list runs wim's whole load after every change (3 s; anfs-a58qo).
    class Gateway
      # The view a kind's rows are read through, the method its writes are, and its records' type
      # in the store engine, by kind (the tool that owns it declares the view: wim's views.sql,
      # rsm's). A report has no write: rsm writes it once, from its definition (a snapshot)
      KINDS = {
        "item" => { view: "wim", update: "wim.item.update", type: "items" },
        "report" => { view: "rsm", type: "reports" }
      }.freeze

      # The store's other document types, each read once at load beside the item type, by kind:
      # the method of the tool that keeps it (Quire's type as the store applies it)
      TYPES = { "report" => "rsm.report_type.show" }.freeze

      # The exits that say a store is not reachable from here: not found, used wrongly (no store of
      # that name), not loaded
      UNREACHABLE = [1, 64, 69].freeze

      # A generated model's list read through its tool's view, by method: the view (the tool's
      # meta.dsm.view kinds: dsm record list --view wim.units equals wim unit list --json), and the
      # list's filters it takes as the where's keys. A filter's value is a glob, case-insensitive,
      # where a where's is matched exactly: only values that read the same either way (a key: a
      # lowercase word) go through the view, any other the tool's list
      VIEWS = {
        "wim.unit.list" => { view: "wim.units", keys: %w[unit] }
      }.freeze

      # A value a filter's glob and a where's exact match read the same (no glob, no comma, no
      # capital)
      PLAIN = /\A[a-z0-9][a-z0-9._-]*\z/

      attr_reader :client

      def initialize(client = Model.client)
        @client = client
        @calls = 0
        @lock = Mutex.new
      end

      # The calls made so far
      def calls = @lock.synchronize { @calls }

      def url = client.url

      # Any method, typed as the SDK types it (the generated models' client), counted; a list
      # VIEWS names, asked only what its view answers alike, that view's rows (typed as the list's)
      def call(method, params = {}, &)
        via = viewed(method, params) unless block_given?
        return typed_rows(method, rows_of(raw("dsm.record.list", via))) if via

        count!
        client.call(method, params, &)
      end

      # The store's item type (wim.item_type.show: Quire's type as the store applies it): a Hash
      def item_type(store:) = raw("wim.item_type.show", { "store" => store })

      # Its other types (TYPES: the report type, rsm.report_type.show), each a Hash; a type whose
      # tool is not installed here (its method not found) is left out, and so is its kind
      def types(store:)
        TYPES.filter_map do |_kind, method|
          raw(method, { "store" => store })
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

      def count! = @lock.synchronize { @calls += 1 }

      # The view read a generated list's params make (dsm.record.list's), nil when the view would
      # not answer them alike: a store named, every other param one of the view's keys, each value
      # plain
      def viewed(method, params)
        spec = VIEWS[method] or return
        params = params.to_h.transform_keys(&:to_s).compact
        store = params.delete("store")
        return unless store.is_a?(String) && !store.empty?
        return unless params.all? { |k, v| spec[:keys].include?(k) && plain?(v) }

        where = params.map { |k, v| "#{k}=#{Array(v).join(",")}" }
        { "store" => store, "view" => spec[:view] }.tap { it["where"] = where unless where.empty? }
      end

      def plain?(value)
        values = Array(value)
        !values.empty? && values.all? { it.is_a?(String) && PLAIN.match?(it) }
      end

      # Rows as the SDK types the method's result (a list's: its row class, many)
      def typed_rows(method, rows)
        result = ::Anfs::SDK::RESULTS[method]
        result.is_a?(Array) ? result.first.many(rows) : rows
      end

      # A list's rows: an array, or a page's
      def rows_of(result) = result.is_a?(Hash) && result.key?("rows") ? Array(result["rows"]) : Array(result)
    end
  end
end
