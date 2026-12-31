# frozen_string_literal: true

# The rail's count and Home's list from one wim count call, and a page reading only the store it
# is about (anfs-tfja3). The reads are the fixtures' (test/fixtures, wim's, dsm's and wsm's real
# --json), the counts' answer made from them (counts_support.rb); a second store is the first's,
# renamed.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "store_engine"
require_relative "counts_support"

# two stores, and what each reads
class WimCountsBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = "anfs-dev/docs"

  def other = "rws/docs"

  def version = (@version ||= { repo => "v1", other => "w1" })

  def reads = (@reads ||= [])

  def stores
    first = fixture("store-list.json")
    first + first.map { it.merge("store" => "rws", "source_id" => other, "source" => "/home/me/spaces/rws/docs") }
  end

  def repos
    first = fixture("wsm-repo-list.json")
    first + [{ "repository" => other, "status" => "clean", "url" => "git@x:rws/docs", "ahead" => "0", "space" => "rws",
               "path" => "docs", "dir" => "/home/me/spaces/rws/docs" }]
  end

  # what wim count answers for the two stores now
  def counted
    [counts_for(repo, list: fixture("list.json")),
     counts_for(other, list: fixture("list.json").map { it.merge("id" => "rws-#{it["id"]}") }).merge("store" => "rws")]
  end

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => stores,
      WimUi::WSM_REPOS => repos,
      WimUi::WSM_SPACES => [],
      ["wim.item.list", { "store" => repo }] => fixture("list.json"),
      ["wim.item.list", { "store" => other }] => fixture("list.json"),
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def plugin = ui.opts[:plugins]["items"]

  # what wim count answers (a test sets it to a failure)
  attr_writer :counts

  def counts = @counts || counted

  # the params of each read of a method
  def asked(name) = reads.filter_map { |method, params| [method, params] if method == name }

  def lists = asked("wim.item.list")

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      next counts if method == "wim.count"
      next version_for(params["store"].first, version[params["store"].first]) if method == "dsm.count"

      # the models' reads (the list, an item's page) from the same fixtures (StoreEngine)
      engine = StoreEngine.answer(method, params, fixtures, item_type: fixture("item-type.json"))
      next engine unless engine.nil?

      fixtures.fetch(params.empty? ? method : [method, params]) do
        fixtures.fetch([method, params.except("up")]) { { "exit" => 1, "error" => "no fixture: #{method} #{params}" } }
      end
    end
    WimUi::Lists.forget
  end
end

# the rail and Home
class WimCountsTest < WimCountsBase
  test "counts every store in one call: the rail's count and Home's list" do
    get "/admin/items"

    assert_predicate(last_response, :ok?)
    # every read of it is the one call for every store (anfsd keeps it by the stores' versions: the
    # ui never does, Anfs::KeptByVersion)
    counted = [{ "store" => [repo, other], "limit" => WimUi::Counts::LIMIT.to_s }]
    assert_equal(counted, asked("wim.count").map(&:last).uniq)
    # three waiting in each store
    assert_match(%r{aria-label="6 waiting on you">6</span>}, body)

    get "/admin"
    assert_has(body, "anfs-dj40", "rws-anfs-dj40", "Waiting on you")
    assert_equal(counted, asked("wim.count").map(&:last).uniq)
  end

  test "reads no store's whole list for them" do
    get "/admin"

    assert_empty(reads.map(&:first) & %w[wim.item.list dsm.question.list])
  end

  test "reads every store's items for Admin's page, each once, on its models" do
    get "/admin/items"

    items = asked("dsm.record.list").select { |_, params| params["view"] == "wim" }
    assert_equal([["dsm.record.list", { "store" => "tkj76y3abc", "view" => "wim" }],
                  ["dsm.record.list", { "store" => "rws-tkj76y3abc", "view" => "wim" }]], items)
    # and each store's units, once (their view: anfs-a58qo)
    assert_equal(%w[tkj76y3abc rws-tkj76y3abc],
                 asked("dsm.record.list").filter_map { |_, params| params["store"] if params["view"] == "wim.units" })
    assert_empty(lists)
  end

  test "reads every store's list for Admin's board, each once" do
    get "/admin/items/board"

    assert_equal([["wim.item.list", { "store" => repo, "up" => true }],
                  ["wim.item.list", { "store" => other, "up" => true }]], lists)
  end

  test "gives Home the first lines of each list and counts them all" do
    self.counts = counted.each { it["waiting"]["count"] = 40 }

    get "/admin"

    assert_has(body, "anfs-dj40", ">77 more</span>", 'href="/admin/items/waiting"')
    assert_match(%r{aria-label="80 waiting on you">80</span>}, body)
  end

  test "shows no count when counting failed (an older wim), and the pages still work" do
    self.counts = { "exit" => 1, "error" => "wim has no command 'count'" }

    get "/admin/items"
    assert_predicate(last_response, :ok?)
    refute_has(body, "waiting on you")

    get "/admin"
    assert_predicate(last_response, :ok?)
    refute_has(body, "anfs-dj40")
  end
end

# a store's list (the board's, the unit page's, Waiting's) read again only when its version moved
class WimListVersionTest < WimCountsBase
  test "serves the list again while the store's version is the same, and reads it when it moved" do
    get "/admin/items/board"
    assert_equal(1, lists.count { |_, params| params["store"] == repo })

    plugin.changed!
    get "/admin/items/board"
    assert_equal(1, lists.count { |_, params| params["store"] == repo }, "the same version: not read again")

    version[repo] = "v2"
    plugin.changed!
    get "/admin/items/board"
    assert_equal(2, lists.count { |_, params| params["store"] == repo }, "a new version: read again")

    get "/admin/items/board"
    assert_equal(2, lists.count { |_, params| params["store"] == repo })
  end

  # Each agent's commit moves a store's version: forgetting every read the ui kept made the next
  # page of any kind ask every tool again (harvest, anfs-qypns: a space's page 10-30 s under load)
  test "a new version reads the list again and forgets nothing else the ui read" do
    get "/admin/items/board"
    others = reads.count { it.first != "wim.item.list" && it.first != "dsm.count" }

    version[repo] = "v2"
    get "/admin/items/board"

    assert_equal(2, lists.count { |_, params| params["store"] == repo }, "a new version: read again")
    assert_equal(others, reads.count { it.first != "wim.item.list" && it.first != "dsm.count" },
                 "no other read asked again")
  end

  test "reads a store with stores above it as the ui's read keeps it, not by version" do
    fixtures["dsm.store.list"] = stores.map { it.merge("above" => ["x"]) }

    get "/admin/items/board"
    plugin.changed!
    get "/admin/items/board"

    assert_equal(2, lists.count { |_, params| params["store"] == repo })
  end
end
