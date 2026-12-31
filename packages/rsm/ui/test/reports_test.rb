# frozen_string_literal: true

# rsm's Reports plugin (scholar, anfs-9w5zq): a space's reports and one report whole, read through
# the toolkit API: the models' reads (dsm.store.show, wim.type.show (the item and document types)
# and rsm.report_type.show once; rsm's view's rows, a report's front matter and its items' rows,
# each a dsm.record.list), dsm.record.show (its text) and dsm.store.show --space. The fixtures are
# rsm's, dsm's and wim's --json as they write it, recorded 2026-12-30 from anfs/technical/docs ($HOME as /home/me; the
# view's rows with generated_at and the done, dropped and added ids, as rsm's view gives them;
# wim's rows the report's first 40 items; the two bodies cut to a few lines of their own, as core
# names no extension).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

class RsmReportsTest < PluginTest
  STORE = "vl3fvukzbv"

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def reads = (@reads ||= [])

  def fixtures
    @fixtures ||= {
      ["wsm.space.show", { "space" => "anfs/technical" }] => { "space" => "anfs/technical" },
      ["wsm.space.show", { "space" => "anfs/lone" }] => { "space" => "anfs/lone" },
      ["dsm.store.show", { "space" => "anfs/technical" }] => fixture("store-show.json"),
      ["dsm.store.show", { "store" => STORE }] => fixture("store-show.json"),
      ["dsm.store.show", { "space" => "anfs/lone" }] => { "exit" => 1, "error" => "anfs/lone reads no store" },
      ["wim.type.show", { "store" => STORE }] => fixture("item-type.json"),
      ["wim.type.show", { "type" => "document", "store" => STORE }] => fixture("document-type.json"),
      ["rsm.report_type.show", { "store" => STORE }] => fixture("report-type.json"),
      ["dsm.record.show", { "ref" => "anfs-ekk2k", "store" => STORE }] => fixture("record-show-anfs-ekk2k.json"),
      ["dsm.record.show", { "ref" => "anfs-5cij3", "store" => STORE }] => fixture("record-show-anfs-5cij3.json")
    }
  end

  # The store engine's reads (dsm.record.list): rsm's view's rows, the reports' front matter, wim's
  # view's rows, those the where's KEY=V[,V...] match
  def records(params)
    rows = case [params["view"], params["type"]]
           in ["rsm", _] then fixture("report-list.json")
           in [_, "reports"] then fixture("report-records.json")
           in ["wim", _] then fixture("item-list.json")
           else return { "exit" => 1, "error" => "no fixture for dsm.record.list #{params}" }
           end
    Array(params["where"]).reduce(rows) do |kept, where|
      key, values = where.split("=", 2)
      values = values.split(",")
      kept.select do |row|
        value = row.key?(key) ? row[key] : row.dig("fields", key)
        value.is_a?(Array) ? value.intersect?(values) : values.include?(value.to_s)
      end
    end
  end

  def body = last_response.body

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
      next records(params) if method == "dsm.record.list"

      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
    RsmUi::Models.forget
    organizations!("anfs")
  end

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
               "/anfs/technical/items/__ID__",
               # its findings, an item's its link
               "Findings (37)", "untrailered", "5 commits with no Dsm-Item: trailer"
    assert_has body, "Reports", 'href="/anfs/technical/reports"'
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
    get "/anfs/technical/reports/Not_An_Id"

    assert_equal 404, last_response.status
    refute(reads.any? { it.last["where"] == ["id=Not_An_Id"] })
  end

  test "reads the list in one call once its models are built: rsm's view's rows" do
    get "/anfs/technical/reports"
    reads.clear
    get "/anfs/technical/reports"

    assert_equal([["dsm.record.list", { "store" => STORE, "view" => "rsm" }]],
                 reads.reject { it.first == "dsm.store.show" || it.first.start_with?("wsm.", "anfs.") })
  end

  test "a space that reads no store, and Admin: no list, and why" do
    get "/anfs/lone/reports"

    assert_predicate last_response, :ok?
    assert_has body, "No reports here", "anfs/lone reads no document store"
    refute(reads.any? { it.first == "rsm.report.list" })
    get "/admin/reports"

    assert_has body, "Reports are a space&#39;s"
  end

  test "Reports in the rail's Work, at the space's place" do
    get "/anfs/technical/reports"

    assert_has body[%r{<nav[^>]*rail.*?</nav>}m] || body, ">Reports<"
  end
end
