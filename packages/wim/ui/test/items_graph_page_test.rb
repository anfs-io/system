# frozen_string_literal: true

# The item graph and the store's statistics, the plain pages (elk, anfs-m8uj0, Q1-Q3, Q8, Q15, Q17;
# dill's phase 1): /items/graph on wim graph show --all --json, /items/stats on wim stats show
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
      "wsm.repo.list" => fixture("wsm-repo-list.json"),
      "wsm.space.list" => [],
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
  test "lists every open item by layer, the recommended one first with wim's reason, in the rail" do
    get "/anfs-dev/items/graph"

    assert_predicate(last_response, :ok?)
    assert_includes(reads, ["wim.graph.show", { "all" => true, "store" => repo }])
    next_item = body[%r{<div class="items-graph-next.*?</div>}m]
    assert_has(next_item, 'data-recommended="acme-a5a5"', "Next: ", "/anfs-dev/items/acme-a5a5",
               "ready, nothing open in its way")
    assert_has(body, 'data-layer="0"', "Layer 0: can start (3)", 'data-layer="1"', "Layer 1 (3)",
               "3 ready next", 'title="acme-a2a2, acme-a6a6, acme-a7a7"', "6 open items")
    refute_has(body, "outside the unit", "flowchart")
    assert_has(body, 'href="/anfs-dev/items/graph"', 'href="/anfs-dev/items/stats"')
  end

  test "a unit's: its open items and what they wait on, the others outside it" do
    get "/anfs-dev/items/graph", unit: "gamma"

    assert_includes(reads, ["wim.graph.show", { "all" => true, "unit_id" => "gamma", "store" => repo }])
    assert_has(body, "Graph of gamma", "outside the unit", "Nothing in scope can start now.")
    get "/anfs-dev/items/graph", unit: "../x"
    assert_includes(reads, ["wim.graph.show", { "all" => true, "store" => repo }])
  end

  test "says when wim could not read it, and that Admin's is no store's" do
    fixtures[["wim.graph.show", { "all" => true, "store" => repo }]] = { "exit" => 2, "error" => "boom" }
    get "/anfs-dev/items/graph"
    assert_has(body, "wim could not read the graph")
    get "/admin/items/graph"
    assert_predicate(last_response, :ok?)
    assert_has(body, "The graph is one store")
    refute(reads.any? { it.first == "wim.graph.show" && it.last["store"] != repo })
  end
end

# /items/stats
class WimStatsPageTest < WimPagesBase
  test "shows the figures now, each a link to the list where a filter says it, the weeks, the times" do
    get "/anfs-dev/items/stats"

    assert_predicate(last_response, :ok?)
    assert_includes(reads, ["wim.stats.show", { "store" => repo }])
    now = body[%r{<section class="items-stats-now.*?</section>}m]
    assert_has(now, 'data-figure="open"', 'href="/anfs-dev/items"', 'href="/anfs-dev/items?state=draft"',
               'href="/anfs-dev/items?needs=person"', 'href="/anfs-dev/items?blocked=yes"')
    assert_has(body, "2026-12-17 to 2026-12-30 (14 days)", 'data-week="2026-W52"', "Lead time (days)",
               "Answer time (hours)", 'title="0 done without a commit"', "unblocks 3, 3 ready next")
    times = body[%r{<section class="items-stats-times.*?</section>}m]
    assert_equal(%w[1 1 1 3 3 1 30 30 1], times.scan(%r{<td class="[^"]*tabular-nums[^"]*">([^<]*)</td>}).flatten)
    assert_has(body, 'href="/anfs-dev/items/stats?since=30d"', 'aria-current="page"')
  end

  test "takes a window from ?since=, and nothing else" do
    get "/anfs-dev/items/stats", since: "90d"
    assert_includes(reads, ["wim.stats.show", { "since" => "90d", "store" => repo }])
    assert_has(body, 'data-since="90d"')
    get "/anfs-dev/items/stats", since: "1; rm"
    assert_equal(["wim.stats.show", { "store" => repo }], reads.select { it.first == "wim.stats.show" }.last)
  end

  test "Admin's is no store's" do
    get "/admin/items/stats"
    assert_predicate(last_response, :ok?)
    assert_has(body, "Statistics are one store")
  end
end
