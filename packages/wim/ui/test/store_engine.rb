# frozen_string_literal: true

# The reads the models make (anfs-model's gateway: keel, anfs-klmu0), answered from the same fixtures
# the plugin's other pages read, as the store engine answers them: dsm record list --view wim's rows
# are wim list's (packages/dsm/tests/views.bats holds them equal), its --type items rows their front
# matter, dsm record show the record wim show gives (its body, sections, commits, fields), the view
# wim.units (wim list --kind unit's rows) the units the rows name, the store's schemas the core's
# ModelSchemas (the kernel's; the store's item states fixtures/item-type.json's, recorded from
# `wim type show --json`). A store is named by its id
# (the models') or its wsm repository id (the pages'), dsm.store.list's fixture saying which is
# which. A test that changes a fixture (a list, an item) changes what the models read too. A
# report is the document type's kind report: its reports (the vendored models' view of them, rsm's
# name kept until the models are regenerated: beret stage 8) the test's rsm.report.list of the
# store, none by default: an item's reports are their item_ids' inverse.
module StoreEngine
  # The schema's fields an item's front matter holds (fixtures/item-type.json's fields)
  FIELDS = %w[type id title kind state unit_id blocked_by_ids external_blocked_by needs created_at closed_at
              repo_names name objective priority refs generated verified tags status].freeze

  module_function

  # The answer to a model's read, from fixtures (a test's Hash, by [method, params]); nil when the
  # read is none of theirs, or the test gives its answer itself (a failure, a record of its own):
  # the test's fixtures answer it. A store's show is always the engine's (over the test's own: its
  # id and its source the store's, every store its own id, as dsm gives them)
  def answer(method, params, fixtures, item_type:)
    return if method != "dsm.store.show" && fixtures.key?([method, params])
    return ModelSchemas.answer(method, params, item_type:) if ModelSchemas.handles?(method)

    READS[method]&.call(params, fixtures)
  end

  READS = {
    "dsm.store.show" => ->(params, fixtures) { store_show(params["store"], fixtures) if params.key?("store") },
    "dsm.record.list" => lambda do |params, fixtures|
      if params["view"] == "wim.units" || params["type"] == "units"
        units = unit_list({ "store" => params["store"], "unit" => units_of(params["where"]) }, fixtures)
        params["view"] ? units : units.map { DocumentEngine.unit_record(it) }
      elsif params["view"] == "rsm" || params["type"] == "reports"
        ReportEngine.list(params, fixtures)
      elsif params["view"] || params["type"]
        record_list(params, fixtures)
      end
    end,
    "dsm.record.show" => lambda do |params, fixtures|
      fixtures[["wim.item.show", { "ref" => params["ref"], "store" => params["store"] }]]
    end,
    "dsm.record.resolve" => ->(params, fixtures) { Array(params["ref_arg"]).map { ResolveEngine.row(it, fixtures) } }
  }.freeze

  # dsm store show's object for a store (the test's own fixture, else one made from dsm store list's
  # row), its id and its source's the row's
  def store_show(name, fixtures)
    row = store_row(name, fixtures) or return { "exit" => 1, "error" => "no store #{name}" }
    shown = fixtures.fetch(["dsm.store.show", { "store" => name }]) { {} }
    shown.merge("id" => store_id(row, fixtures), "store" => row["store"], "space" => row["space"],
                "prefix" => row["prefix"],
                "source" => (shown["source"] || {}).merge("id" => row["source_id"], "path" => row["source"]))
  end

  # A store's id: its row's, unless an earlier row has it too (a test's second store, made from the
  # first's row), then one of its own
  def store_id(row, fixtures)
    first = Array(fixtures["dsm.store.list"]).find { it["id"] == row["id"] }
    first.equal?(row) || first.nil? ? row["id"] : "#{row["store"]}-#{row["id"]}"
  end

  # A store's dsm store list row by any of its names: its id, its wsm repository id, its label
  # (a store dsm knows by its directory alone, no source id: its space's, by the repo's space)
  def store_row(name, fixtures)
    rows = Array(fixtures["dsm.store.list"])
    rows.find { [store_id(it, fixtures), it["source_id"], it["store"]].include?(name) } ||
      rows.find { it["source_id"].to_s.empty? && it["space"] == name.to_s.split("/").first }
  end

  # A store's wsm repository id: its row's source id, else (dsm knows it by its directory alone) its
  # space's docs
  def repo_of(row) = row["source_id"].to_s.empty? ? "#{row["space"]}/docs" : row["source_id"]

  # The store's items (wim list's rows: its own, a list up the tree has the stores above too), as
  # the view's rows or as records with their front matter, those the where's KEY=V[,V...] match
  def record_list(params, fixtures)
    row = store_row(params["store"], fixtures) or return { "exit" => 1, "error" => "no store #{params["store"]}" }
    list = list_of(row, fixtures) or return { "exit" => 1, "error" => "no list of #{params["store"]}" }

    rows = store_rows(list, repo_of(row), params["where"], fixtures)
           .select { [nil, row["store"]].include?(it["store"]) && where?(it, params["where"]) }
    params["view"] ? rows : rows.map { { "id" => it["id"], "type" => "items", "fields" => it.slice(*FIELDS) } }
  end

  # A store's list: wim list's (its own, or up the tree), else (a store above another) its rows in
  # that one's list up the tree
  def list_of(row, fixtures)
    own = { "store" => repo_of(row) }
    fixtures[["wim.item.list", own]] || fixtures[["wim.item.list", own.merge("up" => true)]] ||
      above_rows(row, fixtures)
  end

  # A store's rows in the lists of the stores below it (wim list --up: each row's store its label)
  def above_rows(row, fixtures)
    lists = fixtures.select { |key, value| key.is_a?(Array) && key.first == "wim.item.list" && value.is_a?(Array) }
    rows = lists.values.flatten.select { it["store"] == row["store"] }
    rows.empty? ? nil : rows.uniq { it["id"] }
  end

  # The store's records: its list's rows; a read by ids or by what names an item (an item's page
  # and its preloads) finds too the items the test's shows and graphs give: wim show's over the
  # list's row of that id (the page's truth: a test changes the item it shows), a graph's rows where
  # no list or show has the id
  SHOWN_ONLY = %w[fields body sections commit_log documents files refs backlinks items].freeze

  def store_rows(list, repo, wheres, fixtures)
    return list if Array(wheres).none? { it.start_with?("id=", "blocked_by_ids=") }

    rows = list.to_h { [it["id"], it] }
    shows(fixtures, repo, "wim.item.show").each do |shown|
      next if shown["kind"] == "unit" || !shown["id"]

      rows[shown["id"]] = rows.fetch(shown["id"], {}).merge(shown.except(*SHOWN_ONLY))
    end
    shows(fixtures, repo, "wim.graph.show").flatten.each { rows[it["id"]] ||= it }
    rows.values
  end

  # The test's answers to a method of a store's (wim show's records, wim graph show's rows)
  def shows(fixtures, repo, method)
    fixtures.filter_map do |key, value|
      next unless key.is_a?(Array) && key.first == method

      value if key.last.is_a?(Hash) && key.last["store"] == repo && [Hash, Array].include?(value.class)
    end
  end

  def where?(row, wheres)
    Array(wheres).all? do |where|
      key, values = where.split("=", 2)
      values = values.to_s.split(",")
      value = row[key]
      value.is_a?(Array) ? value.map(&:to_s).intersect?(values) : values.include?(value.to_s)
    end
  end

  # The units a units' view's where asks (unit=a,b: the models' preload, anfs-a58qo; id=a,b their
  # records')
  def units_of(wheres)
    Array(wheres).filter_map { it.split("=", 2).last if it.start_with?("id=") }.flat_map { it.split(",") }
  end

  # wim list --kind unit's rows of the units asked (unit: a list or a comma list), each its objective
  # when the test's unit (wim show <unit>) says it; the view wim.units's the same (dsm's views.bats
  # holds them equal)
  def unit_list(params, fixtures)
    row = store_row(params["store"], fixtures)
    repo = row ? repo_of(row) : params["store"]
    Array(params["unit"]).flat_map { it.to_s.split(",") }.map do |unit|
      shown = fixtures[["wim.item.show", { "ref" => unit, "store" => repo }]]
      objective = shown.is_a?(Hash) ? shown.dig("fields", "objective") : nil
      { "id" => unit, "kind" => "unit", "state" => "active", "objective" => objective, "items" => nil, "open" => nil,
        "done" => nil }
    end
  end
