# frozen_string_literal: true

# The rail's counts and Home's lists from one dsm count call, and a page reading only the store
# it is about (anfs-tfja3): the questions and the notices (what waits on the person, the items, is
# wim count's: wim's plugin's). The reads are the fixtures' (test/fixtures, dsm's and wsm's real
# --json), the counts' answer made from them (counts_support.rb); a second store is the first's,
# renamed.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "counts_support"

# two stores, and what each reads
class DsmCountsBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = "anfs-dev/docs"

  def other = "rws/docs"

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
    [counts_for(repo, questions:), counts_for(other, questions:, version: "w1").merge("store" => "rws")]
  end

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => stores,
      DsmUi::WSM_REPOS => repos,
      DsmUi::WSM_SPACES => [],
      ["dsm.notice.list", { "store" => repo }] => [],
      ["dsm.notice.list", { "store" => other }] => []
    }
  end

  def body = last_response.body

  # what dsm count answers (a test sets it to a failure)
  attr_writer :counts

  def counts = @counts || counted

  # the params of each read of a method
  def asked(name) = reads.filter_map { |method, params| [method, params] if method == name }

  def setup
    super
    plugin_app(dir) do |method, params|
      reads << [method, params]
      next counts if method == "dsm.count"

      fixtures.fetch(params.empty? ? method : [method, params]) do
        fixtures.fetch([method, params.except("up")]) { { "exit" => 1, "error" => "no fixture: #{method} #{params}" } }
      end
    end
  end
end

# the rail and Home
class DsmCountsTest < DsmCountsBase
  test "counts every store in one call: the rail's two counts and Home's lists" do
    get "/admin/questions"

    assert_predicate(last_response, :ok?)
    # every read of it is the one call for every store (anfsd keeps it by the stores' versions: the
    # ui never does, Anfs::KeptByVersion)
    counted = [{ "store" => [repo, other], "limit" => DsmUi::Counts::LIMIT.to_s }]
    assert_equal(counted, reads.filter_map { |method, params| params if method == "dsm.count" }.uniq)
    # two open questions in each store
    assert_match(%r{href="/admin/questions"[^>]*>.*?Questions.*?aria-label="4 waiting on you">4</span>}m, body)

    get "/admin"
    assert_has(body, "Questions for you", "anfs-skck Q1: Ship it behind a flag?")
    assert_equal(counted, reads.filter_map { |method, params| params if method == "dsm.count" }.uniq)
  end

  test "reads no store's whole list for them: not the questions nor the register" do
    get "/admin"

    assert_empty(reads.map(&:first) & %w[dsm.question.list dsm.notice.list])
  end

  test "reads every store's register for Admin's page" do
    get "/admin/register"

    assert_equal([["dsm.notice.list", { "store" => repo }], ["dsm.notice.list", { "store" => other }]],
                 asked("dsm.notice.list"))
  end

  test "gives Home the first lines of each list and counts them all" do
    self.counts = counted.each { it["questions"]["count"] = 40 }

    get "/admin"

    assert_has(body, "anfs-skck Q1", ">77 more</span>", 'href="/admin/questions"')
  end

  test "shows no count when counting failed (an older dsm), and the pages still work" do
    self.counts = { "exit" => 1, "error" => "dsm has no command 'count'" }

    get "/admin/questions"
    assert_predicate(last_response, :ok?)
    refute_has(body, "waiting on you")

    get "/admin"
    assert_predicate(last_response, :ok?)
    refute_has(body, "Questions for you")
  end
end
