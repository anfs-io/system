# frozen_string_literal: true

# The generic pages of a store's records (beret, 1z8u88k7lm, T047, T048): every kind from its
# schema on the SDK's models (the store's schemas the core's ModelSchemas: the kernel's, recorded
# from dsm schema show, their ui: hints schema.yml's), no plugin of its own; a plugin's
# record_view and record_list (the ui's Plugin DSL, test/fixtures/plugins/claim) drawn in their
# place only where the store has the schema. The store's rows are the store engine's as the
# models read them (dsm.record.list of a view, dsm.document.list of the documents' front matter).
require "plugin_helper"

class DsmRecordsBase < PluginTest
  REPO = "anfs-dev/docs"
  STORE = "tkj76y3abc"
  CLAIM = File.expand_path("fixtures/plugins/claim", __dir__)

  ITEMS = [
    { "id" => "anfs-aaaa1", "kind" => "task", "state" => "ready", "title" => "Draw the records", "unit_id" => "ui",
      "priority" => 2, "created_at" => "2026-12-20T10:00:00+08:00", "blocked_by_ids" => ["anfs-aaaa2"] },
    { "id" => "anfs-aaaa2", "kind" => "bug", "state" => "done", "title" => "A field lost", "unit_id" => "ui",
      "priority" => 1, "created_at" => "2026-12-21T10:00:00+08:00", "blocked_by_ids" => [] },
    { "id" => "anfs-aaaa3", "kind" => "task", "state" => "draft", "title" => "Facet the kinds", "unit_id" => "ui",
      "priority" => 3, "created_at" => "2026-12-22T10:00:00+08:00", "blocked_by_ids" => [] }
  ].freeze
  DOCS = [
    { "type" => "document", "kind" => "adr", "id" => "anfs-dddd1", "title" => "Use dsm", "name" => "use-dsm",
      "status" => "accepted", "created_at" => "2026-12-03T10:00:00+08:00", "item_ids" => ["anfs-aaaa1"] },
    { "type" => "document", "kind" => "adr", "id" => "anfs-dddd2", "title" => "Drop the copies",
      "name" => "drop-copies", "status" => "proposed", "created_at" => "2026-12-05T10:00:00+08:00" },
    { "type" => "document", "kind" => "note", "id" => "anfs-nnnn1", "title" => "A note",
      "created_at" => "2026-12-02T10:00:00+08:00" }
  ].freeze

  def dir = (@dir ||= File.expand_path("..", __dir__))
  def reads = (@reads ||= [])
  def body = last_response.body
  def without = []
  # the plugins loaded beside dsm's: the claim's (a test of the generic pages alone: none)
  def also = [CLAIM]

  def answer(method, params)
    return ModelSchemas.answer(method, params, without:) if ModelSchemas.handles?(method)

    reads = { "dsm.store.list" => -> { fixture("store-list.json") },
              DsmUi::WSM_REPOS.first => -> { fixture("wsm-repo-list.json") }, DsmUi::WSM_SPACES.first => -> { [] },
              "dsm.store.show" => -> { fixture("store-show.json") }, "dsm.record.list" => -> { records(params) },
              "dsm.document.list" => -> { docs(params) }, "dsm.record.show" => -> { show(params["ref"]) } }
    reads.fetch(method) { -> { { "exit" => 1, "error" => "no fixture for #{method} #{params}" } } }.call
  end

  def records(params)
    case params["view"]
    when "wim" then ITEMS
    when "wim.units" then [{ "id" => "ui", "state" => "active", "objective" => "The ui" }]
    else []
    end
  end

  def docs(params)
    kinds = params["kind"]&.split(",")
    DOCS.select { kinds.nil? || kinds.include?(it["kind"]) }.map do |f|
      { "file" => "/home/me/spaces/anfs-dev/docs/records/#{f["id"]}.md", "url" => nil,
        "updated" => f["created_at"], "fields" => f }
    end
  end

  def show(ref)
    record = (ITEMS + DOCS).find { it["id"] == ref }
    return { "exit" => 1, "error" => "dsm: no record #{ref}" } unless record

    record.merge("body" => "# #{record["title"]}\n\nWhy it is so: the **store** says.\n")
  end

  def setup
    super
    plugin_app(dir, also:) do |method, params|
      reads << [method, params]
      answer(method, params)
    end
    DsmUi::Records.forget
  end
end

