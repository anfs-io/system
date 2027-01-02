# frozen_string_literal: true

# wim's Items plugin against the ui (core/containers/ui's plugin_helper): its reads answered from
# wim's, dsm's and wsm's real --json output (test/fixtures, recorded 2026-12-16 from anfs-dev/docs
# by dsm, before wim had the items: the same keys; $HOME as /home/me), keyed by method and
# params; its writes a job's typed call (an Anfs::Request). Run: core/containers/ui/bin/plugin-test
# <this ui/>
require "plugin_helper"
require_relative "counts_support"
require_relative "store_engine"

# the Items plugin: what every test below shares
class WimItemsBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def messages = (@messages ||= [])

  def reads = (@reads ||= [])

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      WimUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      WimUi::WSM_SPACES => [],
      ["wim.item.list", { "store" => repo }] => fixture("list.json"),
      ["wim.item.show", { "ref" => "anfs-skck", "store" => repo }] => fixture("show-anfs-skck.json"),
      # written for anfs-krnm (anfs's docs keep no catalog yet), in wim list --kind feature's and dsm store show's keys
      ["wim.item.list", { "kind" => "feature", "unit_id" => "crm", "store" => repo }] => fixture("features-crm.json"),
      ["wim.item.list", { "kind" => "feature", "unit_id" => "toolkit-api", "store" => repo }] => [],
      ["dsm.store.show", { "store" => repo }] => fixture("store-show.json"),
      ["wim.item.show", { "ref" => "crm", "store" => repo }] => { "id" => "crm", "kind" => "unit", "state" => "active",
                                                                 "fields" => { "objective" => "Contacts and deals" },
                                                                 "body" => "# crm\n\nThe CRM.\n", "documents" => [] },
      ["wim.item.show", { "ref" => "toolkit-api", "store" => repo }] => fixture("show-unit-toolkit-api.json"),
      counts_key(repo) => [counts_for(repo, list: fixture("list.json"))],
      version_key(repo) => version_for(repo),
      ["agm.message.list", { "to" => "person" }] => messages
    }
  end

  def body = last_response.body

  # The store's item type (wim type show --json)
  def item_type = fixture("item-type.json")

  # The organisations the ui has (anfs-r569a: a store's records are at its space's page in one)
  def organizations!(*names)
    orgs = names.map do |name|
      { "organization" => name, "origin" => nil, "resolve" => "auto", "priority" => 1, "layer" => "machine",
        "ui" => true, "sources" => [] }
    end
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
  end

  def ids = body.scan(/data-keys-row="" data-href="[^"]+" data-id="([^"]+)"/).flatten

  def groups = body.scan(/<tbody class="[^"]*items-group[^"]*" data-group="([^"]*)"/).flatten

  def columns
    body.scan(%r{<section class="items-column items-column-(\w+) .*?</span>\w+<span class="[^"]*">(\d+)</span>}m).to_h
  end

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      # the models' reads (the list, an item's page) from the same fixtures (StoreEngine)
      engine = StoreEngine.answer(method, params, fixtures, item_type:)
      next engine unless engine.nil?

      # a list read up the tree (--up) is the store's own list where a test gives no other
      missing = { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      fixtures.fetch(params.empty? ? method : [method, params]) do
        fixtures.fetch([method, params.except("up")], missing)
      end
    end
    WimUi::Lists.forget
    StoreEngine.learn_fixtures!
  end
end

# turnip (anfs-s8q3a): the states, the closed ones and the priorities are the store's item type's,
# never the ui's
class WimWorkflowTest < WimItemsBase
  # a store's own workflow: shipped its done, done an open state, priorities 1 to 3
  def item_type
    type = fixture("item-type.json")
    schema = type["schema"]
    type.merge("states" => [{ "name" => "draft", "category" => "open" }, { "name" => "ready", "category" => "open" },
                            { "name" => "shipped", "category" => "done" }, { "name" => "done", "category" => "open" }],
               "schema" => schema.merge("properties" => schema["properties"].merge(
                 "priority" => { "type" => "integer", "minimum" => 1, "maximum" => 3 }
               )))
  end

  def setup
    super
    WimUi::Workflow.forget
  end

  def teardown
    WimUi::Workflow.forget
    StoreEngine.learn_fixtures!
    super
  end

  test "offers the store's states and priorities, and hides only what its type calls closed" do
    get "/admin/items"

    assert_equal(%w[draft ready shipped done], WimUi::Workflow.states)
    assert_has(body, 'name="state" value="shipped" disabled', 'name="priority" value="1" disabled',
               'name="priority" value="3" disabled')
    # the menus' writes (the sidebar's filters offer what the rows have)
    refute_has(body, 'name="state" value="dropped" disabled', 'name="priority" value="0" disabled',
               'name="priority" value="4" disabled')
    # done is open in this store: its items are listed
    assert_includes(ids, "anfs-6p3i")
  end

  test "writes only a state or a priority of the store's" do
    write "/admin/items/anfs-skck", { repo:, state: "dropped" }
    write "/admin/items/anfs-skck", { repo:, priority: "0" }
    assert_empty(plugin_jobs.started)
    write "/admin/items/anfs-skck", { repo:, state: "shipped" }
    write "/admin/items/anfs-skck", { repo:, priority: "3" }
    assert_equal([["state=shipped"], ["priority=3"]], plugin_jobs.started.map { it[:request].params["assignment"] })
  end
end

class WimItemsTest < WimItemsBase
  test "puts Items in the rail's Work after Spaces, its pages as its tree (core/ui 0.33)" do
    get "/admin/items/board"

    rail = body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_equal([["/admin", "Admin"], ["/admin/spaces", "Spaces"], ["/admin/items", "Items"]],
                 rail.scan(/<a href="([^"]+)" class="rail-link"[^>]* title="([^"]+)"/).first(3))
    assert_has(rail, 'href="/admin/items/waiting"')
    assert_match(%r{<a href="/admin/items/board" class="rail-link" aria-current="page" data-depth="1">}, rail)
  end

  test "shows the board: active (derived, read only), ready, draft, done; on a phone one column at a time" do
    get "/admin/items/board"

    assert_equal({ "active" => "1", "ready" => "3", "draft" => "5", "done" => "3" }, columns)
    assert_has(body[%r{items-column-active.*?</section>}m], "read only", "anfs-skck")
    assert_has(body, '<nav aria-label="Columns"', 'href="/admin/items/board?column=draft"')
    assert_match(/items-column-draft [^"]*max-sm:hidden/, body)
    refute_match(/items-column-ready [^"]*max-sm:hidden/, body)
    get "/admin/items/board?column=draft"
    assert_match(/items-column-ready [^"]*max-sm:hidden/, body)
  end

  test "draws Backlog.md's card (the title in two lines, a foot); each column's count a chip (elk Q14)" do
    get "/admin/items/board"

    card = body[%r{<article class="items-card.*?</article>}m]
    assert_has(card, "items-card-title line-clamp-2", "card-foot")
    assert_match(%r{<span class="count-chip">3</span>}, body[%r{items-column-ready.*?</h2>}m])
    assert_has(body, 'href="/admin/items/board?lanes=unit"', 'aria-pressed="false"', "Lanes by unit")
  end

  test "puts the board in a lane per unit as a view (?lanes=unit), the switch pressed" do
    get "/admin/items/board?lanes=unit"

    assert_has(body, 'aria-pressed="true"', 'href="/admin/items/board"', '<details class="items-lane')
    lanes = body.scan(%r{<details class="items-lane[^>]*><summary[^>]*>([^<]*)<span class="count-chip">(\d+)</span>}m)
    refute_empty(lanes)
    assert_equal(12, lanes.sum { it[1].to_i })
  end

  test "counts each card's open questions as ?n" do
    board = Views::Items::Board.new(result: Anfs::Result.new(rows: [], error: nil, exit_code: 0),
                                    filters: WimUi::Filters.parse("", []), questions: { "anfs-skck" => 2 })
    assert_equal({ "anfs-skck" => 2 }, board.instance_variable_get(:@questions))
  end
end

class WimOpenQuestionsTest < UiTest
  Plugin = Struct.new(:answer, :asked) do
    def read(method, **params)
      self.asked = [method, params]
      answer
    end
  end

  test "tallies a store's open questions by item, none when it cannot be read" do
    rows = [{ "record_id" => "anfs-a" }, { "record_id" => "anfs-b" }, { "record_id" => "anfs-a" }]
    plugin = Plugin.new(Anfs::Result.new(rows:, error: nil, exit_code: 0))
    assert_equal({ "anfs-a" => 2, "anfs-b" => 1 }, WimUi::Questions.open_counts(plugin, "repo1"))
    assert_equal(["dsm.question.list", { store: "repo1", state: "open" }], plugin.asked)
    failed = Plugin.new(Anfs::Result.new(rows: nil, error: "no", exit_code: 1))
    assert_empty(WimUi::Questions.open_counts(failed, "repo1"))
  end
end

# the Items plugin: an item's name (anfs-w6ker) beside its id, and found by the search (anfs-kgn7e)
class WimItemsAliasTest < WimItemsBase
  def cell(id) = body[%r{data-id="#{id}".*?</td>}m]

  test "shows each item's name just after its id; a closed item with none shows nothing" do
    get "/admin/items?state=ready,done"

    assert_has(cell("anfs-1whd"), ">anfs-1whd</span>", "items-alias", ">walrus</span>")
    assert_has(cell("anfs-6p3i"), ">anfs-6p3i</span>")
    refute_has(cell("anfs-6p3i"), "items-alias")
  end

  test "searches the name too, whole or in part, with the id's and title's words; the box says so" do
    get "/admin/items?q=Walrus"
    assert_equal(["anfs-1whd"], ids)

    get "/admin/items?q=walr%20vxm"
    assert_equal(["anfs-1whd"], ids)
    assert_has(body, 'placeholder="Search id, name or title…"', 'aria-label="Search the id, name or title"')
  end

  test "shows the name beside the id on the board's cards and on what waits on you" do
    get "/admin/items/board"
    assert_match(%r{>anfs-skck</span><span class="items-alias[^"]*">lantern</span>}, body)

    get "/admin/items/waiting"
    assert_match(%r{>anfs-dj40</span><span class="items-alias[^"]*">otter</span>}, body)
  end
end

# the Items plugin: the list
class WimItemsListTest < WimItemsBase
  test "is a table, one row per item, not grouped: the most urgent first, then the latest changed; done left out" do
    get "/admin/items"

    assert_predicate(last_response, :ok?)
    assert_empty(groups)
    assert_equal(%w[anfs-skck anfs-2erw], ids.first(2)) # P0, then the latest changed
    rest = ids.drop(2).map { |id| fixture("list.json").find { it["id"] == id } }
    updated = rest.map { [it["closed"], it["created"]].compact.max }
    assert_equal(updated.sort.reverse, updated)
    refute_has(ids, "anfs-6p3i", "anfs-08jy", "anfs-08pp")
    assert_has(body, 'data-href="/admin/items/anfs-skck"',
               'data-branch="anfs-skck-a-linear-style-ui-over-dsm-items-for"',
               "All done and dropped (3) ›", "9 of 12 items")
    # on the models (Admin's: every store's): the store's items and their units, once the store's
    # models are built (its show and its item type)
    units = fixture("list.json").map { it["unit_id"] }.uniq
    assert_has(reads, ["dsm.record.list", { "store" => "tkj76y3abc", "view" => "wim" }],
               ["dsm.record.list", { "store" => "tkj76y3abc", "view" => "wim.units",
                                     "where" => ["id=#{units.join(",")}"] }])
  end

  test "gives the title the free width, the other columns their content's (anfs-9oniv)" do
    get "/admin/items"

    table = body[/<table [^>]*class="[^"]*items-table[^>]*>/]
    assert_match(/class="[^"]*\blist-fit table-auto\b/, table) # the kit's main column: Title, the second
    assert_includes(table, 'data-main="2"')
    refute_includes(table, "table-fixed")
    heads = body[%r{<thead.*?</thead>}m]
    refute_match(/\bw-(\d+|px)\b/, heads) # no column of a set width
    # a column hides by the list's own width (the kit's box a container), not the viewport's
    assert_match(/<div class="items-list @container /, body)
    assert_match(/<th [^>]*class="[^"]*\bsm:@max-5xl:hidden"[^>]*data-sort-key="kind"/, heads)
    assert_match(/<th [^>]*class="[^"]*\bsm:@max-3xl:hidden"[^>]*data-sort-key="unit"/, heads)
    refute_match(/\bmax-(lg|md):hidden\b/, body[%r{<table .*?</table>}m])
  end

  test "hides kind first as the list narrows, then the age, the unit, and who it waits on last (dimple Q1)" do
    get "/admin/items"

    heads = body[%r{<thead.*?</thead>}m]
    hides = %w[id title state kind priority unit waiting updated].to_h do |key|
      th = heads[/<th [^>]*data-sort-key="#{key}"[^>]*>/] or flunk("no #{key} header")
      [key, th[/\bsm:@max-(\w+):hidden\b/, 1]]
    end
    # the container sizes from the widest: a column hides below its size, so the widest goes first
    order = %w[7xl 6xl 5xl 4xl 3xl 2xl xl lg md sm xs]
    assert_equal(%w[kind updated unit waiting], hides.compact.sort_by { order.index(it[1]) }.map(&:first))
    assert_equal({ "id" => nil, "title" => nil, "state" => nil, "priority" => nil },
                 hides.slice("id", "title", "state", "priority"))
    # each cell hides with its header
    row = body[%r{<tr [^>]*class="items-row.*?</tr>}m]
    %w[kind updated unit waiting].each { assert_includes(row, "sm:@max-#{hides[it]}:hidden") }
  end

  test "shows the done and dropped when a state filter asks for them" do
    get "/admin/items?state=done"

    assert_equal(%w[anfs-6p3i anfs-08jy anfs-08pp].sort, ids.sort)
  end

  test "groups when asked, ?group=state: Active, Ready, Draft, each sorted, kept in the bar's form" do
    get "/admin/items?group=state"

    assert_equal(%w[active ready draft], groups)
    assert_has(body[%r{data-group="active".*?</tbody>}m], 'data-id="anfs-skck"')
    assert_has(body, '<input type="hidden" name="group" value="state">',
               '<th colspan="8" scope="rowgroup"')
  end

  test "groups by unit with ?group=unit, the units by name" do
    get "/admin/items", group: "unit"

    assert_equal(groups.sort, groups)
    assert_has(groups, "toolkit-api", "dsm", "remote-agents")
  end

  test "offers Group as a choice in the sidebar: none (the default, current), state, unit; area when an item has one" do
    get "/admin/items?unit=dsm"

    bar = body[%r{<h3 [^>]*>Group</h3>.*?</div></div>}m]
    assert_equal(%w[none state unit], bar.scan(/aria-label="Group: (\w+)"/).flatten)
    assert_match(%r{<a href="/admin/items\?unit=dsm" [^>]*aria-current="true" aria-label="Group: none"}, bar)
    assert_has(bar, 'href="/admin/items?unit=dsm&group=state"')
    refute_has(body, 'name="group"')
  end

  test "marks what waits on you (the ask its tooltip), P0 and P1, the state as an icon, and the age" do
    get "/admin/items"

    assert_match(/<span class="needs-you [^"]*" title="review this design before T005/, body)
    assert_has(body, 'title="Priority 0">P0</span>', '<span class="sr-only">active</span>')
    age = /(today|\d+ (days?|weeks|months))/
    assert_match(/<td class="[^"]* age [^"]*"><time datetime="[\dT:+-]+" title="Updated [\dT:+-]+">#{age}</, body)
  end

  test "offers the keys: S, P, ⌘K, ⌘., ⌘⇧., in a bar shown with a selection, and the menus that write" do
    get "/admin/items"

    %w[s p mod+k mod+. mod+shift+.].each { assert_has(body, %(data-key="#{it}")) }
    assert_match(/class="items-toolbar [^"]*hidden[^"]*" data-items--items-target="bar"/, body)
    assert_has(body, 'id="items-state-form" method="patch" action="/admin/items" data-items--items-target="form"',
               'data-write="/admin/items/anfs-skck"', '<meta name="csrf-token" content="',
               'name="state" value="dropped" disabled', 'name="priority" value="0" disabled')
  end

  test "offers no writes to a viewer who may not act (another machine), and says it only reads" do
    ui.opts[:local_only] = false
    get "/admin/items", {}, { "REMOTE_ADDR" => "192.168.1.20" }

    assert_has(body, "Read-only here", 'data-key="mod+."')
    refute_has(body, 'data-key="s"', "items-state-form", "items-palette")
  end
end

# the Items plugin: a page at a time (anfs-i1rk)
class WimItemsPagingTest < WimItemsBase
  test "pages the sorted list, and when grouped in its grouped order, the groups within the page" do
    get "/admin/items?per=3"
    first = ids
    assert_equal(3, first.size)
    assert_empty(groups)
    assert_has(body, "1–3 of 9 items", "Page 1 of 3")
    assert_match(%r{href="/admin/items\?page=2&per=3" [^>]*rel="next"[^>]*data-turbo-frame="items-page"}, body)
    refute_has(body, "All done and dropped") # after the last page

    get "/admin/items?group=state&per=3&page=2"
    assert_equal(3, ids.size)
    assert_equal(%w[ready draft], groups)
    assert_has(body, "4–6 of 9 items", '<span class="font-normal text-muted-foreground tabular-nums">5</span>',
               "continued")

    get "/admin/items?per=3&page=3"
    assert_equal(3, ids.size)
    assert_has(body, "All done and dropped (3) ›")
  end

  test "keeps the filters in the page links, and per in the filter bar's form and links; a filter starts at page 1" do
    get "/admin/items?state=draft&per=2&page=2"

    assert_has(body, "3–4 of 5 items", '<input type="hidden" name="per" value="2">')
    assert_match(%r{href="/admin/items\?state=draft&page=3&per=2" [^>]*rel="next"}, body)
    assert_match(%r{<a href="/admin/items\?per=2" [^>]*class="items-clear}, body) # Clear: no page
  end

  test "says a page past the last is not there, and links the last" do
    get "/admin/items?per=4&page=7"

    assert_predicate(last_response, :ok?)
    assert_empty(ids)
    assert_has(body, "There is no page 7", 'href="/admin/items?page=3&per=4"')
  end

  test "shows the whole list on one page by default (50), with no pages" do
    get "/admin/items"

    assert_equal(9, ids.size)
    refute_has(body, 'role="navigation"')
  end
end

# the Items plugin: sorting by a column's header, on the server (anfs-6vcb)
class WimItemsSortTest < WimItemsBase
  def items = (@items ||= WimUi::Item.many(fixture("list.json")).reject { WimUi::Workflow.closed?(it.state) })

  # The values a column sorts by, in the order the page shows its rows
  def values(key)
    column = WimUi::SORT_COLUMNS.find { it.key == key }
    ids.map { |id| column.value.call(items.find { it.id == id }) }
  end

  def in_order?(key, dir)
    column = WimUi::SORT_COLUMNS.find { it.key == key }
    present = values(key).reject { Anfs::Sort.blank?(it) }
    keys = present.map { Anfs::Sort.key(it, column.type || Anfs::Sort.detect(present)) }
    blanks_last = values(key).drop(present.size).all? { Anfs::Sort.blank?(it) }
    blanks_last && keys.each_cons(2).all? { |a, b| dir == "asc" ? (a <=> b) <= 0 : (a <=> b) >= 0 }
  end

  test "sorts the whole list by each column, either way, blanks last" do
    WimUi::SORT_COLUMNS.map(&:key).product(%w[asc desc]).each do |key, dir|
      get "/admin/items?sort=#{key}&dir=#{dir}"

      assert_equal(9, ids.size, "#{key} #{dir}")
      assert in_order?(key, dir), "#{key} #{dir}: #{values(key).inspect}"
      assert_has(body, %(aria-sort="#{dir == "asc" ? "ascending" : "descending"}" data-sort-key="#{key}"))
      assert_equal(1, body.scan("aria-sort=").size)
    end
  end

  test "orders state as the board does, priority as a number, who it waits on you first, updated by date" do
    get "/admin/items?sort=state"
    assert_equal("anfs-skck", ids.first) # active
    assert(ids.last(5).all? { |id| items.find { it.id == id }.state == "draft" })

    get "/admin/items?sort=waiting"
    assert_equal(%w[anfs-skck anfs-dj40 anfs-j0ud].sort, ids.first(3).sort)

    get "/admin/items?sort=updated&dir=asc"
    assert_equal("anfs-0a2f", ids.first) # 2026-10-14
    get "/admin/items?sort=updated"
    assert_equal(%w[anfs-skck anfs-2erw].sort, ids.first(2).sort) # a time's first click: the newest
    assert_has(body, 'aria-sort="descending" data-sort-key="updated"')

    get "/admin/items?sort=title"
    assert_equal(values("title").sort_by(&:downcase), values("title"))
  end

  test "marks the default (priority, the most urgent first), and links each header to its next direction from page 1" do
    get "/admin/items?unit=remote-agents&per=2&page=2"

    assert_has(body, 'aria-sort="ascending" data-sort-key="priority"')
    head = ->(key) { body[/data-sort-key="#{key}"><a href="([^"]+)"/, 1] }
    assert_equal("/admin/items?unit=remote-agents&sort=priority&dir=desc&per=2", head.call("priority"))
    assert_equal("/admin/items?unit=remote-agents&sort=title&dir=asc&per=2", head.call("title"))
    assert_equal("/admin/items?unit=remote-agents&sort=updated&dir=desc&per=2", head.call("updated"))
    assert_has(body, 'data-turbo-frame="items-page" data-turbo-action="advance" title="Sort by Title"')
  end

  test "sorts the filtered list before paging it, and keeps the order in the pages', filters' and bar's links" do
    get "/admin/items?unit=remote-agents&sort=updated&dir=asc&per=2"
    first = ids
    get "/admin/items?unit=remote-agents&sort=updated&dir=asc&per=2&page=2"
    assert_equal(%w[anfs-dj40 anfs-ox8c anfs-2erw], first + ids) # 12-15, 12-15 (by id, 12-16)

    assert_has(body, "3–3 of 3 items", '<input type="hidden" name="sort" value="updated">',
               '<input type="hidden" name="dir" value="asc">')
    assert_match(%r{href="/admin/items\?unit=remote-agents&sort=updated&dir=asc&per=2" [^>]*rel="prev"}, body)
    assert_match(%r{<a href="/admin/items\?sort=updated&dir=asc&per=2" [^>]*class="items-clear}, body)
    assert_match(%r{<a href="/admin/items/board\?unit=remote-agents&sort=updated&dir=asc&per=2" }, body)
  end

  test "sorts within the groups when grouped" do
    get "/admin/items?group=state&sort=updated&dir=asc"

    assert_equal(%w[active ready draft], groups)
    draft = body[%r{data-group="draft".*?</tbody>}m].scan(/data-id="([^"]+)"/).flatten
    assert_equal("anfs-0a2f", draft.first)
  end

  test "reads only a declared column and direction" do
    get "/admin/items?sort=%3Cscript%3E&dir=up"

    assert_has(body, 'aria-sort="ascending" data-sort-key="priority"')
    refute_has(body, "<script>")
  end

  test "offers a Sort select on a phone: the column and the order, the view's other params kept" do
    get "/admin/items?unit=dsm&group=unit&sort=title&dir=desc&page=1"

    form = body[%r{<div class="sort-select items-sort.*?</form>}m]
    assert_has(form, 'action="/admin/items"', 'data-turbo-frame="items-page"', 'data-controller="sort-form"',
               '<input type="hidden" name="unit" value="dsm">',
               '<input type="hidden" name="group" value="unit">',
               '<option value="title" selected>Title</option>', '<option value="desc" selected>')
    refute_has(form, "Default order", 'name="page"')
    assert_has(body, "sm:hidden") # the phone's; the headers are hidden there (max-sm:hidden)
  end
end

# the Items plugin: breadcrumbs and the way back (anfs-6vcb)
class WimItemsCrumbsTest < WimItemsBase
  def crumbs = body[%r{<nav aria-label="breadcrumb".*?</nav>}m]

  def crumb_links = crumbs.scan(%r{<a href="([^"]*)"[^>]*>([^<]+)</a>})

  test "carries the list as it is (filters, sort, group, page) in every item link" do
    get "/admin/items?state=ready&sort=title&group=state&per=2&page=2"

    back = "%2Fadmin%2Fitems%3Fstate%3Dready%26group%3Dstate%26sort%3Dtitle%26dir%3Dasc%26per%3D2%26page%3D2"
    hrefs = body.scan(/data-href="([^"]+)"/).flatten
    assert_equal(2, hrefs.size)
    hrefs.each { assert_match(%r{\A/admin/items/anfs-\w{4}\?back=#{back}\z}, it) }
  end

  test "shows an item's name beside its id, and no other names (anfs-w6ker; FORMAT 3: one name)" do
    get "/admin/items/anfs-skck"

    assert_has(body[%r{<header class="items-item-head">.*?</h1>}m], ">anfs-skck</code>", ">falcon</span>")
    refute_has(body[%r{<dl class="items-facts.*?</dl>}m], "Also found by")
  end

  test "takes a name in place of the id: /items/falcon is the item's page (anfs-w6ker)" do
    organizations!("anfs-dev")
    fixtures[["wim.item.show", { "ref" => "falcon", "store" => repo }]] = fixture("show-anfs-skck.json")
    get "/anfs-dev/items/falcon"

    assert_equal(302, last_response.status)
    assert_equal("/anfs-dev/items/anfs-skck", last_response.headers["Location"])
    # walnut's two or three words (anfs-wzp7s; plover, anfs-4wuv7), the shape of an id: no item of
    # that id, so the name
    fixtures[["wim.item.show", { "ref" => "quiet-otter", "store" => repo }]] = fixture("show-anfs-skck.json")
    get "/anfs-dev/items/quiet-otter"

    assert_equal(302, last_response.status)
    assert_equal("/anfs-dev/items/anfs-skck", last_response.headers["Location"])
    get "/anfs-dev/items/nosuch"

    assert_equal(404, last_response.status)
  end

  test "an address, /<org>/item/<name>, is the item's page; an id of the engine's, 10 of 0-9a-z, its own page" do
    organizations!("anfs-dev")
    get "/anfs-dev/item/falcon"

    assert_equal(302, last_response.status)
    assert_equal("/anfs-dev/items/falcon", last_response.headers["Location"])
    # thistle (anfs-mdzl4): an id with no prefix is read as an id first, not sent on as a name
    fixtures[["wim.item.list", { "store" => repo }]] << fixture("list.json")[0].merge("id" => "k3j5x9q2ab")
    fixtures[["wim.item.show", { "ref" => "k3j5x9q2ab", "store" => repo }]] =
      fixture("show-anfs-skck.json").merge("id" => "k3j5x9q2ab")
    get "/anfs-dev/items/k3j5x9q2ab"

    assert_predicate(last_response, :ok?)
    assert_has(body, ">k3j5x9q2ab</code>")
  end

  test "puts Work › Items › the id on an item, Items going back to the list as it was" do
    get "/admin/items/anfs-skck", back: "/admin/items?state=ready&sort=title&page=2"

    assert_has(crumbs, ">Work</span>", 'aria-current="page"', ">anfs-skck</span>")
    assert_equal([["/admin/items?state=ready&sort=title&page=2", "Items"]], crumb_links)
    assert_has(body, 'data-keys-back="/admin/items?state=ready&sort=title&page=2"')
  end

  test "goes back to the plain list for a back that is not an Items page of this site" do
    ["https://evil.example/items", "//evil.example/items", "/system", "/admin/items/../jobs", "javascript:alert(1)"]
      .each do |back|
      get "/admin/items/anfs-skck", back: back
      assert_equal([["/admin/items", "Items"]], crumb_links, back)
    end
  end

  test "names the board, Waiting on you and a unit's catalog when it was opened from them" do
    get "/admin/items/anfs-skck", back: "/admin/items/board?column=draft"
    assert_equal([["/admin/items", "Items"], ["/admin/items/board?column=draft", "Board"]], crumb_links)

    get "/admin/items/waiting"
    assert_has(body, 'data-href="/admin/items/anfs-dj40?back=%2Fadmin%2Fitems%2Fwaiting"')
    get "/admin/items/anfs-skck", back: "/admin/items/waiting"
    assert_equal([["/admin/items", "Items"], ["/admin/items/waiting", "Waiting on you"]], crumb_links)

    get "/admin/units/crm"
    assert_equal([["/admin/items", "Items"]], crumb_links)
    assert_has(crumbs, ">crm</span>")
    assert_has(body, 'data-href="/admin/items/anfs-skck?back=%2Fadmin%2Funits%2Fcrm"')
    refute_has(body, "filter-fold", "item-filters") # a unit's list has no sidebar
    get "/admin/items/anfs-skck", back: "/admin/units/crm"
    assert_equal([["/admin/items", "Items"], ["/admin/units/crm", "crm"]], crumb_links)
  end

  test "carries the board as it is in its cards' links" do
    get "/admin/items/board?kind=bug&column=done"

    assert_has(body, 'data-href="/admin/items/anfs-1whd?back=%2Fadmin%2Fitems%2Fboard%3Fkind%3Dbug%26column%3Ddone"')
  end
end

# the Items plugin: the filter sidebar (core/ui's Views::FilterSidebar, anfs-oyg9s)
class WimItemsSidebarTest < WimItemsBase
  def checked(key) = sidebar.scan(/name="#{key}" value="([^"]+)" checked[ >]/).flatten

  def sidebar = body[%r{<aside id="item-filters".*?</aside>}m]

  def count(key, value, shown)
    %r{name="#{key}" value="#{value}"[^>]*><span[^>]*>[^<]+</span><span[^>]*>#{shown}</span>}
  end

  test "is a GET form beside the list that reloads the page's frame and advances the URL, /, Apply for no JS" do
    get "/admin/items"

    assert_has(body, '<turbo-frame id="items-page" target="_top">', 'data-controller="filter-sidebar"',
               '<form method="get" action="/admin/items" class="filter-sidebar-form flex flex-col gap-4" ' \
               'data-turbo-frame="items-page" data-turbo-action="advance" data-controller="facets"',
               "data-keys-filter",
               'data-facets-target="apply">Apply</button>', "9 of 12 items")
    assert_match(/<input type="search" [^<]*data-keys-filter=""[^<]*name="q" value=""/, body)
    refute_has(body, "items--filters", "Clear the filters")
    # the phone's Filters button; on a desktop the arrow at the table's top-left corner, before its headers
    assert_has(body, 'href="#item-filters"', 'data-action="filter-sidebar#open"')
    fold = body[/<button[^>]*class="filter-fold[^>]*>/]
    assert_has(fold, 'aria-controls="item-filters"', 'data-action="filter-sidebar#toggle"')
    assert_operator body.index("filter-fold"), :<, body.index("<thead")
  end

  test "offers every declared filter as checkboxes, its choices from the items, on the Board with their counts" do
    get "/admin/items/board"

    assert_equal(%w[State Kind Unit Priority Needs Tags], sidebar.scan(%r{<h3 [^>]*>(\w+)</h3>}).flatten)
    choices = ->(key) { sidebar.scan(/name="#{key}" value="([^"]+)"/).flatten }
    assert_equal(%w[draft ready done dropped], choices.call("state"))
    assert_equal(%w[bug idea plan task], choices.call("kind"))
    assert_equal(%w[0 1 2 3 4 none], choices.call("priority"))
    assert_equal(%w[person none], choices.call("needs"))
    assert_equal(%w[now-units toolkit none], choices.call("tags"))
    assert_match(count("state", "ready", 4), sidebar)
    assert_match(count("priority", "0", 1), sidebar)
    assert_has(sidebar, ">P0</span>")
    # a choice nothing would show is muted
    assert_match(/text-muted-foreground"><input type="checkbox" name="state" value="dropped"/, sidebar)
  end

  test "filters server-side: several values of one filter any, filters all, the ticked checked" do
    get "/admin/items?state=ready&state=draft&kind=bug,task"

    assert_equal(%w[anfs-1whd anfs-2erw anfs-ox8c anfs-dj40 anfs-j0ud anfs-0a2f].sort, ids.sort)
    assert_equal(%w[draft ready], checked("state"))
    assert_equal(%w[bug task], checked("kind"))
    assert_has(body, "6 of 12 items",
               'href="/admin/items?state=draft&state=ready&kind=bug&kind=task&not=state" ' \
               'data-turbo-frame="items-page" data-turbo-action="advance" ' \
               'class="text-xs">Leave them out')
    assert_match(%r{<a href="/admin/items" [^>]*class="items-clear[^"]*">Clear the filters</a>}, body)
    # the counts on a filter's choices hold the other filters: bugs and tasks by state (the Board's)
    get "/admin/items/board?state=ready&state=draft&kind=bug,task"
    assert_match(count("state", "done", 1), sidebar)
  end

  test "puts the count and Clear in the page's header with the tabs, above the sidebar and the list (anfs-kygen)" do
    get "/admin/items?state=ready"

    head = body[%r{<div class="filter-head[^"]*"><header class="items-head.*?</header>}m]
    assert_has(head, 'aria-label="Items"', 'class="items-count', 'class="items-clear',
               'data-action="filter-sidebar#open"')
    assert_operator body.index("filter-head"), :<, body.index('<div class="filter-panes')
    refute_has(body[/<div class="filter-main.*/m], "items-count")
    # Waiting has no sidebar: its header as before, no count
    get "/admin/items/waiting"
    assert_has(body, '<header class="items-head')
    refute_has(body, "filter-head", "items-count")
  end

  test "negates a filter with not=<key> or dsm's ^, and matches none (no value)" do
    get "/admin/items?state=done&not=state&priority=none"
    assert_equal(8, ids.size)
    assert_has(body, "Leaving out the ticked.", ">Show only them</a>",
               '<input type="hidden" name="not" value="state">')

    get "/admin/items?state=^done,dropped&needs=person"
    assert_equal(%w[anfs-skck anfs-dj40 anfs-j0ud].sort, ids.sort)
  end

  test "searches the id and title, every word" do
    get "/admin/items?q=LINEAR%20ui"
    assert_equal(["anfs-skck"], ids)

    get "/admin/items?q=anfs-1whd"
    assert_equal(["anfs-1whd"], ids)
  end

  test "reads only declared params and values that are a filter's choices; the rest never reaches the page" do
    get "/admin/items?state=active&state=%3Cscript%3E&unit=DSM&evil=1&q=#{"x" * 300}"

    assert_empty(checked("state"))
    assert_equal(["dsm"], checked("unit"))
    refute_has(body, "<script>", "evil")
    assert_has(body, "maxlength=\"200\"", "No item matches.")
    refute_has(body, "x" * 201)
  end

  test "keeps the filters across List and Board, and the grouping" do
    get "/admin/items?unit=dsm&group=unit"

    assert_match(%r{<a href="/admin/items/board\?unit=dsm&group=unit" [^>]*class="[^"]*">Board</a>}, body)
    assert_has(body, '<input type="hidden" name="group" value="unit">',
               'href="/admin/items?unit=dsm" data-turbo-frame="items-page" data-turbo-action="advance" ')
    assert_equal(["dsm"], groups)
  end

  test "filters the board's columns" do
    get "/admin/items/board?kind=bug"

    assert_equal({ "active" => "0", "ready" => "2", "draft" => "0", "done" => "1" }, columns)
    assert_has(body, 'action="/admin/items/board" class="filter-sidebar-form', "3 of 12 items", "filter-fold")
    refute_has(body, 'aria-label="Group"')
  end
end

# The List's sidebar counts nothing (anfs-c662z: the person, the counts off the Items list); the Board's does
class WimItemsUncountedTest < WimItemsBase
  def sidebar = body[%r{<aside id="item-filters".*?</aside>}m]

  test "counts nothing on the List (anfs-c662z): the same choices, no count, none muted, Facets' count pass not run" do
    tallied = 0
    tally = WimUi::Filters.instance_method(:tallies)
    WimUi::Filters.define_method(:tallies) do
      tallied += 1
      tally.bind_call(self)
    end
    get "/admin/items?state=ready&kind=bug,task"

    assert_equal(%w[State Kind Unit Priority Needs Tags Group], sidebar.scan(%r{<h3 [^>]*>(\w+)</h3>}).flatten)
    assert_equal(%w[draft ready done dropped], sidebar.scan(/name="state" value="([^"]+)"/).flatten)
    assert_match(/name="state" value="ready" checked/, sidebar)
    assert_has(sidebar, ">P0</span>", "Leave them out")
    refute_match(/tabular-nums/, sidebar)
    refute_match(/text-muted-foreground"><input type="checkbox"/, sidebar)
    assert_equal(0, tallied)
    assert_has(body, "of 12 items")
  ensure
    WimUi::Filters.send(:remove_method, :tallies)
  end
end

# anfs-hw0r8: the store's items and those of the stores above it (its parent spaces' docs)
# the Items plugin: the stores above (wim list --up)

class WimItemsAboveTest < WimItemsBase
  def org = (@org ||= "org/docs")

  def above
    @above ||=
      { "id" => "org-br4n", "kind" => "plan", "state" => "ready", "unit_id" => "brand", "title" => "Brand guideline",
        "path" => "/home/me/spaces/org/docs/items/org-br4n-brand-guideline.md",
        "created_at" => "2026-12-01T14:00:00+08:00", "store" => "org" }
  end

  def setup
    super
    # the store above it (dsm store list's above: its parent space's), the org's
    fixtures["dsm.store.list"] = [fixture("store-list.json").first.merge("above" => ["org"]),
                                  fixture("store-list.json").first.merge("store" => "org", "space" => "org",
                                                                         "spaces" => { "org" => {} },
                                                                         "source_id" => org, "prefix" => "org")]
    fixtures[WimUi::WSM_REPOS] += [{ "repository" => org, "dir" => "/home/me/spaces/org/docs" }]
    fixtures[["wim.item.list", { "store" => repo, "up" => true }]] =
      fixture("list.json").map { it.merge("store" => "anfs") } + [above]
  end

  test "lists them with its own, a Store facet when there are two, each row linked in its own store" do
    organizations!("anfs-dev", "org")
    get "/anfs-dev/items"

    assert_has(ids, "org-br4n", "anfs-skck")
    aside = body[%r{<aside id="item-filters".*?</aside>}m]
    assert_has(aside, ">Store<")
    assert_match(/name="store" value="org"/, aside)
    # each at its store's space's page: no link names a store (anfs-r569a)
    assert_match(%r{data-href="/org/items/org-br4n[?"]}, body)
    assert_match(%r{data-href="/anfs-dev/items/anfs-skck[?"]}, body)
    assert_has(body, 'data-write="/org/items/org-br4n"')
    refute_has(body, "repo=")

    get "/anfs-dev/items", store: "org"
    assert_equal(["org-br4n"], ids)
  end

  test "offers no Store facet for a store at the top (one store)" do
    rows = fixture("list.json").map { it.merge("store" => "anfs") }
    fixtures[["wim.item.list", { "store" => repo, "up" => true }]] = rows
    get "/admin/items"

    refute_has(body[%r{<aside id="item-filters".*?</aside>}m], ">Store<")
  end
end

# the Items plugin: the filters' model (WimUi::Filters)
class WimFiltersTest < WimItemsBase
  def items = (@items ||= WimUi::Item.many(fixture("list.json")))

  test "takes repeated and comma values, case-insensitively, as the choice is written" do
    filters = WimUi::Filters.parse("state=READY,draft&state=ready&tags=Toolkit", items)

    assert_equal({ "state" => %w[draft ready], "tags" => ["toolkit"] }, filters.selected)
    assert_equal("/admin/items?state=draft&state=ready&tags=toolkit", filters.href("/admin/items"))
  end

  test "takes a query string it cannot parse as no filter" do
    refute WimUi::Filters.parse("q=%E0%A4%A&state=%", items).any?
  end
end

# the Items plugin: an item
class WimItemTest < WimItemsBase
  test "shows its title, the ask once, the body left and its properties right, the commits folded, its Log" do
    get "/admin/items/anfs-skck"

    assert_predicate(last_response, :ok?)
    assert_has(body, "<title>anfs-skck · anfs</title>", "A Linear-style ui over dsm items",
               '<progress value="3" max="6" class="mr-1 w-16 align-middle"></progress>3 of 6',
               "core:anfs-skck-ui", "Design: the plugin seam (T004)</h2>", "Tasks</h2>",
               "☑ T001 dsm: JSON arrays", "☐ T005", "stack@03da2d3",
               '<dt class="text-muted-foreground">Written by</dt>', 'data-keys-back="/admin/items"',
               "data-item-page", 'aria-label="Properties"', ">Properties</summary>")
    refute_has(body, 'aria-selected="true"')
    assert_equal(1, body.scan("review this design before T005").size) # the box, not the body's paragraph again
    assert_match(%r{<summary [^>]*>\d+ commits?, (all merged|\d+ not merged)</summary>}, body)
    assert_has(body[%r{Timeline</h2>.*?</section>}m], "T001-T003 done in stack@ab1548d")
    refute_has(body, "Log</h2>")
  end

  test "lists its references out and its backlinks in, each linked in its own store (anfs-ivt4w)" do
    ref = lambda do |id, type, store, repo, title, via, **more|
      { "id" => id, "type" => type, "store" => store, "store_id" => "#{store}0000000"[0, 10], "repo" => repo,
        "path" => "/home/me/x", "title" => title, "state" => "ready", "via" => via, "url" => nil }.merge(more)
    end
    item = fixture("show-anfs-skck.json").merge(
      "refs" => [ref.call("rws-b1b1", "item", "rws", "rws/docs", "Beta plan", "refs", "resolved" => true),
                 ref.call("notes/guide.md", "doc", "rws", "rws/docs", "The guide", "refs", "resolved" => true),
                 ref.call("anfs-v19zc", "item", "anfs", repo, "Documents", "prose", "resolved" => true),
                 ref.call("dup-0001", "item", "dup", "gamma/docs", "Gamma one", "prose",
                          "resolved" => true, "ambiguous" => true),
                 ref.call("rws-nope", "item", "rws", nil, nil, "refs", "resolved" => false)],
      "backlinks" => [ref.call("rws-b2b2", "item", "rws", "rws/docs", "Beta base", "prose,link")]
    )
    fixtures[["wim.item.show", { "ref" => "anfs-skck", "store" => repo }]] = item
    get "/admin/items/anfs-skck"

    assert_predicate(last_response, :ok?)
    refs = body[%r{<section class="items-section items-refs">.*?</section>}m]
    assert_has(refs, "References</h2>", "Names</h3>", "Named by</h3>")
    names = refs[%r{data-refs="names".*?</ul>}m]
    # stores the ui does not have (no space of an organisation): Admin's pages, the store by the id
    assert_equal(["/admin/items/rws-b1b1", "/admin/docs/notes/guide.md",
                  "/admin/items/anfs-v19zc", "/admin/items/dup-0001"],
                 names.scan(/<a href="([^"]+)"/).flatten)
    assert_has(names, "Beta plan", "The guide", "front matter", "text", "ambiguous prefix", "not found",
               '<code class="font-mono text-xs [overflow-wrap:anywhere]">rws-nope</code>')
    # its own store is not named; another's is
    assert_has(names, '<span title="rws0000000">rws</span>')
    refute_has(names, ">anfs</span>")
    assert_has(refs[%r{data-refs="named-by".*?</ul>}m], "/admin/items/rws-b2b2", "Beta base", "text")
  end

  test "has no References section when it names nothing and nothing names it" do
    get "/admin/items/anfs-skck"

    refute_has(body, "items-refs")
  end

  test "answers the peek's frame with the item alone: no layout, no breadcrumb, not the selection (elk Q7)" do
    header "Turbo-Frame", "peek"
    get "/admin/items/anfs-skck"

    assert_predicate(last_response, :ok?)
    assert_match(/\A<turbo-frame id="peek">/, body)
    assert_has(body, "items-peek", "A Linear-style ui over dsm items", 'aria-label="Properties"', "stack@03da2d3")
    refute_has(body, "<html", 'aria-label="breadcrumb"', "pane-layout", "data-keys-row", "data-item-page")
  end

  test "offers the peek's state buttons: each other state a PATCH of state= (elk Q14)" do
    header "Turbo-Frame", "peek"
    get "/admin/items/anfs-skck"

    states = body[%r{<form method="patch" action="[^"]*anfs-skck[^"]*" class="peek-states.*?</form>}m]
    refute_nil(states)
    assert_has(states, 'name="state"', "Move to")
  end

  test "says so when the store has no item of that id: a 404" do
    get "/admin/items/anfs-zzzz"

    assert_equal(404, last_response.status)
    assert_has(body, "No item <code>anfs-zzzz</code> in this store.")
  end

  test "says what the store said when its read fails" do
    fixtures[["dsm.record.list", { "store" => "tkj76y3abc", "view" => "wim", "where" => ["id=anfs-skck"] }]] =
      { "exit" => 1, "error" => "dsm did not answer" }
    get "/admin/items/anfs-skck"

    assert_has(body, "dsm did not answer")
  end
end

# the Items plugin: an item's fields as the SDK types them (Quire's item, anfs-vpwr0)
class WimFieldsTest < WimItemsBase
  test "a unit's objective and its other fields, read from the typed fields; none empty" do
    fixtures[["wim.item.show", { "ref" => "crm", "store" => repo }]]["fields"] =
      { "objective" => "Contacts and deals", "status" => "on track", "tags" => [], "verified" => nil }
    get "/admin/units/crm"

    assert_predicate(last_response, :ok?)
    assert_has(body, "Contacts and deals", '<dt class="text-muted-foreground">Status</dt>', "on track")
    refute_has(body, '<dt class="text-muted-foreground">Objective</dt>', '<dt class="text-muted-foreground">Tags</dt>',
               '<dt class="text-muted-foreground">Verified</dt>')
  end

  test "who wrote it: generated's by, as wim's text or as Quire's {by, at}" do
    item = ->(generated) { Anfs::SDK::Tools::Wim::Item::ShowResult.from({ "fields" => { "generated" => generated } }) }

    assert_equal("agent-code", WimUi.agent(item.call("{by: agent-code, at: \"2026-12-16T03:02:26+08:00\"}")))
    quire = { "by" => "agent-docs", "at" => "2026-12-28T18:19:27+08:00" }
    assert_equal("agent-docs", WimUi.agent(item.call(quire)))
    assert_nil(WimUi.agent(item.call(nil)))
    assert_nil(WimUi.agent(Anfs::SDK::Tools::Wim::Item::ShowResult.from({})))
  end
end

# the Items plugin: a unit's feature catalog (a section of the unit's page)
class WimFeaturesTest < WimItemsBase
  test "is one table in build order: #, P, feature and what, area, state, the item or the row's slug" do
    get "/admin/units/crm"

    assert_predicate(last_response, :ok?)
    assert_has(reads, ["wim.item.list", { "kind" => "feature", "unit_id" => "crm", "store" => repo }])
    assert_has(body, "crm: features", "4 features, in build order: 1 done, 1 scheduled as items, 1 deferred.",
               'href="/admin/items/graph?unit=crm"', "Their graph ›")
    features = body.scan(/<td class="title">(?:<a [^>]*>|<span>)([^<]+)</).flatten
    assert_equal(["Contacts", "Filters, sort | search", "Duplicate merge", "Deal outcome"], features)
    assert_has(body, 'data-href="/admin/items/anfs-skck?back=%2Fadmin%2Funits%2Fcrm"',
               "Every list filtered, sorted and searched alike",
               '<code title="Dsm-Item: crm#deal-outcome">crm#deal-outcome</code>')
    row = '<tr class="quiet" data-keys-row="" data-href="/admin/items/anfs-skck[^"]*"'
    first = %r{#{row}.*?<td class="num muted">1</td>}
    assert_match(first, body)
    assert_match(%r{badge tone-warn[^"]*">deferred</span>}, body)
    assert_match(%r{badge tone-warn[^"]*">active</span>}, body)
  end

  test "says what each priority means, from the project's dsm.yml" do
    get "/admin/units/crm"

    assert_has(body, "<dt>P1</dt><dd>a small team misses it in week one</dd>")
  end

  test "is left out when the unit keeps none; the old catalog path goes to the unit's page" do
    get "/admin/units/toolkit-api"

    assert_predicate(last_response, :ok?)
    refute_has(body, "units-catalog")
    get "/admin/items/units/toolkit-api"
    assert_equal(301, last_response.status)
    assert_equal("/admin/units/toolkit-api", last_response.location)
  end

  test "is linked from an item's unit and from the list's unit groups" do
    get "/admin/items/anfs-skck"
    assert_match(%r{<a href="/admin/units/toolkit-api"[^>]*>toolkit-api</a>}, body)
    get "/admin/items", group: "unit"
    assert_has(body, '<a href="/admin/units/dsm" class="items-catalog-link')
  end

  test "groups the list by area (area/ tags) when an item has one" do
    get "/admin/items"
    refute_has(body, "group=area")
    items = WimUi::Item.many([{ "id" => "a", "tags" => ["area/records"] }, { "id" => "b", "tags" => [] }])
    assert_equal(["records", ""], WimUi.group(items, "area").map(&:first))
    assert_equal("area", WimUi::Filters.parse("group=area", []).group)
    assert_equal("none", WimUi::Filters.parse("group=nope", []).group)
  end
end

# Waiting on you's messages: agm message ls --to person --json's rows, and their answers
module WaitingMessages
  # agm message ls --to person --json's rows (agm.message.list by name: plain hashes)
  def messages
    @messages ||= [{ "message" => "1a2b3c4d", "kind" => "approval", "space" => "anfs-dev", "for" => "person",
                     "what" => "merge core +3", "age" => "2h", "status" => "requested",
                     "id" => "0195f3c2-7d1e-7a00-8000-00001a2b3c4d", "step" => "merge", "run" => "r-1",
                     "from" => "anfsd", "state" => "requested" },
                   { "message" => "5e6f7a8b", "kind" => "unhandled", "space" => "anfs-dev", "for" => "person",
                     "what" => "site.failed home/hosts/nas for nas-failed (verify)", "age" => "1d",
                     "status" => "failed", "id" => "0195f3c2-7d1e-7a00-8000-00005e6f7a8b", "step" => "dispatch",
                     "run" => "0195f3c2-7d1e-7a00-8000-00005e6f7a8b", "from" => "anfsd", "state" => "failed" }]
  end

  def message_of(id) = body[%r{<li id="message-#{id}".*?</li>}m] || flunk("no message #{id} on the page")

  # the buttons of html that are disabled (the attribute, not a class's disabled: variant)
  def disabled(html) = html.scan(/<button[^>]*\sdisabled[\s>=]/).size

  def answer_with(id, answer) = write("/admin/items/waiting/messages/#{id}/answers", { answer: }, method: :post)
end

# the Items plugin: waiting on you
class WimWaitingTest < WimItemsBase
  include WaitingMessages

  test "lists the items that need the person with the whole ask, the longest waiting first, then the messages" do
    get "/admin/items/waiting"

    assert_equal(%w[anfs-dj40 anfs-j0ud anfs-skck], ids)
    assert_has(body, "review this design before T005", "(d) adding a markdown gem", "Messages for you", "1a2b3c4d",
               "merge core +3", "1 of 3")
    refute_has(body, "anfs-ox8c", "<strong>Needs the person:</strong>")
  end

  test "shows one at a time on a phone (?at=), with Previous and Next" do
    get "/admin/items/waiting?at=1"

    assert_has(body, "2 of 3", 'href="/admin/items/waiting?at=0"', 'href="/admin/items/waiting?at=2"')
    cards = body.scan(/<div class="([^"]*items-waiting [^"]*)" data-keys-row/).flatten
    assert_equal([true, false, true], cards.map { it.include?("max-sm:hidden") })
  end

  test "adds the decisions proposed, the drafts over a week old and a warning of jobs' overlap" do
    fresh = fixture("list.json").map { it["id"] == "anfs-05xr" ? it.merge("created_at" => Time.now.iso8601) : it }
    fixtures[["wim.item.list", { "store" => repo }]] = fresh
    fixtures[["dsm.decision.list", { "store" => repo }]] =
      [{ "id" => "ADR-0002", "title" => "Stores declare their rules", "status" => "proposed", "date" => "2026-12-20",
         "unit_id" => nil, "ref" => "adr/0002.md" },
       { "id" => "ADR-0001", "title" => "One index", "status" => "accepted", "date" => "2026-12-01" }]
    fixtures[["wim.item.list", { "kind" => "decision", "store" => repo }]] =
      [{ "id" => "D3", "title" => "Lanes by unit", "status" => "proposed", "date" => "2026-12-10", "unit_id" => "crm" }]
    fixtures["agm.job.overlap"] = [{ "repo" => "kernel", "path" => "a.rb", "jobs" => %w[navy old], "items" => [] },
                                   { "repo" => "kernel", "path" => "b.rb", "jobs" => %w[navy grammar], "items" => [] }]

    get "/admin/items/waiting"

    decisions = body[%r{<section class="items-waiting-decisions.*?</section>}m]
    assert_has(decisions, "Decisions proposed", ">2<", "D3", "Lanes by unit", "crm · 2026-12-10", "ADR-0002",
               'href="/admin/docs/decisions?status=proposed"')
    refute_has(decisions, "One index")
    assert_operator(decisions.index("D3"), :<, decisions.index("ADR-0002"))
    drafts = body[%r{<section class="items-waiting-drafts.*?</section>}m]
    assert_has(drafts, "Drafts over a week old", "anfs-0a2f", "anfs-dj40", 'href="/admin/items?state=draft"')
    refute_has(drafts, "anfs-05xr", "anfs-skck")
    assert_operator(drafts.index("anfs-0a2f"), :<, drafts.index("anfs-dj40"))
    assert_has(body, "2 files are changed by two or more of 3 jobs", 'href="/admin/jobs"')
  end

  test "says nothing of decisions, drafts or overlap when there are none" do
    fixtures[["wim.item.list", { "store" => repo }]] = fixture("list.json").reject { it["state"] == "draft" }

    get "/admin/items/waiting"

    refute_has(body, "items-waiting-decisions", "items-waiting-drafts", "items-overlap")
  end

  test "says so when nothing waits, in one line each" do
    fixtures[["wim.item.list", { "store" => repo }]] = []
    fixtures[["agm.message.list", { "to" => "person" }]] = []

    get "/admin/items/waiting"

    assert_has(body, "Nothing waits on you.", "No message waits on you.", 'data-slot="empty"')
    refute_has(body, "Messages for you</h2>")
  end

  test "counts them in Work, and puts them on Home" do
    get "/admin/items"
    assert_match(%r{>Work<span class="count [^"]*" aria-label="3 waiting on you">3</span>}, body)

    get "/admin"
    assert_has(body, ">Waiting on you<", 'href="/admin/items/anfs-dj40"',
               "anfs-skck A Linear-style ui")
  end
end

# the Items plugin: a message's answers on Waiting on you (anfs-mhofg Q4)
class WimMessagesTest < WimItemsBase
  include WaitingMessages

  test "gives each message the answers its kind takes, a button each, the consequential asked first" do
    get "/admin/items/waiting"

    approval = message_of("1a2b3c4d")
    assert_equal(%w[approve refuse], approval.scan(/name="answer" value="(\w+)"/).flatten)
    assert_has(approval, 'action="/admin/items/waiting/messages/1a2b3c4d/answers"', ">Approve<", ">Refuse<",
               'title="agm message answer 1a2b3c4d approve"',
               "Approve merge core +3 in anfs-dev? anfsd runs its steps", "Refuse merge core +3 in anfs-dev?")
    assert_equal(0, disabled(approval))
    unhandled = message_of("5e6f7a8b")
    assert_equal(%w[redispatch dismiss], unhandled.scan(/name="answer" value="(\w+)"/).flatten)
    assert_has(unhandled, "Dismiss site.failed home/hosts/nas for nas-failed (verify) in anfs-dev? Nobody will")
    refute_has(body, "Read-only here")
  end

  test "answers a message as a job: agm message answer <id> <answer> through the ui, asked on the page" do
    answer_with("1a2b3c4d", "approve")

    assert_predicate(last_response, :ok?)
    started = plugin_jobs.started.last
    assert_equal("agm.message.answer", started[:request].method)
    assert_equal({ "id" => "1a2b3c4d", "verb" => "approve", "via" => "ui", "yes" => true }, started[:request].params)
    assert_equal({ subject: "1a2b3c4d", verb: "message" }, started.slice(:subject, :verb))
    assert_has(last_response.body, 'target="plugin-flash"')

    answer_with("5e6f7a8b", "dismiss")
    assert_equal({ "id" => "5e6f7a8b", "verb" => "dismiss", "via" => "ui", "yes" => true },
                 plugin_jobs.started.last[:request].params)
  end

  test "leaves to agm whether an answer fits the message, refusing (422) only a verb agm has none of" do
    answer_with("1a2b3c4d", "done")
    assert_equal("done", plugin_jobs.started.last[:request].params["verb"])

    plugin_jobs.started.clear
    [["1a2b3c4d", "merge"], ["1a2b3c4d", ""]].each do |id, verb|
      answer_with(id, verb)
      assert_equal(422, last_response.status, verb)
    end
    answer_with("1a2b;rm", "approve")
    assert_equal(404, last_response.status)
    assert_empty(plugin_jobs.started)
  end

  test "shows a running answer, and a refused one's reason (agm's last line) beside its buttons" do
    running = Anfs::Jobs::Job.new("j1", "plugin:items", "1a2b3c4d", "message",
                                  %w[agm message answer 1a2b3c4d approve], "running", nil, [], Time.now, nil, nil)
    refused = Anfs::Jobs::Job.new("j2", "plugin:items", "5e6f7a8b", "message",
                                  %w[agm message answer 5e6f7a8b redispatch], "failed", 1,
                                  ["agm: 5e6f7a8b is unhandled work: redispatch or dismiss it"], Time.now, nil, nil)
    plugin_jobs.define_singleton_method(:latest) { |_key| { "1a2b3c4d" => running, "5e6f7a8b" => refused } }

    get "/admin/items/waiting"

    assert_has(message_of("1a2b3c4d"), "Running", 'href="/commands/j1"', "agm message answer 1a2b3c4d approve")
    assert_equal(2, disabled(message_of("1a2b3c4d")))
    assert_has(message_of("5e6f7a8b"), 'role="alert"', 'href="/commands/j2"',
               "agm: 5e6f7a8b is unhandled work: redispatch or dismiss it")
    assert_equal(0, disabled(message_of("5e6f7a8b")))
  end

  test "shows the buttons disabled to a viewer who may not answer, and refuses (403) its answer" do
    ui.opts[:local_only] = false
    get "/admin/items/waiting", {}, { "REMOTE_ADDR" => "192.168.1.20" }

    assert_has(body, "Read-only here", "agm message answer &lt;id&gt;")
    assert_equal(4, disabled(body[%r{<ul class="items-messages.*?</ul>}m]))

    token = csrf_token
    custom_request("POST", "/admin/items/waiting/messages/1a2b3c4d/answers", { answer: "approve" },
                   { "HTTP_ORIGIN" => "http://localhost", "REMOTE_ADDR" => "192.168.1.20",
                     "HTTP_X_CSRF_TOKEN" => token })
    assert_equal(403, last_response.status)
    assert_empty(plugin_jobs.started)
  end
end

# the Items plugin: no setting of which store (anfs-r569a): a page's store is its path's; Admin's
# pages are every store's
class WimProjectSettingTest < WimItemsBase
  test "has none: /items/project is no page, and ?repo= and the old cookie mean nothing" do
    get "/admin/items/project", repo: repo, back: "/admin/items/board"
    assert_equal(404, last_response.status)

    get "/admin/items", repo: "other/docs"
    assert_predicate(last_response, :ok?)
    assert_has(ids, "anfs-skck")
    refute_has(body, "repo=", 'name="repo"')
    assert_nil(last_response.headers["set-cookie"].to_s[/anfs_items_repo/])
  end

  test "addresses a store by its wsm id (a space's role: docs), the directory aside, labelled by its space" do
    fixtures["dsm.store.list"] = fixture("store-list.json").map { it.merge("source" => "/elsewhere/docs") }

    get "/admin/items"

    assert_has(body, '<span class="items-project">Every space</span>')
    cnfs = { "store" => "cnfs", "space" => "cnfs", "source_id" => "cnfs/docs", "prefix" => "cnfs" }
    fixtures["dsm.store.list"] += [fixture("store-list.json").first.merge(cnfs)]
    fixtures[WimUi::WSM_REPOS] += [{ "repository" => "cnfs/docs", "dir" => "/x" }]
    fixtures[["wim.item.list", { "store" => "cnfs/docs" }]] = [fixture("list.json").first.merge("id" => "cnfs-a1b2")]
    ui.opts[:plugins]["items"].changed!
    get "/admin/items"
    assert_has(ids, "anfs-skck", "cnfs-a1b2") # every store's
    refute_has(body, 'name="repo"', "repo=")
  end

  test "labels a project of dsm 0.25 (no space) by its name" do
    fixtures["dsm.store.list"] = fixture("store-list.json").map { it.merge("space" => "-", "project" => true) }

    get "/admin/items/anfs-skck"

    assert_has(body, '<span class="items-project">anfs</span>')
  end

  test "addresses a store whose source is a source link: wsm space list's sources, not repo list's rows (anfs-pdmzq)" do
    fixtures[WimUi::WSM_REPOS] = []
    link = { "source" => "anfs/docs", "name" => "docs", "dir" => "/home/me/sources/anfs/docs", "status" => "ok" }
    space = { "space" => "anfs-dev", "dir" => "/home/me/spaces/anfs-dev", "sources" => { "docs" => link } }
    fixtures[WimUi::WSM_SPACES] = [space]

    get "/admin/items"

    assert_has(ids, "anfs-skck")
    # by its directory alone: the link in the space
    fixtures["dsm.store.list"] = fixture("store-list.json").map { it.merge("source_id" => "") }
    ui.opts[:plugins]["items"].changed!
    get "/admin/items"
    assert_has(ids, "anfs-skck")
  end

  test "says so when no project can be addressed" do
    fixtures[WimUi::WSM_REPOS] = []

    get "/admin/items"

    assert_has(body, "No docs store whose repository wsm knows")
  end
end

# Admin with a second store, rws/docs (rws's store): every store's records together, each at
# its space's page when the ui has its organisation (anfs-r569a), else Admin's
# A second project, rws/docs (rws's store)
module RwsProject
  def rws = (@rws ||= "rws/docs")

  def rws_item
    @rws_item ||= fixture("show-anfs-skck.json").merge("id" => "rws-udlp", "unit_id" => "sites",
                                                       "blocked_by_ids" => ["rws-a1b2"],
                                                       "blocks" => ["rws-c3d4"])
  end

  def crumbs = body[%r{<nav aria-label="breadcrumb".*?</nav>}m]

  def crumb_links = crumbs.scan(%r{<a href="([^"]*)"[^>]*>([^<]+)</a>})

  def rws_project
    fixtures["dsm.store.list"] += [fixture("store-list.json").first.merge("store" => "rws", "space" => "rws",
                                                                          "spaces" => { "rws" => {},
                                                                                        "rws/infra" => {} },
                                                                          "source_id" => rws, "prefix" => "rws")]
    fixtures[WimUi::WSM_REPOS] += [{ "repository" => rws, "dir" => "/home/me/spaces/rws/docs" }]
    fixtures[["wim.item.show", { "ref" => "rws-udlp", "store" => rws }]] = rws_item
    fixtures[["wim.item.list", { "store" => rws }]] =
      fixture("list.json").first(3).map { it.merge("unit_id" => "sites", "store" => "rws") }
    fixtures[["wim.item.show", { "ref" => "sites", "store" => rws }]] =
      fixtures[["wim.item.show", { "ref" => "crm", "store" => repo }]]
    fixtures[["wim.item.list", { "kind" => "feature", "unit_id" => "sites", "store" => rws }]] = []
    fixtures[["dsm.store.show", { "store" => rws }]] = fixture("store-show.json")
  end
end

class WimOtherProjectTest < WimItemsBase
  include RwsProject

  def setup
    super
    rws_project
  end

  test "opens an item of a store no organisation has in Admin, its store the one that has its id" do
    # what it blocks: an item of its store that waits on it
    fixtures[["wim.item.list", { "store" => rws }]] << fixture("list.json")[3].merge(
      "id" => "rws-c3d4", "unit_id" => "sites", "store" => "rws", "blocked_by_ids" => ["rws-udlp"]
    )
    get "/admin/items/rws-udlp"

    assert_predicate(last_response, :ok?)
    assert_has(reads, ["dsm.record.show", { "ref" => "rws-udlp", "store" => rws }])
    assert_match(%r{<a href="/admin/items/rws-a1b2"[^>]*>rws-a1b2</a>}, body)
    assert_match(%r{<a href="/admin/items/rws-c3d4"[^>]*>rws-c3d4</a>}, body)
    assert_equal([["/admin/items", "Items"]], crumb_links)
    refute_has(body, "repo=")
  end

  test "lists every store's items; with its organisation, each row at its space's page" do
    organizations!("rws")
    get "/admin/items", state: "ready"

    assert_predicate(last_response, :ok?)
    # each store's own, on its models
    assert_has(reads, ["dsm.record.list", { "store" => "rws-tkj76y3abc", "view" => "wim" }],
               ["dsm.record.list", { "store" => "tkj76y3abc", "view" => "wim" }])
    assert_match(%r{data-href="/rws/items/anfs-[a-z0-9]+[?"]}, body)
    assert_match(%r{data-write="/rws/items/anfs-[a-z0-9]+"}, body)
    assert_match(%r{data-href="/admin/items/anfs-[a-z0-9]+[?"]}, body) # anfs-dev's: no organisation here
    refute_has(body, "repo=", 'name="repo"')
  end

  test "goes to an item's page at its space's, with its organisation" do
    organizations!("rws")
    get "/admin/items/rws-udlp", back: "/admin/items"
    assert_equal(302, last_response.status)
    assert_equal("/rws/items/rws-udlp?back=%2Fadmin%2Fitems", last_response.location)
  end

  test "keeps the query when /admin/items/units/:unit moves to /admin/units/:unit" do
    get "/admin/items/units/sites", state: "ready"

    assert_equal(301, last_response.status)
    assert_equal("/admin/units/sites?state=ready", last_response.location)
  end

  test "leaves the links of a page that named no project as they were" do
    get "/admin/items/anfs-skck"

    assert_match(%r{<a href="/admin/units/toolkit-api"[^>]*>toolkit-api</a>}, body)
    assert_equal([["/admin/items", "Items"]], crumb_links)
    refute_has(body, "repo=")
  end
end

# the Items plugin: writes, PATCH /admin/items/:id, only as jobs running wim update or state=set
class WimItemWritesTest < WimItemsBase
  test "sets a state" do
    write "/admin/items/anfs-skck", { repo:, state: "done" }

    assert_predicate(last_response, :ok?)
    assert_equal([{ request: Anfs::Request.of("wim.item.update", id: "anfs-skck", assignment: ["state=done"], store: repo),
                    subject: "anfs-skck", verb: "state" }], plugin_jobs.started)
  end

  test "sets a priority" do
    write "/admin/items/anfs-1whd", { repo:, priority: "2" }

    assert_equal(Anfs::Request.of("wim.item.update", id: "anfs-1whd", assignment: ["priority=2"], store: repo),
                 plugin_jobs.started.first[:request])
  end

  test "writes to the store of the page's path: a repo the request names is nothing (anfs-r569a)" do
    write "/admin/items/anfs-skck", { repo: "other/docs", state: "done" }

    assert_predicate(last_response, :ok?)
    assert_equal(Anfs::Request.of("wim.item.update", id: "anfs-skck", assignment: ["state=done"], store: repo),
                 plugin_jobs.started.first[:request])
  end

  test "refuses anything else: another state, a priority out of range, no write" do
    [{ state: "active" }, { priority: "7" }, { promote: "1" }, { state: "" }].each do |params|
      write "/admin/items/anfs-skck", params
      assert_equal(422, last_response.status, params.inspect)
    end
    assert_empty(plugin_jobs.started)
  end

  test "answers 400 to a param of the wrong shape, 404 to what is not an item's id" do
    write "/admin/items/anfs-skck", { repo:, state: %w[done ready] }
    assert_equal(400, last_response.status)
    write "/admin/items/anfs-skck;rm", { repo:, state: "done" }
    assert_equal(404, last_response.status)
    assert_empty(plugin_jobs.started)
  end

  test "is refused (403) without the page's CSRF token, from another site, or another machine" do
    custom_request("PATCH", "/admin/items/anfs-skck", { repo:, state: "done" }, { "HTTP_ORIGIN" => "http://localhost" })
    assert_equal(403, last_response.status)
    write "/admin/items/anfs-skck", { repo:, state: "done" }, token: "x" * 84
    assert_equal(403, last_response.status)
    token = csrf_token
    custom_request("PATCH", "/admin/items/anfs-skck", { repo:, state: "done" },
                   { "HTTP_ORIGIN" => "http://evil.example", "HTTP_X_CSRF_TOKEN" => token })
    assert_equal(403, last_response.status)
    ui.opts[:local_only] = false
    remote = { "HTTP_ORIGIN" => "http://localhost", "REMOTE_ADDR" => "192.168.1.20", "HTTP_X_CSRF_TOKEN" => token }
    custom_request("PATCH", "/admin/items/anfs-skck", { repo:, state: "done" }, remote)
    assert_equal(403, last_response.status)
    assert_empty(plugin_jobs.started)
  end
end

# An organisation whose root space keeps no docs store, its one store in a space below it
# (/anfs/items, the store in anfs/technical: the person, 2026-12-30): the root's pages read that store
class WimStoreBelowTest < WimItemsBase
  def setup
    super
    fixtures["dsm.store.list"] = fixture("store-list.json").map do |row|
      row.merge("space" => "anfs-dev/technical", "spaces" => { "anfs-dev/technical" => {} })
    end
    organizations!("anfs-dev")
  end

  test "reads the one store of the spaces below the organisation's root, its links at the root's path" do
    get "/anfs-dev/items"

    assert_predicate(last_response, :ok?)
    refute_has(body, "No docs store")
    assert_has(ids, "anfs-skck")
    assert_match(%r{data-href="/anfs-dev/items/anfs-skck[?"]}, body)

    get "/anfs-dev/items/anfs-skck"
    assert_predicate(last_response, :ok?)
    assert_has(body, ">anfs-skck</code>")
  end

  test "finds the place from dsm store list's spaces: no dsm store show of a space (anfs-q78qb)" do
    get "/anfs-dev/items"

    assert_predicate(last_response, :ok?)
    assert_has(ids, "anfs-skck")
    assert_empty(reads.select { |method, params| method == "dsm.store.show" && params.key?("space") })
  end

  test "reads none when the spaces below keep several: the page says so" do
    second = fixture("store-list.json").first.merge("store" => "two", "space" => "anfs-dev/other",
                                                    "spaces" => { "anfs-dev/other" => {} },
                                                    "source_id" => "anfs-dev/other-docs", "prefix" => "two")
    fixtures["dsm.store.list"] += [second]
    fixtures[WimUi::WSM_REPOS] += [{ "repository" => "anfs-dev/other-docs", "dir" => "/home/me/x" }]
    get "/anfs-dev/items"

    assert_has(body, "No docs store")
  end
end

# the Items plugin: ids
class WimIdsTest < WimItemsBase
  test "takes a ref of a path segment's shape, an id or a name; which, and whether, is the store's (sagebrush Q3)" do
    %w[anfs-skck anfs-m8dwu falcon quiet-otter].each { assert_match(WimUi::REF, it) }
    ["Anfs-skck", "-x", "a/b", "..", "x y", "a" * 64].each { refute_match(WimUi::REF, it) }
    get "/admin/items/anfs-m8dwu"
    assert_has(body, "No item <code>anfs-m8dwu</code>") # the item's page: the store has none of it
    assert_equal(404, last_response.status)
    get "/admin/items/Anfs-skck"
    assert_equal(404, last_response.status)
    refute_has(body, "No item")
  end
end

# In an organisation (anfs/ui's organisation pages, anfs-ky0g6): /rws/items is rws's stores only,
# every link under /rws; a store is known from the page's path (anfs-r569a): /rws/items the root
# space's, /rws/infra/items infra's (its own, or the one above it it uses), no ?repo= in a link
class WimOrganizationTest < WimItemsBase
  include RwsProject

  def setup
    super
    rws_project
    orgs = [{ "organization" => "rws", "origin" => nil, "resolve" => "auto", "priority" => 1, "layer" => "machine",
              "ui" => true, "sources" => [] }]
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
    # rws/infra, a sub-space that uses its parent's store (dsm store list's spaces name it with rws)
    fixtures[["wsm.space.show", { "space" => "rws/infra" }]] =
      { "space" => "rws/infra", "status" => "ok", "repos" => [] }
  end

  test "lists the organisation's stores' items only, every link in it" do
    get "/rws/items"

    assert last_response.ok?
    assert_has(body, 'href="/rws/items/board"', 'data-href="/rws/items/', 'href="/rws/items"')
    refute_has(body, "anfs-dev/docs", 'href="/admin/items', "repo=")
  end

  test "knows the store from the path: no ?repo= in its links; an old link with ?repo= still opens" do
    get "/rws/items/rws-udlp"
    assert last_response.ok?
    assert_match(%r{<a href="/rws/units/sites"[^>]*>sites</a>}, body)
    assert_match(%r{<a href="/rws/items/rws-a1b2"[^>]*>rws-a1b2</a>}, body)
    refute_has(body, "repo=")

    get "/rws/items/rws-udlp", repo: rws
    assert last_response.ok?
    assert_match(%r{<a href="/rws/units/sites"[^>]*>sites</a>}, body)
    refute_has(body, "repo=rws")
  end

  test "a row's title opens its item in the peek, the page's ?item= at once; a card's on the Board (elk Q7)" do
    get "/rws/items", item: "anfs-skck"

    assert_has(body, 'data-peek="anfs-skck"', '<dialog class="peek"', 'data-peek-href-value="/rws/items/__ID__"',
               'data-peek-open-value="anfs-skck"', 'href="/rws/items/anfs-skck" class="peek-expand"')
    get "/rws/items/board"
    assert_has(body, 'data-peek="anfs-skck"', 'data-peek-open-value=""')
    get "/rws/items", item: "../x"
    assert_has(body, 'data-peek-open-value=""')
  end

  test "a sub-space's pages read the store it uses, and link under its path" do
    get "/rws/infra/items"

    assert last_response.ok?
    assert_has(body, 'href="/rws/infra/items/board"', 'data-href="/rws/infra/items/')
    refute_has(body, "repo=")
    tabs = body[%r{<nav[^>]*class="segmented.*?</nav>}m]
    assert_has(tabs, 'href="/rws/infra/items/board"')
    refute_has(tabs, 'href="/rws/items/board"') # the rail's are the organisation's (its root space's)
    get "/rws/infra/items/rws-udlp"
    assert_match(%r{<a href="/rws/infra/units/sites"[^>]*>sites</a>}, body)
    crumbs = body[%r{<nav aria-label="breadcrumb".*?</nav>}m]
    assert_has(crumbs, 'href="/rws/infra/items"')
  end

  test "an attention line on the organisation's Home links to the record at its store's space" do
    project = WimUi.projects(ui.opts[:plugins].first).first.find { |row| row.repo == rws }
    assert_equal "/rws/items/rws-a1b2", WimUi.home_path("rws", project, "/items/rws-a1b2")
    # Admin's Home: under /admin, whole (its page goes to the space's)
    assert_equal "/admin/items/x", WimUi.home_path(nil, project, "/items/x")
    # a store no space names: at the organisation's place, never bare (/items/x: a 404)
    assert_equal "/rws/items/x", WimUi.home_path("rws", nil, "/items/x")
  end
end

# The list and an item's page on the models (keel, anfs-klmu0): a store's Item from its item type,
# read through the ui's one connection, each page's reads its relations' and their preloads under
# strict_loading. The budgets are calls once the store's models are built (the first page's
# dsm.store.show and the store's schemas: dsm.schema.list and show); the rail's count (wim count,
# kept COUNT_TTL seconds) is beside them, on a page's first draw only.
class WimModelsTest < WimItemsBase
  include RwsProject

  # What a page read: each [method, params], the rail's count apart
  def visit(path, **params)
    before = reads.size
    get path, params
    assert_predicate(last_response, :ok?, last_response.body[0, 300])
    rail, page = reads.drop(before).partition { it.first == "wim.count" }
    [page, rail.size]
  end

  def store_id = "tkj76y3abc"

  test "builds a store's models once: its show and its schemas, on the first page that reads them" do
    get "/admin/items"
    built = reads.select { %w[dsm.store.show dsm.schema.list].include?(it.first) }
    assert_equal([["dsm.store.show", { "store" => repo }], ["dsm.schema.list", { "store" => store_id }]], built)
    shown = reads.select { it.first == "dsm.schema.show" }.map(&:last).partition { it.key?("store") }
    assert_equal([%w[anfs/document anfs/item], ModelSchemas::SCHEMAS.keys.sort],
                 shown.map { it.map { it["address"] }.sort }, "its types' values, then each schema once")

    reads.clear
    get "/admin/items"
    get "/admin/items/anfs-skck"
    assert_empty(reads.map(&:first) & %w[dsm.schema.list dsm.schema.show])
  end

  test "reads the list in 2 calls: every item, and their units; the rail's count beside them" do
    get "/admin/items"
    calls, rail = visit("/admin/items")

    units = fixture("list.json").map { it["unit_id"] }.uniq
    assert_equal([["dsm.record.list", { "store" => store_id, "view" => "wim" }],
                  ["dsm.record.list", { "store" => store_id, "view" => "wim.units",
                                        "where" => ["id=#{units.join(",")}"] }]], calls)
    assert_equal(0, rail) # kept COUNT_TTL seconds
    assert_has(body, "9 of 12 items")
  end

  test "reads an item's page in 7 calls: its row, its unit, what it blocks, its reports, its record, its graph, " \
       "its questions" do
    get "/admin/items/anfs-skck"
    calls, = visit("/admin/items/anfs-skck")

    assert_equal(7, calls.size, calls.inspect)
    assert_has(calls, ["dsm.record.list", { "store" => store_id, "view" => "wim", "where" => ["id=anfs-skck"] }],
               ["dsm.record.list", { "store" => store_id, "view" => "rsm", "where" => ["item_ids=anfs-skck"] }],
               ["dsm.record.list", { "store" => store_id, "view" => "wim.units", "where" => ["id=toolkit-api"] }],
               ["dsm.record.list", { "store" => store_id, "view" => "wim", "where" => ["blocked_by_ids=anfs-skck"] }],
               ["dsm.record.show", { "ref" => "anfs-skck", "store" => repo }],
               ["wim.graph.show", { "id_arg" => "anfs-skck", "store" => repo }],
               ["dsm.question.list", { "id" => "anfs-skck", "store" => repo }])
    refute_has(calls.map(&:first), "wim.item.show") # wim show: 1.5 s; its prose is dsm record show's
  end

  test "lists the reports that name it, newest first, each its report's page (scholar: item.reports)" do
    organizations!("anfs-dev")
    report = lambda do |id, name, to, items|
      { "id" => id, "name" => name, "title" => "Release notes", "report_definition" => "anfs/release-notes",
        "window_to_at" => to, "item_ids" => items }
    end
    fixtures[["rsm.report.list", { "store" => repo }]] = [
      report.call("anfs-rrrr1", "Release notes, 2026-12-23", "2026-12-23T21:27:00+08:00", %w[anfs-skck]),
      report.call("anfs-rrrr2", "Release notes, 2026-12-29", "2026-12-29T15:45:00+08:00", %w[anfs-skck anfs-2erw]),
      report.call("anfs-rrrr3", "Release notes, 2026-12-30", "2026-12-30T10:00:00+08:00", %w[anfs-2erw])
    ]
    get "/anfs-dev/items/anfs-skck"

    facts = body[%r{<dl class="items-facts.*?</dl>}m]
    assert_has(facts, "Reports", 'href="/anfs-dev/reports/anfs-rrrr2"', ">Release notes, 2026-12-29<",
               'href="/anfs-dev/reports/anfs-rrrr1"')
    refute_has(facts, "anfs-rrrr3")
    assert_operator(facts.index("anfs-rrrr2"), :<, facts.index("anfs-rrrr1"))
  end

  test "names no reports when none names it" do
    get "/admin/items/anfs-skck"

    refute_has(body[%r{<dl class="items-facts.*?</dl>}m], "Reports")
  end

  test "reads what it waits on in one call more, and those in another store in one call for that store" do
    skck = fixtures[["wim.item.show", { "ref" => "anfs-skck", "store" => repo }]]
    skck["blocked_by_ids"] = %w[anfs-2erw anfs-gone]
    rws_project
    # rws's first item (rws-anfs-skck), and one of a store this machine has not
    # its external_blocked_by in the view's row (wim list's, its front matter whole: trinket)
    fixtures[["wim.item.list", { "store" => repo }]].find { it["id"] == "anfs-skck" }["external_blocked_by"] =
      [{ "store_id" => "rws-#{store_id}", "record_id" => "rws-anfs-skck" },
       { "store_id" => "nowhere000", "record_id" => "far-a1b2" }]
    fixtures[["wim.item.list", { "store" => rws }]][0]["id"] = "rws-anfs-skck"
    get "/admin/items/anfs-skck"
    calls, = visit("/admin/items/anfs-skck")

    waits = { "store" => store_id, "view" => "wim", "where" => %w[id=anfs-2erw,anfs-gone] }
    elsewhere = { "store" => "rws-#{store_id}", "view" => "wim", "where" => %w[id=rws-anfs-skck] }
    assert_has(calls, ["dsm.record.list", waits], ["dsm.record.list", elsewhere])
    facts = body[%r{<aside class="items-properties.*?</aside>}m]
    # a record of the store's: its title and state; one it has not, as wim names it
    assert_match(%r{<a href="/admin/items/anfs-2erw" title="[^"]+ \(ready\)">anfs-2erw</a>}, facts)
    assert_has(facts, '<a href="/admin/items/anfs-gone">anfs-gone</a>', ">Blocked by, elsewhere</dt>",
               '<a href="/admin/items/rws-anfs-skck"', "A Linear-style ui over dsm items",
               '<span class="text-muted-foreground" title="Store nowhere000 is not reachable here">far-a1b2</span>')
  end

  test "reads no association lazily: strict_loading raises on one the page did not preload" do
    get "/admin/items"
    registry = WimUi::Models.registry(ui, repo)
    item = registry.model(:item).in(repo).strict_loading.preload(:unit).to_a.first

    assert_equal("toolkit-api", item.unit&.key) # preloaded
    assert_raises(Anfs::Model::StrictLoadingViolationError) { item.blocked_by.to_a }
  end

  test "keeps nothing anfsd keeps by store version: a page read again reads it again" do
    get "/admin/items"
    first, = visit("/admin/items")
    again, = visit("/admin/items")

    assert_equal(first, again)
  end
end
