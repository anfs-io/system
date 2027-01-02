# frozen_string_literal: true

module Anfs
  module Model
    # The models' one way to anfsd (keel, anfs-klmu0 Q2; the contract's 7): every read and write the
    # models built from a store's schemas make, each one call of the toolkit API through the SDK's
    # client. Whether dsmd answers a read or the tool does is anfsd's choice per call (its forward,
    # the tool when dsmd refuses), the answer the same either way: the models never choose, and
    # nothing here reaches a socket, a file or an index of its own.
    #
    # What the classes are built from is dsm's (beret, 1z8u88k7lm; Decided 24): a store's schemas
    # (dsm.schema.list {store}: each one's content hash and what the store declares over it), one
    # schema (dsm.schema.show {address}: its own, what its class is built from, once per version)
    # and a type as a store applies it (dsm.schema.show {address, store}: the store's values, once
    # per store). A class's rows are read through a Read (the catalog's: a tool's view, dsm's
    # records, dsm's documents); writes are the tool's (wim.item.update with if: the version read).
    # Every call is counted (calls): what a page's call budget and strict_loading's tests read.
    #
    # The seam the models are built over: what it answers is schemas, schema, values, views, store,
    # stores, rows and update (gateway_conformance_test.rb); call is any other method, counted (the
    # generated models' client).
    class Gateway
      # How a class's rows are read (Catalog#reads): a tool's view (view: dsm.record.list {view}:
      # its rows, every field of a record beside what the tool derives), the records dsm keeps of a
      # register type (register: dsm.record.list {type}: each row's fields), or the store's
      # documents (docs: dsm.document.list {front_matter}, kinds: those kinds alone). type and kind:
      # the record's type and kind when a view's rows do not say (wim.units': document, unit)
      Read = Data.define(:view, :register, :docs, :kinds, :type, :kind) do
        def initialize(view: nil, register: nil, docs: false, kinds: nil, type: nil, kind: nil) # rubocop:disable Metrics/ParameterLists
          super
        end

        def method = docs ? "dsm.document.list" : "dsm.record.list"
      end

      # The tools' views a schema's rows are read through when the view is there (dsm view list),
      # by the schema's address: their rows carry what the tool derives (blocked, depth, progress)
      VIEWS = { "anfs/item" => "wim", "anfs/unit" => "wim.units", "anfs/report" => "rsm" }.freeze

      # The method a schema's records are written by, by its address: a kind another writes alone is
      # read only (a report: rsm's, the generated capability; a unit, a document: dsm's, not yet here)
      WRITES = { "anfs/item" => "wim.item.update" }.freeze

      # What a row of each read holds beside the fields: a view's (the SDK's results of its list,
      # by the view's name), the records' and the documents' own
      VIEW_ROWS = { "wim" => "wim.item.list", "wim.units" => "wim.item.list", "rsm" => "rsm.report.list" }.freeze
      RECORD_KEYS = %w[path url store version commit].freeze
      DOC_KEYS = %w[path url updated linked_from frozen].freeze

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

      # A store's schemas, dependency order (dsm.schema.list {store}): each {schema, version, kinds,
      # status, source, dir, hash, declared}
      def schemas(store:) = rows_of(raw("dsm.schema.list", { "store" => store.to_s }))

      # One schema, its own (dsm.schema.show {address}): a Hash
      def schema(address) = raw("dsm.schema.show", { "address" => address.to_s })

      # A type's schema as a store applies it (dsm.schema.show {address, store}): its states,
      # moves, validates, tags and default state the store's
      def values(address, store:) = raw("dsm.schema.show", { "address" => address.to_s, "store" => store.to_s })

      # The tools' views this machine has (dsm.view.list): their names
      def views = rows_of(raw("dsm.view.list", {})).filter_map { it.is_a?(Hash) ? it["tool"] : it }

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

      # A read's rows (a Read), the where's conditions (KEY=V[,V...], the store engine's: id=a,b,c
      # the ids of a preload) where the read takes them, each a Hash of the record's fields and what
      # the read derives, in the read's order
      def rows(read, store:, where: [])
        params = rows_params(read, store:, where:)
        rows_of(raw(read.method, params)).map { row_of(read, it) }
      end

      # The params of a rows read, unsent (Relation#to_cli prints them)
      def rows_params(read, store:, where: [])
        params = { "store" => store.to_s }
        if read.docs
          params["front_matter"] = true
          params["kind"] = read.kinds.join(",") if read.kinds&.any?
        else
          params["view"] = read.view if read.view
          params["type"] = read.register if read.register
          params["where"] = where unless where.empty?
        end
        params
      end

      # The keys a read's rows hold beside the fields (what the read derives)
      def derived_keys(read)
        return DOC_KEYS if read.docs
        return RECORD_KEYS unless read.view

        method = VIEW_ROWS.fetch(read.view) { return [] }
        result = ::Anfs::SDK::RESULTS.fetch(method) { return [] }.first
        kinds = result.kinds&.fetch("unit", nil) if read.view == "wim.units"
        kinds || result.specs.keys.map { ::Anfs::SDK::Result.wire_key(it) }
      end

      # A record's changed fields written by its tool (KEY=VALUE assignments), checked against
      # the version it was read at (if:); Anfs::SDK::Stale when it changed since, CallFailed when
      # the tool refused it; NotSupported for a schema whose records the models do not write
      def update(address, store:, id:, assignment:, version: nil)
        method = WRITES.fetch(address.to_s) do
          raise NotSupported, "a record of #{address} is not written through the models (read only)"
        end
        params = { "store" => store, "id" => id, "assignment" => assignment, "yes" => true }
        params["if"] = version if version
        raw(method, params)
      end

      def inspect = "#<#{self.class.name} #{url} #{calls} calls>"

      private

      def raw(method, params)
        count!
        client.call_raw(method, params)
      end

      def count! = @lock.synchronize { @calls += 1 }

      # A list's rows: an array, or a page's
      def rows_of(result) = result.is_a?(Hash) && result.key?("rows") ? Array(result["rows"]) : Array(result)

      # A read's row as the record's fields and what the read derives: a view's as it is (its
      # kind, when it gives none, the read's), the records' and the documents' fields beside their
      # own keys
      def row_of(read, row)
        row = row.to_h.transform_keys(&:to_s)
        if read.docs
          (row["fields"] || {}).merge("path" => row["file"], "url" => row["url"], "updated" => row["updated"],
                                      "linked_from" => row["linked_from"], "frozen" => row["frozen"])
        elsif read.view
          { "type" => read.type, "kind" => read.kind }.compact.reject { |k, _| row.key?(k) }.merge(row)
        else
          (row["fields"] || {}).merge("path" => row["path"], "url" => row["url"], "store" => row["store"],
                                      "version" => row["blob"], "commit" => row["commit"])
        end
      end
    end
  end
end