# A schema no plugin claims: its pages are the generic ones
class DsmRecordsTest < DsmRecordsBase
  test "lists every kind of the store's from its schemas, a kind with no class of its own among them" do
    get "/admin/records"

    assert_predicate last_response, :ok?
    index = body[%r{<section class="records-index">.*?</section>}m]
    assert_has index, 'href="/admin/records/task"', 'href="/admin/records/note"', 'href="/admin/records/report"',
               'href="/admin/records/feature"', ">Decisions<", ">Reports<"
  end

  test "a kind's list: its columns and facets from its fields, an enum a facet, the state's choices the store's" do
    get "/admin/records/task"

    assert_predicate last_response, :ok?
    assert_has body, "2 tasks", 'data-id="anfs-aaaa1"', 'data-id="anfs-aaaa3"', 'data-sort-key="state"'
    refute_has body, 'data-id="anfs-aaaa2"' # a bug
    sidebar = body[%r{<aside id="record-filters".*?</aside>}m]
    assert_has sidebar, 'name="state" value="ready"', 'name="priority"'
    refute_has sidebar, 'name="kind"' # the list is one kind's
    # a field no task gives (status: a plan's) is no column, and no facet though it has an enum
    refute_has body, 'data-sort-key="status"', 'data-sort-key="name"'
    refute_has sidebar, 'name="status"'
    assert_has body, ">2026-12-22 10:00<" # a time to the minute

    get "/admin/records/task", state: "draft"
    assert_has body, "1 of 2 tasks", 'data-id="anfs-aaaa3"'
  end

  test "a record's page: its front matter, its body, its links each at its own page" do
    get "/admin/records/task/anfs-aaaa1"

    assert_predicate last_response, :ok?
    assert_has body, "Draw the records", "<strong>store</strong>", 'data-schema="anfs/item"'
    fields = body[%r{<dl class="records-fields.*?</dl>}m]
    assert_has fields, ">priority<", ">2<", ">ready<", ">2026-12-20 10:00<"
    refute_has fields, ">type<", ">title<" # the heading's
    links = body[%r{<dl class="records-links.*?</dl>}m]
    assert_has links, 'href="/admin/records/item/anfs-aaaa2"', 'href="/admin/records/document/ui"'
    assert_has reads, ["dsm.record.show", { "ref" => "anfs-aaaa1", "store" => REPO }]
  end

  test "a type's page of a record is its kind's; an id none has, a kind none is: 404" do
    get "/admin/records/item/anfs-aaaa2"
    assert_equal "/admin/records/bug/anfs-aaaa2", URI(last_response.location).path

    get "/admin/records/task/anfs-zzzz9"
    assert_equal 404, last_response.status
    get "/admin/records/nothing"
    assert_equal 404, last_response.status
  end
end

# A plugin's record_view and record_list of anfs/adr: in its place where the store has the schema
class DsmRecordsClaimTest < DsmRecordsBase
  test "draws a plugin's record_view and record_list of a schema the store has" do
    get "/admin/records/adr/anfs-dddd1"
    assert_predicate last_response, :ok?
    assert_has body, '<article class="claimed-adr">The decision anfs-dddd1: use-dsm</article>'
    refute_has body, "records-front-matter"

    get "/admin/records/adr"
    assert_has body, '<ul class="claimed-adrs"><li>anfs-dddd1</li><li>anfs-dddd2</li></ul>'
  end

  test "the generic pages of the store's other kinds, the claim beside them" do
    get "/admin/records/note/anfs-nnnn1"

    assert_predicate last_response, :ok?
    assert_has body, "records-front-matter", "A note"
    refute_has body, "claimed-adr"
  end
end

# The same store without anfs/adr: the claim is none here, its records documents of their kind
class DsmRecordsNoSchemaTest < DsmRecordsBase
  def without = %w[anfs/adr]

  test "shows no claim where the store has not the schema" do
    get "/admin/records"
    assert_predicate last_response, :ok?
    refute_has body, 'href="/admin/records/adr"'

    get "/admin/records/adr/anfs-dddd1"
    assert_equal 404, last_response.status
    get "/admin/records/document"
    assert_predicate last_response, :ok?
    refute_has body, "claimed-adr"
  end
end

# A schema's ui: hints (schema.yml's ui: label, columns, facets, sort) on its generic list: no
# plugin claims it here
class DsmRecordsHintsTest < DsmRecordsBase
  def also = []

  test "a schema's ui: hints: its label, its columns and facets, its order" do
    get "/admin/records/adr"

    assert_predicate last_response, :ok?
    assert_has body, "<h1>Decisions</h1>", "2 adrs", 'data-sort-key="name"', 'data-sort-key="created_at"'
    assert_equal %w[anfs-dddd2 anfs-dddd1], body.scan(/data-id="(anfs-dddd\d)"/).flatten, "created_at desc"
    sidebar = body[%r{<aside id="record-filters".*?</aside>}m]
    assert_has sidebar, 'name="status" value="accepted"'
  end

  # 5vye2sapoc: the models read the store's documents (dsm.document.list, 5 s on a store of 1600
  # files) afresh on every page, past the ui's cache; now only what anfsd keeps by the store's
  # version is asked again (KEPT_BY_VERSION), as on every other page
  test "a kind's list again: the store's documents and schemas are the ui's cache's, not read again" do
    get "/admin/records/adr"
    assert_predicate last_response, :ok?
    assert_has reads.map(&:first), "dsm.document.list"

    reads.clear
    get "/admin/records/adr"

    assert_predicate last_response, :ok?
    assert_has body, "2 adrs"
    assert_empty reads.map(&:first) - KEPT_BY_VERSION, "only what anfsd keeps by version is asked again"
  end
end