end

# The fixtures' workflow (fixtures/item-type.json's states, categories and priorities), as a store's
# models learn it when first read (WimUi::Workflow): a test of a model or a view alone has it too
module StoreEngine
  # (after the plugin is loaded: a test's setup, after plugin_app)
  def self.learn_fixtures!
    type = JSON.parse(File.read(File.join(__dir__, "fixtures", "item-type.json")))
    shows = ModelSchemas.shows(type).values_at("anfs/record", "anfs/item")
    values = { "item" => Anfs::Model::Schemas::Values.new("item", type) }
    WimUi::Workflow.learn("fixtures", Anfs::Model::Quire::Schema.new(*shows, values:))
  end
end

# The store's document type (Quire 3: a unit is its kind unit, cove): wim type show document's
# answer, and a unit's record as the store engine gives it
module DocumentEngine
  module_function

  def document_type = (@document_type ||= JSON.parse(File.read(File.join(__dir__, "fixtures", "document-type.json"))))

  # wim type show's answer: the item type, or the document type (type: document)
  def type_show(params, item_type) = params["type"] == "document" ? document_type : item_type

  # A unit's record as dsm record list --type units gives it: its front matter
  def unit_record(row)
    { "id" => row["id"], "type" => "units",
      "fields" => { "type" => "document", "kind" => "unit", "id" => row["id"], "state" => row["state"],
                    "objective" => row["objective"] }.compact }
  end
