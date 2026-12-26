# frozen_string_literal: true

# The documents' pages and a unit's page (dsm format 2.1, anfs-v19zc; anfs-n5llj) against the
# ui: dsm doc list, decision and show's real --json (test/fixtures, recorded 2026-12-18 from
# anfs-dev/docs after its migration to 2.1, $HOME as /home/me).
require "plugin_helper"

# the Documents pages: what every test below shares
class DsmDocsBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def reads = (@reads ||= [])

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      "wsm.repo.list" => fixture("wsm-repo-list.json"),
      "wsm.space.list" => [],
      ["dsm.item.list", { "repo" => repo }] => fixture("list.json"),
      ["dsm.doc.list", { "repo" => repo }] => fixture("docs.json"),
      ["dsm.decision.list", { "repo" => repo }] => fixture("decisions.json"),
      ["dsm.item.show", { "ref" => "standards/roda-apps.md", "repo" => repo }] => fixture("show-roda-apps.json"),
      ["dsm.item.show", { "ref" => "anfs-v19zc", "repo" => repo }] => fixture("show-anfs-v19zc.json"),
      ["dsm.item.show", { "ref" => "toolkit-api", "repo" => repo }] => fixture("show-unit-toolkit-api.json"),
      ["dsm.feature.list", { "unit_arg" => "toolkit-api", "repo" => repo }] => [],
      ["dsm.store.show", { "repo" => repo }] => fixture("store-show.json"),
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def doc_rows = body.scan(%r{<tr class="docs-row[^"]*" data-keys-row="" data-href="/admin/docs/([^"]+)"}).flatten

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

class DsmDocsTest < DsmDocsBase
  test "has no project setting: /docs is the store of its path's (Admin: every store's)" do
    get "/admin/items/project", repo: repo, back: "/admin/docs/decisions"

    assert_equal(404, last_response.status)
  end
end

# the Documents pages: the list (/admin/docs)
class DsmDocsListTest < DsmDocsBase
  test "is every document but the logs, newest first, its description the row's second line" do
    get "/admin/docs"

    assert_predicate(last_response, :ok?)
    assert_has(reads, ["dsm.doc.list", { "repo" => repo }])
    assert_has(body, "68 documents", 'href="/admin/docs" aria-current="page"')
    dates = doc_rows.map { |path| fixture("docs.json").find { it["path"] == path }["date"] }.compact
    assert_equal(dates.sort.reverse, dates)
    assert_has(body, "Every source here already writes documents beside its work")
  end

  test "filters by type, status, unit, tag and month, and searches; a value not offered is dropped" do
    get "/admin/docs", type: "standard"
    assert_equal(["standards/roda-apps.md"], doc_rows)
    assert_has(body, "1 of 68 documents", '<option value="standard" selected>standard</option>')

    get "/admin/docs", unit: "toolkit-api", type: "research"
    assert(doc_rows.all? { it.start_with?("items/") }, doc_rows.inspect)
    assert_equal(2, doc_rows.size)

    get "/admin/docs", tags: "proposal"
    assert_has(doc_rows, "AGENT-NATIVE.md", "notes/shell-sort.md")

    get "/admin/docs", month: "2026-10"
    assert_has(doc_rows, "notes/once-eval.md")
    refute_has(doc_rows, "notes/cxm-eval.md")

    get "/admin/docs", q: "roda conventions"
    assert_equal(["standards/roda-apps.md"], doc_rows)
    clear = -> { body[%r{<form[^>]*docs-filters.*?</form>}m][/<button[^>]*data-search-clear[^>]*>/] }
    assert_has(clear.call, 'title="Clear the search"')
    refute_has(clear.call, "hidden")

    get "/admin/docs"
    assert_has(clear.call, "hidden")

    get "/admin/docs", type: "<script>"
    assert_has(body, "68 documents")
  end

  test "pages a long list (Anfs::Pager), the filters kept in its links" do
    get "/admin/docs", per: "10"
    assert_equal(10, doc_rows.size)
    assert_has(body, "1–10 of 68 documents")
  end
end

# the Documents pages: the decisions log (/admin/docs/decisions)
class DsmDecisionsTest < DsmDocsBase
  test "is every ADR and every unit's decision, newest first, each opening where it is written" do
    get "/admin/docs/decisions"

    assert_predicate(last_response, :ok?)
    assert_has(body, 'href="/admin/docs/decisions" aria-current="page"', "95 decisions")
    assert_has(body, 'data-href="/admin/docs/adr/anfs-001-shell-bands-and-events.md" data-kind="adr"',
               'data-href="/admin/units/catalog#d1" data-kind="unit"')
    dates = body.scan(%r{<tr class="decision-row.*?tabular-nums">([0-9-]+)</td>}m).flatten
    assert_equal(dates.sort.reverse, dates)
  end

  test "filters by kind, status, unit and month" do
    get "/admin/docs/decisions", kind: "adr"
    assert_equal(2, body.scan('data-kind="adr"').size)
    refute_has(body, 'data-kind="unit"')

    get "/admin/docs/decisions", unit: "catalog"
    assert_has(body, "catalog D1")
  end
end

# the Documents pages: a document (/admin/docs/<path>)
class DsmDocumentTest < DsmDocsBase
  test "shows its text, and its relations both ways: its unit, the items it names, what links to it" do
    get "/admin/docs/standards/roda-apps.md"

    assert_predicate(last_response, :ok?)
    assert_has(reads, ["dsm.item.show", { "ref" => "standards/roda-apps.md", "repo" => repo }])
    assert_has(body, "<title>Roda apps: conventions · anfs</title>", ">standard<", "stable",
               "How anfs builds its web apps", '<a href="/admin/units/toolkit-api">toolkit-api</a>',
               '<a href="/admin/items/anfs-n5llj">anfs-n5llj</a>',
               '<a href="/admin/items/anfs-v19zc">items/anfs-v19zc-dsm-documents-one-typed-class-' \
               "beside.md</a>",
               '<a href="/admin/docs/README.md">README.md</a>', "hash_branches")
    refute_has(body, "<h1>Roda apps: conventions</h1>") # its # line: the page's heading
  end

  test "refuses a path that leaves the source, and says what dsm said for one it does not know" do
    get "/admin/docs/../dsm.yml"
    assert_equal(404, last_response.status)

    get "/admin/docs/notes/nope.md"
    assert_has(body, "dsm did not answer", "no fixture for dsm.item.show", "notes/nope.md")
  end
end

# the Documents pages: an item's typed attachments
class DsmAttachmentsTest < DsmDocsBase
  test "are a Documents section of its page: type, title, what it concluded" do
    get "/admin/items/anfs-v19zc"

    section = body[%r{<section class="items-section docs-section">.*?</section>}m]
    assert_has(section, 'data-type="research" data-relation="attached"',
               'href="/admin/docs/items/anfs-v19zc-dsm-documents-one-typed-class-beside.research.md"',
               "Documents in dsm sources: inventory and survey",
               "Every source here already writes documents")
  end
end

# the Documents pages: a unit's page (/admin/units/<unit>)
class DsmUnitDocsTest < DsmDocsBase
  test "has its objective, its open items (the list's component), its documents and its text" do
    get "/admin/units/toolkit-api"

    assert_predicate(last_response, :ok?)
    assert_has(body, "<title>toolkit-api · anfs</title>", "The toolkit has one API on a host",
               'href="/admin/items?unit=toolkit-api"',
               'data-href="/admin/items/anfs-skck?back=%2Fadmin%2Funits%2Ftoolkit-api"',
               'href="/admin/docs/standards/roda-apps.md"', "of the unit", "of an item (anfs-xhlj)",
               'href="/admin/docs/decisions?unit=toolkit-api"', "units-about")
    assert_has(body, '<turbo-frame id="items-page" target="_top">')
  end

  test "sorts its items as asked, in its own address" do
    get "/admin/units/toolkit-api", sort: "id", dir: "asc"

    assert_has(body, 'href="/admin/units/toolkit-api?sort=id&dir=desc"')
  end
end

# the Documents pages: a request that names a store (?repo=) is nothing to them (anfs-r569a): no
# link names one
class DsmDocsProjectTest < DsmDocsBase
  test "names no store in the list's tabs, rows, filter form and Clear" do
    get "/admin/docs", repo: repo, type: "standard"

    assert_has(body, %(href="/admin/docs" aria-current="page"), %(href="/admin/docs/decisions"),
               %(data-href="/admin/docs/standards/roda-apps.md"), %(<a href="/admin/docs" class="self-center text-sm"))
    refute_has(body, "repo=", 'name="repo"')
  end

  test "names none in the decisions' rows and a document's relations and breadcrumb" do
    get "/admin/docs/decisions", repo: repo
    assert_has(body, %(data-href="/admin/units/catalog#d1" data-kind="unit"))

    get "/admin/docs/standards/roda-apps.md", repo: repo
    assert_has(body, %(<a href="/admin/units/toolkit-api">toolkit-api</a>),
               %(<a href="/admin/items/anfs-n5llj">anfs-n5llj</a>), %(<a href="/admin/docs" class=))
    refute_has(body, "repo=")
  end
end
