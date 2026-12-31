# frozen_string_literal: true

module WimUi
  # The items list and an item's page on the models (anfs-model, keel: anfs-klmu0; cloud,
  # anfs-7dl17, its two pages): a store's Item built from its item type (wim.type.show: Quire's,
  # as the store applies it), its Unit from the document type's kind unit (cove), its associations
  # from the schema (unit, blocked_by, blocks,
  # external_blocked_by), read through the ui's one connection (the app's Anfs::RPC#models: the
  # toolkit API, where anfsd answers the store engine's reads from its cache by the store's
  # version, else forwards them to dsmd, else runs the tool). A page's reads are its relations'
  # and their preloads, under strict_loading (an association read lazily raises in development
  # and the tests, and is logged in production), each one counted call: the list's every item and
  # their units (2 a store), an item's own row, its unit, blocked_by, blocks and reports (5), its record
  # (dsm.record.show: its body, log, commits, documents and refs), its graph both ways (wim graph
  # show) and its questions (dsm question list). Every other page reads the SDK's results.
  module Models
    # The plugin's own additions to the built classes (models/item.rb: the row's store's repo)
    EXTENSIONS = File.expand_path("../models", __dir__)
    LOCK = Mutex.new
    # The registries built, by the client they read through (a test's FakeTools, the ui's rpc), then
    # by store
    KEPT = ObjectSpace::WeakKeyMap.new

    module_function

    # The client the models read through: the ui's (scope: the app answering the request)
    def client(scope) = scope.opts.fetch(:rpc).models

    # A store's models (its repo: a wsm repository id), built once from its types: the first time
    # dsm.store.show and wim.type.show (the item's, the document's), none after; what each request located
    # forgotten (reset!)
    def registry(scope, repo)
      registry = kept(client(scope), repo)
      registry.reset!
      registry
    end

    # A store's registry, built the first time
    def kept(client, repo) = LOCK.synchronize { (KEPT[client] ||= {})[repo] ||= build(client, repo) }

    def build(client, repo)
      Anfs::Model.load(store: repo, client:, extensions: EXTENSIONS).tap do |registry|
        registry.model(:item).action_on_strict_loading_violation = violation
        Workflow.learn(repo, registry.schema)
      end
    end

    # What a lazy association read does: raises (development, the tests), else is logged
    def violation = ENV["RACK_ENV"] == "production" ? :log : :raise

    # The items of every store a page lists (the page's and each above it; Admin's every store's),
    # each store's with its units, as one Anfs::Result: its rows the records, each of a store other
    # than the page's given that store's repo; the first failure when none was read
    def list(scope, project, projects)
      results = stores(project, projects).map { |repo| [repo, items(scope, repo)] }
      read = results.select { |_, result| result.ok? }
      return results.first&.last if read.empty?

      rows = read.flat_map { |repo, result| mark(result.rows, repo, project) }
      Anfs::Result.new(rows:, error: nil, exit_code: 0)
    end

    # The repos of the stores a page lists: Admin's every store, else the page's and those above it
    def stores(project, projects)
      (project.equal?(EVERY) ? projects.map(&:repo) : [project.repo, *above(project, projects)]).uniq
    end

    # Each record its store's repo, when that is not the page's
    def mark(records, repo, project)
      other = repo unless repo == project.repo
      records.each { it.repo = other }
    end

    # The repos of the stores above a store (its parent spaces' docs: anfs-hw0r8), those of another
    # organisation too (WimUi.store_repos: every store the ui addresses)
    def above(project, projects)
      repos = WimUi.store_repos.merge(projects.to_h { [it.name, it.repo] })
      project.above.filter_map { repos[it] }
    end

    # A store's items, their units preloaded: two calls
    def items(scope, repo)
      result { registry(scope, repo).model(:item).in(repo).strict_loading.preload(:unit).to_a }
    end

    # An item's page's reads: the item (its unit, blocked_by and blocks preloaded), its record (its
    # body and what dsm says of it), its graph and its questions at once; then its
    # external_blocked_by from the record's front matter, located in each store reachable here.
    # [item (nil: none of that id), record, graph, questions], each but the item an Anfs::Result
    def page(scope, plugin, project, id)
      item, (record, fields), graph, questions = WimUi.concurrently(*reads(scope, plugin, project.repo, id))
      [located(item, fields), record, graph, questions]
    end

    def reads(scope, plugin, repo, id)
      [-> { result { item(scope, repo, id) } },
       -> { record(scope, repo, id) },
       -> { plugin.read { it.wim.graph.show(id_arg: id, store: repo) } },
       -> { plugin.read(&Questions.call(id, repo)) }]
    end

    # The item read (its external_blocked_by located), nil (none of that id) or the failed read
    def located(result, fields)
      return result unless result.ok?

      result.rows&.tap { external!(it, fields) }
    end

    def item(scope, repo, id)
      model = registry(scope, repo).model(:item)
      model.in(repo).strict_loading.preload(:unit, :blocked_by, :blocks, *reports(model)).where(id:).first
    end

    # The reports that name an item (Quire's document of kind report: its item_ids' inverse,
    # item.reports; scholar, anfs-9w5zq; treasure, anfs-ax51s), preloaded where the models have
    # Report (the store's document type has the kind): one call, rsm's view
    def reports(model) = model.reflect_on_association(:reports) ? [:reports] : []

    # dsm record show <id>: the record as the store keeps it (front matter, body, sections, the
    # commits that name it, its documents, refs and backlinks): [an Anfs::Result, typed for the
    # page; its front matter as read, for the model (nil when it failed)]
    def record(scope, repo, id)
      raw = client(scope).call_raw("dsm.record.show", { "ref" => id, "store" => repo })
      [Anfs::Result.new(rows: Anfs::SDK::Tools::Dsm::Record::ShowResult.from(raw), error: nil, exit_code: 0),
       (raw["fields"] if raw.is_a?(Hash))]
    rescue Anfs::SDK::Error => e
      [failure(e), nil]
    end

    # The record's front matter is the item's (what its view lacks: external_blocked_by), so its
    # preload reads no front matter of its own; then the stores it names, one call each
    def external!(item, fields)
      item.stored!(item.class.reader.decode(fields)) if fields.is_a?(Hash)
      Anfs::Model::Quire::Preloader.run(item.class, [item], ["external_blocked_by"], strict: true)
    end

    # An item's external_blocked_by located: [gid, record or nil (its store not reachable here, or
    # no such record)]; no call (the preload located them)
    def externals(item)
      locator = item.class.registry.locator
      Array(item.external_blocked_by).grep(GlobalID).map { |gid| [gid, locate(locator, gid)] }
    end

    def locate(locator, gid)
      locator.locate(gid)
    rescue Anfs::Model::Error
      nil
    end

    # The block's value as an Anfs::Result, the models' and the SDK's errors as its error
    def result
      Anfs::Result.new(rows: yield, error: nil, exit_code: 0)
    rescue Anfs::SDK::Error, Anfs::Model::Error => e
      failure(e)
    end

    def failure(error)
      remote = error.is_a?(Anfs::SDK::RemoteError)
      # the API not reached: no exit, no code (Anfs::Result#unreachable?)
      exit_code = if remote then error.exit_code
                  elsif !error.is_a?(Anfs::SDK::ConnectionError) then 1
                  end
      Anfs::Result.new(rows: nil, error: error.message, exit_code:,
                       command: (error.command if remote), code: (error.code if remote))
    end

    def forget = LOCK.synchronize { KEPT.clear }.then { Workflow.forget }
  end
end