end

# The store's reports, the document type's kind report (the test's rsm.report.list of it: the
# view's rows), as the view's rows or as records with their front matter (type: document,
# kind: report, the kind's fields), those the where's match
module ReportEngine
  module_function

  # The fields the document type's kind report has (x-quire-kinds naming it, or none)
  def fields
    @fields ||= DocumentEngine.document_type.dig("schema", "properties")
                              .select { |_, p| (p["x-quire-kinds"] || ["report"]).include?("report") }.keys
  end

  def list(params, fixtures)
    row = StoreEngine.store_row(params["store"], fixtures) or
      return { "exit" => 1, "error" => "no store #{params["store"]}" }
    reports = Array(fixtures[["rsm.report.list", { "store" => StoreEngine.repo_of(row) }]])
              .select { StoreEngine.where?(it, params["where"]) }
    return reports if params["view"]

    kind = { "type" => "document", "kind" => "report" }
    reports.map { { "id" => it["id"], "type" => "reports", "fields" => kind.merge(it.slice(*fields)) } }
  end
end

# dsm record resolve's row for a bare id (thistle, anfs-mdzl4: the store that has it, from every
# store's, as each store's index is asked): found in the store whose list or show has it
module ResolveEngine
  module_function

  def row(id, fixtures)
    row = Array(fixtures["dsm.store.list"]).find do |store|
      repo = StoreEngine.repo_of(store)
      Array(fixtures[["wim.item.list", { "store" => repo }]]).any? { it["id"] == id } ||
        fixtures.key?(["wim.item.show", { "ref" => id, "store" => repo }])
    end
    return { "ref" => id, "status" => "missing" } unless row

    { "ref" => id, "status" => "found", "store" => row["store"], "id" => id,
      "store_id" => StoreEngine.store_id(row, fixtures) }
  end
end
