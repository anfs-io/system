# frozen_string_literal: true

# The questions asked of the person (anfs-nvjor): the inbox (/admin/questions), the rail's count
# and Home's lines; each opens its item's page (wim's plugin's, where the answer panel is) at its
# form. The reads are dsm's real --json (test/fixtures/questions-anfs-skck.json, recorded from dsm
# question list, its item renamed to anfs-skck). Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "counts_support"

# the docs store plugin's questions: what every test below shares
class DsmQuestionsBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def questions = (@questions ||= fixture("questions-anfs-skck.json"))

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      DsmUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      DsmUi::WSM_SPACES => [],
      ["dsm.question.list", { "store" => repo }] => questions,
      counts_key(repo) => [counts_for(repo, questions:)]
    }
  end

  def body = last_response.body

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

# the docs store plugin's questions: the inbox, /admin/questions
class DsmQuestionsInboxTest < DsmQuestionsBase
  # each row's question: its link, the item's page (with its project) at its form
  def rows = body.scan(%r{<a href="/admin/items/anfs-skck#qa-(Q\d)" class="font-medium">}).flatten

  test "lists the open questions, the oldest first, each linking to its form; the count and the facets" do
    get "/admin/questions"

    assert_predicate(last_response, :ok?)
    assert_equal(%w[Q1 Q4], rows)
    assert_has(body, "2 of 4 questions", 'id="question-filters"', "Ship it behind a flag?")
    assert_match(/name="state" value="open" checked|name="state" value="open"[^>]*>/, body)
    assert_has(body, 'aria-current="page"') # its rail entry
  end

  test "shows the answered ones when the state filter asks, and filters by type" do
    get "/admin/questions?state=answered"
    assert_equal(%w[Q2 Q3], rows)

    get "/admin/questions?type=bool"
    assert_equal(%w[Q1], rows)
    assert_has(body, "Clear the filters")
  end

  test "sorts by a header" do
    get "/admin/questions?sort=prompt&dir=desc"
    assert_equal(%w[Q1 Q4], rows)
    get "/admin/questions?sort=prompt&dir=asc"
    assert_equal(%w[Q4 Q1], rows)
  end

  test "is in the rail under Work, with the open count, and on Home" do
    get "/admin/questions"
    rail = body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_match(%r{href="/admin/questions"[^>]*>.*?Questions.*?2}m, rail)

    get "/admin"
    assert_has(body, "Questions for you", "anfs-skck Q1: Ship it behind a flag?",
               'href="/admin/items/anfs-skck#qa-Q1"')
  end

  test "a Home's line links to its item's page whole, never a bare /items/<id> (a 404)" do
    # the ui places only the plugin's own paths (docs, register, questions): an item's is wim's
    assert_equal "/admin/items/anfs-skck", DsmUi.home_path(nil, nil, "/items/anfs-skck")
    # a store no space names, on an organisation's Home: at the organisation's place
    assert_equal "/anfs/items/anfs-skck", DsmUi.home_path("anfs", nil, "/items/anfs-skck")
  end
end
