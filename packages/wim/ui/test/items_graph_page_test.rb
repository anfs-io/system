# frozen_string_literal: true

# The item graph and the store's statistics (elk, anfs-m8uj0, Q1-Q6, Q8, Q15, Q17; dill's phases 1
# and 2a): /items/graph on wim graph show --all --json (the map), /items/stats on wim stats show
# --json. The fixtures are those commands' real --json (wim's stats.bats store, acme: 2026-12-30,
# $HOME as /home/me): graph-all.json, graph-all-unit-gamma.json (--unit gamma: its one item, waiting
# on alpha's acme-a1a1), stats.json (14d), stats-90d.json (--since 90d).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "store_engine"

# the two pages: what every test below shares
class WimPagesBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      WimUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      WimUi::WSM_SPACES => [],
      ["wim.graph.show", { "all" => true, "store" => repo }] => fixture("graph-all.json"),
      ["wim.graph.show", { "all" => true, "unit_id" => "gamma", "store" => repo }] =>
        fixture("graph-all-unit-gamma.json"),
      ["wim.stats.show", { "store" => repo }] => fixture("stats.json"),
      ["wim.stats.show", { "since" => "90d", "store" => repo }] => fixture("stats-90d.json"),
      ["dsm.store.show", { "store" => repo }] => fixture("store-show.json"),
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def reads = (@reads ||= [])

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      engine = StoreEngine.answer(method, params, fixtures, item_type: fixture("item-type.json"))
      next engine unless engine.nil?

      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
    StoreEngine.learn_fixtures!
    orgs = [{ "organization" => "anfs-dev", "origin" => nil, "resolve" => "auto", "priority" => 1,
              "layer" => "machine", "ui" => true, "sources" => [] }]
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
  end

  def body = last_response.body
end

# /items/graph
class WimGraphPageTest < WimPagesBase
  # The map's store: graph-all.json and the gamma item graph-all-unit-gamma.json has (acme-g1g1,
  # waiting on alpha's acme-a1a1); the models' items its rows as wim list gives them (the fields the
  # filters read), so the page's two reads agree
  def fixtures
    @fixtures ||= begin
      rows = fixture("graph-all.json") + fixture("graph-all-unit-gamma.json").select { it["unit_id"] == "gamma" }
      list = rows.map do |row|
        row.slice("id", "title", "state", "unit_id", "priority", "blocked_by_ids")
           .merge("kind" => "task", "needs" => nil, "tags" => [], "name" => nil, "store" => nil,
                  "created_at" => "2026-12-30T09:00:00+08:00", "closed_at" => nil)
      end
      super.merge(["wim.graph.show", { "all" => true, "store" => repo }] => rows,
                  ["wim.item.list", { "store" => repo }] => list)
    end
  end

  test "the open items on the map, the recommended one selected and its bar, beside the list's filters" do
    get "/anfs-dev/items/graph"

    assert_predicate(last_response, :ok?)
    assert_includes(reads, ["wim.graph.show", { "all" => true, "store" => repo }])
    assert_has(body, 'class="graph-map"', 'data-graph-at-value="acme-a5a5"', "Now<span class=\"chip\">1</span>",
               "1 step away<span class=\"chip\">4</span>", 'data-from="acme-a1a1" data-to="acme-g1g1"',
               "Independent<span class=\"chip\">2</span>", 'data-peek="acme-a4a4"',
               "Recommended · ready, nothing open in its way", "Waits on acme-a1a1", "Unblocks 3 · 3 ready next",
               "7 open items", 'id="item-filters"')
    # its tab among the segments; the peek, ready for a link or ?item=
    assert_has(body, 'href="/anfs-dev/items/graph" aria-current="page"', 'href="/anfs-dev/items/stats"',
               'data-peek-href-value="/anfs-dev/items/__ID__"')
    refute_has(body, "Outside the filter", "flowchart")
    # the states' colour roles: a card and the legend by its state, blocked its own (a6a6, a7a7)
    assert_has(body, 'data-id="acme-a6a6" data-status="blocked"', "2 Ready", "2 Blocked", "3 Draft or waiting",
               'class="inline-flex size-4 shrink-0 text-state-blocked"')
  end

  test "a unit's (the Unit filter): its items, and what they wait on pulled in, outside the filter" do
    get "/anfs-dev/items/graph", unit: "gamma"

    assert_equal(1, reads.count { it.first == "wim.graph.show" })
    assert_has(body, "2 open items, 1 outside the filter", "Outside the filter", 'data-graph-at-value="acme-a1a1"',
               'data-id="acme-g1g1"')
    refute_has(body, 'data-id="acme-a6a6"', "Recommended")
  end

  test "?at= selects a card, anything else the recommended one; Ready is the ready items and theirs" do
    get "/anfs-dev/items/graph", at: "acme-a6a6"
    assert_has(body, 'data-graph-at-value="acme-a6a6"', "acme-a6a6 · Item acme-a6a6 ↗")
    get "/anfs-dev/items/graph", at: "../x"
    assert_has(body, 'data-graph-at-value="acme-a5a5"')
    get "/anfs-dev/items/graph", state: "ready"
    assert_has(body, 'href="/anfs-dev/items/graph?state=ready" aria-current="page"', 'data-id="acme-a6a6"')
    refute_has(body, 'data-id="acme-g1g1"', 'data-id="acme-a2a2"')
  end

  test "nothing matches: the empty state and its way out; a failed read; Admin's is no store's" do
    get "/anfs-dev/items/graph", q: "zzz"
    assert_has(body, 'data-slot="empty"', "No open item matches", 'href="/anfs-dev/items/graph"', "Clear the filters")
    fixtures[["wim.graph.show", { "all" => true, "store" => repo }]] = { "exit" => 2, "error" => "boom" }
    get "/anfs-dev/items/graph"
    assert_has(body, "wim could not read the graph", "boom")
    get "/admin/items/graph"
    assert_predicate(last_response, :ok?)
    assert_has(body, "The graph is one store")
    refute(reads.any? { it.first == "wim.graph.show" && it.last["store"] != repo })
  end
