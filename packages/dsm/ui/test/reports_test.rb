# frozen_string_literal: true

# The Reports pages (beret, 1z8u88k7lm: a report is a document of kind report, the schema
# anfs/report's; its pages dsm's plugin's, at the URLs they had): a space's reports and one report
# whole, read through dsm alone: dsm document list --kind report --front-matter (the list, one call),
# dsm record show (a report's text) and dsm record list --type items --where id=... (its items'
# titles and states), the store the space reads from dsm store list. The fixtures are dsm's --json
# as it writes it, recorded 2027-01-02 from a copy of anfs/technical/docs ($HOME as /home/me; the
# reports as documents, with no other tool declaring them): report-docs.json whole; the two
# record shows' bodies cut to a few lines; report-items.json 34 of the 353 items ekk2k names
# (of its first 30 done, 5 dropped and 5 added, those whose rows name no extension);
# report-store-list.json dsm's store list row with the copy's rules.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

# the Reports pages: what every test below shares
class DsmReportsBase < PluginTest
  REPO = "anfs/technical/docs"
  HOME = "/home/me/.local/share/anfs/organizations/anfs/spaces/technical"
  LIST = ["dsm.document.list", { "kind" => "report", "front_matter" => true, "store" => REPO }].freeze

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def reads = (@reads ||= [])

  def fixtures
    @fixtures ||= {
      ["wsm.space.show", { "space" => "anfs/technical" }] => { "space" => "anfs/technical" },
      ["wsm.space.show", { "space" => "anfs/lone" }] => { "space" => "anfs/lone" },
      "dsm.store.list" => fixture("report-store-list.json"),
      DsmUi::WSM_REPOS => [{ "repository" => REPO, "dir" => "#{HOME}/docs" }],
      DsmUi::WSM_SPACES => [],
      LIST => fixture("report-docs.json"),
      ["dsm.record.show", { "ref" => "anfs-ekk2k", "store" => REPO }] => fixture("report-show-anfs-ekk2k.json"),
      ["dsm.record.show", { "ref" => "anfs-5cij3", "store" => REPO }] => fixture("report-show-anfs-5cij3.json")
    }
  end

  # dsm record list --type items: the items whose id the where's id=V[,V...] names
  def items(params)
    return { "exit" => 1, "error" => "no fixture for dsm.record.list #{params}" } unless params["type"] == "items"

    ids = Array(params["where"]).filter_map { it.delete_prefix("id=").split(",") if it.start_with?("id=") }.flatten
    fixture("report-items.json").select { ids.include?(it["id"]) }
  end

  def body = last_response.body

  # what a page read of dsm's records: no store's or rail count's
  def dsm_reads
    reads.reject { it.first.start_with?("wsm.", "anfs.") || %w[dsm.store.list dsm.count].include?(it.first) }
  end

  def rows = body.scan(/<tr class="reports-row[^"]*" data-id="([^"]+)"/).flatten

  def organizations!(*names)
    orgs = names.map do |name|
      { "organization" => name, "origin" => nil, "resolve" => "auto", "priority" => 1, "layer" => "machine",
        "ui" => true, "sources" => [] }
    end
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
  end

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      next items(params) if method == "dsm.record.list"

      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
    organizations!("anfs")
  end

  # the store's rules DsmUi keeps by repo (its projects' reads) are this store's, format 5: the
  # other tests' stores are format 3's, read without them
  def teardown
    DsmUi.instance_variable_set(:@stores, nil)
    super
  end
end

# the list (/<org>/<space path>/reports)
class DsmReportsListTest < DsmReportsBase
  test "the space's reports, newest first: written, definition, window, done, dropped, added, findings" do
    get "/anfs/technical/reports"

    assert_predicate last_response, :ok?
    assert_equal %w[anfs-ekk2k anfs-86cxh anfs-0zdh2], rows.first(3)
    assert_equal 7, rows.size
    assert_has body, "7 reports", ">Release notes, 2026-12-29<", "anfs/release-notes", "2026-12-23 → 2026-12-29",
               'href="/anfs/technical/reports/anfs-ekk2k"', 'data-peek="anfs-ekk2k"', ">by hand<"
    ekk2k = body[%r{<tr class="reports-row[^"]*" data-id="anfs-ekk2k".*?</tr>}m]
    # 87 done, 89 dropped, 176 added, 37 findings (none blocking)
    assert_has ekk2k, ">2026-12-29<", ">87<", ">89<", ">37<"
    # the peek: a report's page in its frame, ?report= the one it opens
    assert_has body, 'data-peek-param-value="report"', "/anfs/technical/reports/__ID__"
  end

  test "the facets: by definition (none: written by hand), by the month its window ends; a sort" do
    get "/anfs/technical/reports?definition=anfs/release-notes"

    assert_equal %w[anfs-ekk2k anfs-86cxh], rows
    assert_has body, "2 of 7 reports"
    get "/anfs/technical/reports?definition=none"

    assert_equal 5, rows.size
    get "/anfs/technical/reports?window=2026-12"

    assert_equal %w[anfs-ekk2k anfs-86cxh], rows
    get "/anfs/technical/reports?sort=done&dir=desc&definition=anfs/release-notes"

    assert_equal %w[anfs-ekk2k anfs-86cxh], rows
    get "/anfs/technical/reports?sort=generated&dir=asc&definition=anfs/release-notes"

    assert_equal %w[anfs-86cxh anfs-ekk2k], rows
  end

  test "reads the list in one call: dsm document list of kind report, no tool's view" do
    get "/anfs/technical/reports"

    assert_equal [LIST], dsm_reads
  end

  test "a space that reads no store, and Admin: no list, and why" do
    get "/anfs/lone/reports"

    assert_predicate last_response, :ok?
    assert_has body, "No reports here", "anfs/lone reads no document store"
    refute(reads.any? { it.first == "dsm.document.list" })
    get "/admin/reports"

    assert_has body, "Reports are a space&#39;s"
  end

  test "Reports in the rail's Work, at the space's place" do
    get "/anfs/technical/reports"

    assert_has body[%r{<nav[^>]*rail.*?</nav>}m] || body, ">Reports<"
  end
end

# one report (/<org>/<space path>/reports/<id>)
class DsmReportsShowTest < DsmReportsBase
  test "one report: its figures, its charts, its text, its items linked and peeked, its findings" do
    get "/anfs/technical/reports/anfs-ekk2k"

    assert_predicate last_response, :ok?
    assert_has body, ">Release notes, 2026-12-29</h1>", "anfs/release-notes",
               'data-figure="done"', 'data-figure="commits"', 'data-figure="coverage"', ">99%<",
               "2320", "2290 with Dsm-Item:", "87 of 87 claims backed",
               # the charts: its items, its commits, its findings, each with its table
               ">Items<", ">Commits<", ">Findings<", "chart-stack", "Show data",
               # its text, rendered
               "<h2>Done</h2>", "An item&#39;s page and its questions scroll together",
               # its items: done open, each its page and peek, with its title
               'data-list="done"', 'href="/anfs/technical/items/anfs-0326r"', 'data-peek="anfs-0326r"',
               "/anfs/technical/items/__ID__", "each pane should scroll on its own (done)",
               # its findings, an item's its link
               "Findings (37)", "untrailered", "5 commits with no Dsm-Item: trailer"
    assert_has body, "Reports", 'href="/anfs/technical/reports"'
  end

  test "one report reads its row from the list, its text and its items at once: dsm's methods alone" do
    get "/anfs/technical/reports/anfs-ekk2k"

    dsm = dsm_reads
    assert_equal 3, dsm.size, dsm.inspect
    assert_has dsm, LIST, ["dsm.record.show", { "ref" => "anfs-ekk2k", "store" => REPO }]
    item_read = dsm.find { it.first == "dsm.record.list" }.last
    assert_equal ["items", "state", REPO], item_read.values_at("type", "keys", "store")
    assert_operator item_read["where"].first.split(",").size, :>=, 87
    refute(reads.any? { it.first.start_with?("rsm.") || it.last["view"] })
  end

  test "a report written by hand: its text, no figures or charts, every item it names" do
    get "/anfs/technical/reports/anfs-5cij3"

    assert_predicate last_response, :ok?
    assert_has body, ">Summary, 2026-12-15</h1>", "written by hand", "no window"
    refute_has body, 'data-figure="done"', "chart-stack"
  end

  test "the peek's frame asks for the report alone: no layout, no breadcrumb, no peek of its own" do
    header "Turbo-Frame", "peek"
    get "/anfs/technical/reports/anfs-ekk2k"

    assert_predicate last_response, :ok?
    assert body.start_with?('<turbo-frame id="peek">'), body[0, 200]
    assert_has body, ">Release notes, 2026-12-29</h1>", 'href="/anfs/technical/items/anfs-0326r"'
    refute_has body, "<html", 'data-peek="anfs-0326r"', "/anfs/technical/items/__ID__"
  end

  test "no such report: a 404 that says so and links back; a segment that is no id by the store's grammar, none" do
    get "/anfs/technical/reports/anfs-nope1"

    assert_equal 404, last_response.status
    assert_has body, "No report anfs-nope1", 'href="/anfs/technical/reports"'
    refute(reads.any? { it.first == "dsm.record.show" })
    get "/anfs/technical/reports/Not_An_Id"

    assert_equal 404, last_response.status
    refute(reads.any? { it.last["ref"] == "Not_An_Id" })
  end
end
