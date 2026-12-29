# frozen_string_literal: true

# The rail's count and Home's list from one wim count call, and a page reading only the store it
# is about (anfs-tfja3). The reads are the fixtures' (test/fixtures, wim's, dsm's and wsm's real
# --json), the counts' answer made from them (counts_support.rb); a second store is the first's,
# renamed.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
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
      "wsm.repo.list" => repos,
      "wsm.space.list" => [],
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
    assert_includes(reads, ["wim.count", { "store" => [repo, other], "limit" => WimUi::Counts::LIMIT.to_s }])
    assert_equal(1, reads.count { |method, _| method == "wim.count" })
    # three waiting in each store
    assert_match(%r{aria-label="6 waiting on you">6</span>}, body)

    get "/admin"
    assert_has(body, "anfs-dj40", "rws-anfs-dj40", "Waiting on you")
    assert_equal(1, reads.count { |method, _| method == "wim.count" })
  end

  test "reads no store's whole list for them" do
    get "/admin"

    assert_empty(reads.map(&:first) & %w[wim.item.list dsm.question.list])
  end

  test "reads every store's list for Admin's page, each once" do
    get "/admin/items"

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

# a store's list read again only when its version moved
class WimListVersionTest < WimCountsBase
  test "serves the list again while the store's version is the same, and reads it when it moved" do
    get "/admin/items"
    assert_equal(1, lists.count { |_, params| params["store"] == repo })

    plugin.changed!
    get "/admin/items"
    assert_equal(1, lists.count { |_, params| params["store"] == repo }, "the same version: not read again")

    version[repo] = "v2"
    plugin.changed!
    get "/admin/items"
    assert_equal(2, lists.count { |_, params| params["store"] == repo }, "a new version: read again")

    get "/admin/items/board"
    assert_equal(2, lists.count { |_, params| params["store"] == repo })
  end

  test "reads a store with stores above it as the ui's read keeps it, not by version" do
    fixtures["dsm.store.list"] = stores.map { it.merge("above" => ["x"]) }

    get "/admin/items"
    plugin.changed!
    get "/admin/items"

    assert_equal(2, lists.count { |_, params| params["store"] == repo })
  end
end