end

# /items/stats
class WimStatsPageTest < WimPagesBase
  test "Pulse: the tiles now, each a link to the list filtered; the window's figures, the states' bar, the weeks" do
    get "/anfs-dev/items/stats"

    assert_predicate(last_response, :ok?)
    assert_includes(reads, ["wim.stats.show", { "store" => repo }])
    now = body[%r{<section class="items-stats-now.*?</section>}m]
    assert_has(now, 'data-figure="open"', 'href="/anfs-dev/items"', 'href="/anfs-dev/items?state=ready"',
               'href="/anfs-dev/items?needs=person"', 'href="/anfs-dev/items?blocked=yes"', "1 questions open")
    assert_has(body, "2026-12-17 to 2026-12-30 (14 days)", 'data-view="pulse"', "Throughput and open scope",
               '<svg class="chart-trend"', '<svg class="chart-spark"', "chart-stack", "<td>2026-W52</td>")
    period = body[%r{<section class="items-stats-period.*?</section>}m]
    assert_has(period, 'data-figure="created"', "0.3/wk", "Ready ", "4 · 67%")
    assert_has(body, 'href="/anfs-dev/items/stats?view=bottlenecks"', 'href="/anfs-dev/items/stats?since=30d"',
               'aria-current="page"')
    refute_has(body, "items-stats-times")
  end

  test "Bottlenecks: what unblocks most with its bar, what waits on the person, the histograms, the times" do
    get "/anfs-dev/items/stats", view: "bottlenecks"

    assert_has(body, 'data-view="bottlenecks"', "Unblock the most", "unblocks 3, 3 ready next",
               "Waiting on human input", '<svg class="chart-histogram"', "Lead time (days)", "Answer time (hours)",
               'title="0 done without a commit"', 'href="/anfs-dev/items/waiting"')
    times = body[%r{<section class="items-stats-times.*?</section>}m]
    assert_equal(%w[1 1 1 3 3 1 30 30 1], times.scan(%r{<td class="[^"]*tabular-nums[^"]*">([^<]*)</td>}).flatten)
    assert_has(body, 'href="/anfs-dev/items/stats?since=30d&view=bottlenecks"')
  end

  test "takes a window from ?since=, and nothing else" do
    get "/anfs-dev/items/stats", since: "90d"
    assert_includes(reads, ["wim.stats.show", { "since" => "90d", "store" => repo }])
    assert_has(body, 'data-since="90d"')
    get "/anfs-dev/items/stats", since: "1; rm"
    assert_equal(["wim.stats.show", { "store" => repo }], reads.select { it.first == "wim.stats.show" }.last)
  end

  test "puts the store's now on the organisation's Home as Items: four figures, each the list filtered" do
    get "/anfs-dev"

    items = body[%r{<section aria-label="Items" class="org-figures.*?</section>}m]
    refute_nil(items)
    assert_has(items, 'href="/anfs-dev/items/stats"', 'href="/anfs-dev/items?needs=person"',
               'href="/anfs-dev/items?blocked=yes"', 'href="/anfs-dev/items?state=ready"', "1 questions open",
               "of 6 open")
    assert_equal(%w[1 3 2 1], items.scan(%r{tabular-nums [^"]*">(\d+)</span>}).flatten)
  end

  test "Admin's is no store's" do
    get "/admin/items/stats"
    assert_predicate(last_response, :ok?)
    assert_has(body, "Statistics are one store")
  end
end
