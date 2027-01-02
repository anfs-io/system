# frozen_string_literal: true

# The documents' pages (dsm format 2.1, anfs-v19zc) against the ui: dsm document list, decision and
# show's real --json (test/fixtures, recorded 2026-12-18 from anfs-dev/docs after its migration to
# 2.1, $HOME as /home/me; decisions.json both logs, the ADRs dsm decision list's and the units'
# wim list --kind decision's now: anfs-rp3dk). An item's and a unit's documents are wim's plugin's
# sections (its documents_test.rb).
require "plugin_helper"

# the Documents pages: what every test below shares
class DsmDocsBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def reads = (@reads ||= [])

  def decisions = (@decisions ||= fixture("decisions.json"))

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      DsmUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      DsmUi::WSM_SPACES => [],
      ["dsm.document.list", { "store" => repo }] => fixture("docs.json"),
      ["dsm.decision.list", { "store" => repo }] => decisions.select { it["kind"] == "adr" },
      ["wim.item.list", { "kind" => "decision", "store" => repo }] => decisions.select { it["kind"] == "decision" },
      ["dsm.record.show", { "ref" => "standards/roda-apps.md", "store" => repo }] => fixture("show-roda-apps.json")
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
    assert_has(reads, ["dsm.document.list", { "store" => repo }])
    assert_has(body, "68 documents", 'href="/admin/docs" aria-current="page"')
    dates = doc_rows.map { |path| fixture("docs.json").find { it["path"] == path }["date"] }.compact
    assert_equal(dates.sort.reverse, dates)
    assert_has(body, "Every source here already writes documents beside its work")
  end

  test "filters by kind, status, unit, tag and month, and searches; a value not offered is dropped" do
    get "/admin/docs", kind: "standard"
    assert_equal(["standards/roda-apps.md"], doc_rows)
    assert_has(body, "1 of 68 documents", '<option value="standard" selected>standard</option>')

    get "/admin/docs", unit: "toolkit-api", kind: "research"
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

    get "/admin/docs", kind: "<script>"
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
               'data-href="/admin/units/catalog#d1" data-kind="decision"')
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

  test "shows the ADRs alone where the units' decisions cannot be read (no wim)" do
    fixtures.delete(["wim.item.list", { "kind" => "decision", "store" => repo }])
    get "/admin/docs/decisions"

    assert_predicate(last_response, :ok?)
    assert_has(body, "2 decisions", 'data-kind="adr"')
    refute_has(body, 'data-kind="unit"')
  end
end

# the Documents pages: a document (/admin/docs/<path>)
class DsmDocumentTest < DsmDocsBase
  test "shows its text, and its relations both ways: its unit, the items it names, what links to it" do
    get "/admin/docs/standards/roda-apps.md"

    assert_predicate(last_response, :ok?)
    assert_has(reads, ["dsm.record.show", { "ref" => "standards/roda-apps.md", "store" => repo }])
    assert_has(body, "<title>Roda apps: conventions · anfs</title>", ">standard<", "stable",
               "How anfs builds its web apps", '<a href="/admin/units/toolkit-api">toolkit-api</a>',
               '<a href="/admin/items/anfs-n5llj">anfs-n5llj</a>',
               '<a href="/admin/items/anfs-v19zc">items/anfs-v19zc-dsm-documents-one-typed-class-' \
               "beside.md</a>",
               '<a href="/admin/docs/README.md">README.md</a>', "hash_branches")
    refute_has(body, "<h1>Roda apps: conventions</h1>") # its # line: the page's heading
  end

  test "an address, /admin/document/<name>, is the document's page at its path; a name it has not, a 404" do
    # thistle (anfs-mdzl4): found by its name as dsm record show finds it, its path in the store's directory
    fixtures[["dsm.record.show", { "ref" => "roda-apps", "store" => repo }]] = fixture("show-roda-apps.json")
    fixtures[["dsm.store.show", { "store" => repo }]] =
      fixture("store-show.json").merge("source" => { "id" => repo, "path" => "/home/me/spaces/anfs-dev/docs" })
    get "/admin/document/roda-apps"

    assert_equal(302, last_response.status)
    assert_equal("/admin/docs/standards/roda-apps.md", last_response.headers["Location"])
    get "/admin/document/nosuch"

    assert_equal(404, last_response.status)
  end

  test "refuses a path that leaves the source, and says what dsm said for one it does not know" do
    get "/admin/docs/../dsm.yml"
    assert_equal(404, last_response.status)

    get "/admin/docs/notes/nope.md"
    assert_has(body, "dsm did not answer", "no fixture for dsm.record.show", "notes/nope.md")
  end
end

# the Documents pages: a request that names a store (?repo=) is nothing to them (anfs-r569a): no
# link names one
class DsmDocsProjectTest < DsmDocsBase
  test "names no store in the list's tabs, rows, filter form and Clear" do
    get "/admin/docs", repo: repo, kind: "standard"

    assert_has(body, %(href="/admin/docs" aria-current="page"), %(href="/admin/docs/decisions"),
               %(data-href="/admin/docs/standards/roda-apps.md"), %(<a href="/admin/docs" class="self-center text-sm"))
    refute_has(body, "repo=", 'name="repo"')
  end

  test "names none in the decisions' rows and a document's relations and breadcrumb" do
    get "/admin/docs/decisions", repo: repo
    assert_has(body, %(data-href="/admin/units/catalog#d1" data-kind="decision"))

    get "/admin/docs/standards/roda-apps.md", repo: repo
    assert_has(body, %(<a href="/admin/units/toolkit-api">toolkit-api</a>),
               %(<a href="/admin/items/anfs-n5llj">anfs-n5llj</a>), %(<a href="/admin/docs" class=))
    refute_has(body, "repo=")
  end
end

# An organisation whose root space keeps no docs store, its one store in a space below it
# (/anfs/docs, the store in anfs/technical: the person, 2026-12-30): the root's pages read that store
class DsmDocsStoreBelowTest < DsmDocsBase
  def setup
    super
    fixtures["dsm.store.list"] = fixture("store-list.json").map do |row|
      row.merge("space" => "anfs-dev/technical", "spaces" => { "anfs-dev/technical" => {} })
    end
    orgs = [{ "organization" => "anfs-dev", "origin" => nil, "resolve" => "auto", "priority" => 1,
              "layer" => "machine", "ui" => true, "sources" => [] }]
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
  end

  test "reads the one store of the spaces below the organisation's root" do
    get "/anfs-dev/docs"

    assert_predicate(last_response, :ok?)
    refute_has(body, "No docs store")
    assert_has(body, %(data-href="/anfs-dev/docs/standards/roda-apps.md"))
  end

  test "finds the place from dsm store list's spaces: no dsm store show of a space (anfs-q78qb)" do
    get "/anfs-dev/docs"

    assert_predicate(last_response, :ok?)
    assert_empty(reads.select { |method, params| method == "dsm.store.show" && params.key?("space") })
  end
end
