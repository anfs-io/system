# frozen_string_literal: true

# The derived ready queue in the ui (anfs-rbv2c): wim list's blocked and blocked_by_ids on the List
# (the state's word, a mark, a Blocked filter) and the Board (a Blocked column, Ready only what can
# start, what each waits on); an item's Dependencies (wim graph show <id>: the Mermaid flowchart and
# its layers) and its Blocked by, Blocks, Depth and Unblocks; a unit's. The list is test/fixtures'
# list.json with dsm 0.31's keys merged in (wim list's now); the graphs dsm graph show's real --json
# (graph-anfs-0pj3.json, graph-unit-secrets.json: anfs-dev/docs, 2026-12-19, $HOME as /home/me),
# wim graph show's keys.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "store_engine"

# the Items plugin's ready queue and graph: what every test below shares
class WimGraphBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  # anfs-1whd (ready) waits on anfs-2erw (ready), and was on anfs-6p3i (done); anfs-0a2f (draft) on
  # anfs-1whd
  def derived
    @derived ||= {
      "anfs-1whd" => { "blocked" => true, "blocked_by_ids" => %w[anfs-6p3i anfs-2erw], "depth" => 1,
                       "unblocks_count" => 1 },
      "anfs-0a2f" => { "blocked" => true, "blocked_by_ids" => ["anfs-1whd"], "depth" => 2, "unblocks_count" => 0 },
      "anfs-2erw" => { "blocked" => false, "blocked_by_ids" => [], "depth" => 0, "unblocks_count" => 2 }
    }
  end

  def list
    @list ||= fixture("list.json").map do |item|
      closed = %w[done dropped].include?(item["state"])
      base = { "blocked" => false, "blocked_by_ids" => [], "depth" => closed ? nil : 0,
               "unblocks_count" => closed ? nil : 0 }
      item.merge(base, derived.fetch(item["id"], {}))
    end
  end

  def item
    @item ||=
      fixture("show-anfs-skck.json").merge("id" => "anfs-0pj3", "blocked_by_ids" => ["anfs-dnae"],
                                           "blocks" => %w[anfs-2ee4 anfs-qnx7 anfs-z9ih], "blocked" => true,
                                           "depth" => 1, "unblocks_count" => 4)
  end

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      WimUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      WimUi::WSM_SPACES => [],
      ["wim.item.list", { "store" => repo }] => list,
      ["wim.item.show", { "ref" => "anfs-0pj3", "store" => repo }] => item,
      ["dsm.question.list", { "id" => "anfs-0pj3", "store" => repo }] => [],
      ["wim.graph.show", { "id_arg" => "anfs-0pj3", "store" => repo }] => fixture("graph-anfs-0pj3.json"),
      ["wim.item.show", { "ref" => "anfs-skck", "store" => repo }] => fixture("show-anfs-skck.json"),
      ["wim.graph.show", { "id_arg" => "anfs-skck", "store" => repo }] => [fixture("graph-anfs-0pj3.json").first.merge(
        "id" => "anfs-skck", "root" => true, "unblocks_count" => 0
      )],
      ["wim.item.show",
       { "ref" => "secrets", "store" => repo }] => { "id" => "secrets", "kind" => "unit", "state" => "active",
                                                    "fields" => {}, "body" => "# secrets\n", "documents" => [] },
      ["wim.item.list", { "kind" => "feature", "unit_id" => "secrets", "store" => repo }] => [],
      ["dsm.store.show", { "store" => repo }] => fixture("store-show.json"),
      ["wim.graph.show", { "unit_id" => "secrets", "store" => repo }] => fixture("graph-unit-secrets.json"),
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def row(id) = body[%r{<tr [^>]*data-id="#{id}".*?</tr>}m]

  def columns
    body.scan(%r{<section class="items-column items-column-(\w+) .*?</span>\w+<span class="[^"]*">(\d+)</span>}m).to_h
  end

  def setup
    super
    plugin_app(dir) do |method, params|
      # the models' reads (the list, an item's page) from the same fixtures (StoreEngine)
      engine = StoreEngine.answer(method, params, fixtures, item_type: fixture("item-type.json"))
      next engine unless engine.nil?

      missing = { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      fixtures.fetch(params.empty? ? method : [method, params]) do
        fixtures.fetch([method, params.except("up")], missing)
      end
    end
  end
end

class WimBoardBlockedTest < WimGraphBase
  test "puts a ready item that waits in the board's Blocked column, with what it waits on; Ready can start" do
    get "/admin/items/board"

    assert_equal({ "active" => "1", "ready" => "2", "blocked" => "1", "draft" => "5", "done" => "3" }, columns)
    blocked = body[%r{items-column-blocked.*?</section>}m]
    assert_has(blocked, "anfs-1whd", "Waits on", '<a href="/admin/items/anfs-2erw?back=')
    # which entries are in its way: a filter of blocked_by_ids by their states, the done one not
    refute_has(blocked[%r{items-waits-on.*?</p>}m], "anfs-6p3i")
    refute_has(body[%r{items-column-ready .*?</section>}m], "anfs-1whd")
    assert_has(body[%r{items-column-draft.*?</section>}m], 'class="items-blocked')
    assert_has(body, 'href="/admin/items/board?column=blocked"')
  end

  test "draws a unit's open items and what they wait on, on the unit's page" do
    get "/admin/units/secrets"

    assert_predicate(last_response, :ok?)
    graph = body[%r{<section class="items-section items-graph".*?</section>}m]
    assert_has(graph, "Dependencies of its open items</h2>", "flowchart LR", "Layer 0: can start",
               "/admin/items/anfs-dnae")
  end
end

# the Items plugin's ready queue and graph: the list
class WimGraphListTest < WimGraphBase
  test "says Blocked for a ready item that waits, marks a waiting draft, what is in its way in the tooltip" do
    get "/admin/items"

    assert_has(row("anfs-1whd"), "Blocked", 'title="Waits on anfs-2erw"')
    refute_has(row("anfs-1whd"), "items-blocked")
    assert_has(row("anfs-0a2f"), 'class="items-blocked', ">blocked</span>", "Draft")
    assert_has(row("anfs-2erw"), "Ready")
    refute_has(row("anfs-2erw"), "Waits on")
  end

  test "filters by Blocked: yes or no, for open items" do
    get "/admin/items?blocked=yes"

    assert_equal(%w[anfs-1whd anfs-0a2f].sort,
                 body.scan(/data-keys-row="" data-href="[^"]+" data-id="([^"]+)"/).flatten.sort)
    assert_has(body, 'name="blocked"')
    get "/admin/items?blocked=no&state=ready"
    assert_equal(%w[anfs-skck anfs-ox8c anfs-2erw].sort,
                 body.scan(/data-keys-row="" data-href="[^"]+" data-id="([^"]+)"/).flatten.sort)
  end

  test "groups Blocked after Ready by state" do
    get "/admin/items?group=state"

    assert_equal(%w[active ready blocked draft],
                 body.scan(/<tbody class="[^"]*items-group[^"]*" data-group="([^"]*)"/).flatten)
  end
end

# the Items plugin's ready queue and graph: an item
class WimGraphItemTest < WimGraphBase
  test "draws its dependency graph both ways, as Mermaid and as layers, each item linked" do
    get "/admin/items/anfs-0pj3"

    assert_predicate(last_response, :ok?)
    graph = body[%r{<section class="items-section items-graph".*?</section>}m]
    assert_has(graph, "Dependencies</h2>", "Waits on 1; depth 1; unblocks 4.", 'class="diagram',
               "flowchart LR", "anfs_dnae --&gt; anfs_0pj3", "class anfs_0pj3 root",
               "Layer 0: can start", "Layer 3")
    assert_match(/class [a-z0-9_,]*anfs_0pj3[a-z0-9_,]* blocked/, graph)
    assert_equal(["/admin/items/anfs-dnae", "/admin/items/anfs-0pj3"],
                 graph.scan(%r{<a href="(/admin/items/[^"]+)" class="shrink-0}).flatten.first(2))
    assert_has(graph, "unblocks 5")
  end

  test "says Blocked by, Blocks, Depth and Unblocks among its properties, and no After" do
    get "/admin/items/anfs-0pj3"

    facts = body[%r{<aside class="items-properties.*?</aside>}m]
    assert_has(facts, ">Blocked by</dt>", ">Blocks</dt>", ">Depth</dt>", ">Unblocks</dt>",
               "<dd class=\"m-0 min-w-0\">4</dd>")
    # each a preloaded record: its title and state in the link's tooltip
    assert_match(%r{<a href="/admin/items/anfs-dnae" title="[^"]+ \(ready\)">anfs-dnae</a>}, facts)
    assert_has(facts, 'href="/admin/items/anfs-2ee4"', 'href="/admin/items/anfs-qnx7"', 'href="/admin/items/anfs-z9ih"')
    refute_has(facts, ">After</dt>")
  end

  test "has no Dependencies section when its graph is itself alone, or wim has no graph" do
    get "/admin/items/anfs-skck"
    refute_has(body, "items-graph")

    fixtures.delete(["wim.graph.show", { "id_arg" => "anfs-0pj3", "store" => repo }])
    get "/admin/items/anfs-0pj3"
    assert_predicate(last_response, :ok?)
    refute_has(body, "items-graph")
  end
end
