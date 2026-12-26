# frozen_string_literal: true

# The rail's counts and Home's lists from one dsm count call, and a page reading only the store
# it is about (anfs-tfja3). The reads are the fixtures' (test/fixtures, dsm's and wsm's real --json),
# the counts' answer made from them (counts_support.rb); a second store is the first's, renamed.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "counts_support"

# two stores, and what each reads
class DsmCountsBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = "anfs-dev/docs"

  def other = "rws/docs"

  def version = (@version ||= { repo => "v1", other => "w1" })

  def reads = (@reads ||= [])

  def questions = (@questions ||= fixture("questions-anfs-skck.json"))

  def stores
    first = fixture("store-list.json")
    first + first.map { it.merge("store" => "rws", "source_id" => other, "source" => "/home/me/spaces/rws/docs") }
  end

  def repos
    first = fixture("wsm-repo-list.json")
    first + [{ "repository" => other, "status" => "clean", "url" => "git@x:rws/docs", "ahead" => "0", "space" => "rws",
               "path" => "docs", "dir" => "/home/me/spaces/rws/docs" }]
  end

  # what dsm count answers for the two stores now
  def counted
    [counts_for(repo, list: fixture("list.json"), questions:, version: version[repo]),
     counts_for(other, list: fixture("list.json").map { it.merge("id" => "rws-#{it["id"]}") }, version: version[other])
       .merge("store" => "rws")]
  end

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => stores,
      "wsm.repo.list" => repos,
      "wsm.space.list" => [],
      ["dsm.item.list", { "repo" => repo }] => fixture("list.json"),
      ["dsm.item.list", { "repo" => other }] => fixture("list.json"),
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def plugin = ui.opts[:plugins]["items"]

  # what dsm count answers (a test sets it to a failure)
  attr_writer :counts

  def counts = @counts || counted

  # the params of each read of a method
  def asked(name) = reads.filter_map { |method, params| [method, params] if method == name }

  def lists = asked("dsm.item.list")

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      next counts if method == "dsm.count"

      fixtures.fetch(params.empty? ? method : [method, params]) do
        fixtures.fetch([method, params.except("up")]) { { "exit" => 1, "error" => "no fixture: #{method} #{params}" } }
      end
    end
    DsmUi::Lists.forget
  end
end

# the rail and Home
class DsmCountsTest < DsmCountsBase
  test "counts every store in one call: the rail's three counts and Home's lists" do
    get "/admin/items"

    assert_predicate(last_response, :ok?)
    assert_includes(reads, ["dsm.count", { "repo" => [repo, other], "limit" => DsmUi::Counts::LIMIT.to_s }])
    assert_equal(1, reads.count { |method, _| method == "dsm.count" })
    # three waiting in each store, two open questions in the first
    assert_match(%r{aria-label="6 waiting on you">6</span>}, body)

    get "/admin"
    assert_has(body, "anfs-dj40", "rws-anfs-dj40", "Questions for you", "anfs-skck Q1: Ship it behind a flag?")
    assert_equal(1, reads.count { |method, _| method == "dsm.count" })
  end

  test "reads no store's whole list for them: not the lists, the questions nor the register" do
    get "/admin"

    assert_empty(reads.map(&:first) & %w[dsm.question dsm.notice.list dsm.list])
  end

  test "reads every store's list for Admin's page, each once, and every store's register" do
    get "/admin/items"

    assert_equal([["dsm.item.list", { "repo" => repo, "up" => true }],
                  ["dsm.item.list", { "repo" => other, "up" => true }]], lists)
    get "/admin/register"
    assert_equal([["dsm.notice.list", { "repo" => repo }], ["dsm.notice.list", { "repo" => other }]],
                 asked("dsm.notice.list"))
  end

  test "gives Home the first lines of each list and counts them all" do
    self.counts = counted.each { it["waiting"]["count"] = 40 }

    get "/admin"

    assert_has(body, "anfs-dj40", ">77 more</span>", 'href="/admin/items/waiting"')
    assert_match(%r{aria-label="80 waiting on you">80</span>}, body)
  end

  test "shows no count when counting failed (an older dsm), and the pages still work" do
    self.counts = { "exit" => 1, "error" => "dsm has no command 'counts'" }

    get "/admin/items"
    assert_predicate(last_response, :ok?)
    refute_has(body, "waiting on you")

    get "/admin"
    assert_predicate(last_response, :ok?)
    refute_has(body, "Questions for you", "anfs-dj40")
  end
end

# a store's list read again only when its version moved
class DsmListVersionTest < DsmCountsBase
  test "serves the list again while the store's version is the same, and reads it when it moved" do
    get "/admin/items"
    assert_equal(1, lists.count { |_, params| params["repo"] == repo })

    plugin.changed!
    get "/admin/items"
    assert_equal(1, lists.count { |_, params| params["repo"] == repo }, "the same version: not read again")

    version[repo] = "v2"
    plugin.changed!
    get "/admin/items"
    assert_equal(2, lists.count { |_, params| params["repo"] == repo }, "a new version: read again")

    get "/admin/items/board"
    assert_equal(2, lists.count { |_, params| params["repo"] == repo })
  end

  test "reads a store with stores above it as the ui's read keeps it, not by version" do
    fixtures["dsm.store.list"] = stores.map { it.merge("above" => ["x"]) }

    get "/admin/items"
    plugin.changed!
    get "/admin/items"

    assert_equal(2, lists.count { |_, params| params["repo"] == repo })
  end
end
