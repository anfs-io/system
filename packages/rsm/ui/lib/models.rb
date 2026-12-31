# frozen_string_literal: true

module RsmUi
  # The reports on the models (anfs-model: Quire's document of kind report, scholar anfs-9w5zq;
  # treasure, anfs-ax51s): a store's Report built from its document type's kind report (wim.type.show
  # document) beside its Item (wim.type.show),
  # read through the ui's one connection (the app's Anfs::RPC#models: the toolkit API, where anfsd
  # answers the store engine's reads from its cache by the store's version, else dsmd, else the
  # tool). The list is rsm's view's rows (dsm.record.list {view: rsm}: rsm report list's, one
  # call); a report is its row, its front matter (the fields the view lacks: its findings, its
  # scores, one call) and its items (done, dropped and added: its associations, one call each).
  module Models
    LOCK = Mutex.new
    # The registries built, by the client they read through (a test's FakeTools, the ui's rpc), then
    # by store
    KEPT = ObjectSpace::WeakKeyMap.new

    module_function

    def client(scope) = scope.opts.fetch(:rpc).models

    # A store's models, built once (dsm.store.show, wim.type.show: the item and document types), what
    # each request located forgotten (reset!)
    def registry(scope, store)
      registry = LOCK.synchronize { (KEPT[client(scope)] ||= {})[store] ||= Anfs::Model.load(store:, client: client(scope)) }
      registry.reset!
      registry
    end

    def reports(scope, store) = registry(scope, store).model(:report).in(store)

    # The store's reports (rsm's view's rows), as Reports, in an Anfs::Result
    def list(scope, store) = result { reports(scope, store).to_a.map { RsmUi.report(it) } }

    # One report, its items preloaded: [the Report (nil: none of that id), the record], in an
    # Anfs::Result
    def find(scope, store, id)
      result do
        record = reports(scope, store).preload(:done_items, :dropped_items, :added_items).where(id:).first
        record && [RsmUi.report(record), record]
      end
    end

    # The block's value as an Anfs::Result, the models' and the SDK's errors as its error
    def result
      Anfs::Result.new(rows: yield, error: nil, exit_code: 0)
    rescue Anfs::SDK::Error, Anfs::Model::Error => e
      Anfs::Result.new(rows: nil, error: e.message, exit_code: (e.respond_to?(:exit_code) ? e.exit_code : 1) || 1)
    end

    def forget = LOCK.synchronize { KEPT.clear }
  end
end
