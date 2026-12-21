# frozen_string_literal: true

# Questions beside an item (anfs-nvjor): the answer panel on the item's page, its POST as dsm
# answer, the inbox (/items/questions), the rail's count and Home's lines. The reads are dsm's
# real --json (test/fixtures/questions-anfs-skck.json, recorded from dsm questions, its item
# renamed to anfs-skck). Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

# the Items plugin's questions: what every test below shares
class DsmQuestionsBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def questions = (@questions ||= fixture("questions-anfs-skck.json"))

  def fixtures
    @fixtures ||= {
      %w[dsm store list] => fixture("store-list.json"),
      %w[wsm repo list] => fixture("wsm-repo-list.json"),
      ["dsm", "list", "--repo", repo] => fixture("list.json"),
      ["dsm", "show", "anfs-skck", "--repo", repo] => fixture("show-anfs-skck.json"),
      ["dsm", "questions", "anfs-skck", "--repo", repo] => questions,
      ["dsm", "questions", "--repo", repo] => questions,
      %w[anfs inbox ls] => []
    }
  end

  def body = last_response.body

  def panel = body[%r{<section id="qa".*?</section>}m]

  def question(id) = panel[%r{<article id="qa-#{id}".*?</article>}m]

  def setup
    super
    plugin_app(dir) do |argv|
      fixtures.fetch(argv) { { "exit" => 1, "error" => "no fixture for #{argv.join(" ")}" } }
    end
  end
end

# the Items plugin's questions: the answer panel, beside the document
class DsmAnswerPanelTest < DsmQuestionsBase
  test "draws a form per question, each its type's field, with what is answered and by whom" do
    get "/items/anfs-skck"

    assert_predicate(last_response, :ok?)
    assert_has(panel, "Questions", "2 of 4 open")
    assert_has(question("Q1"), 'type="hidden" name="value" value="false"',
               'type="checkbox" name="value" value="true"',
               'name="q" value="Q1"', 'name="repo" value="anfs-dev/docs"',
               'action="/items/anfs-skck/answers"', 'value="discuss"', "Asked by agent-code")
    assert_match(%r{<option value="files" selected>files</option>}, question("Q2"))
    assert_has(question("Q2"), "Answered by human:tester", "for now")
    assert_match(/name="value\[\]" value="mac" checked/, question("Q3"))
    assert_match(/name="value\[\]" value="linux" class/, question("Q3"))
    assert_has(question("Q4"), '<textarea name="value"', "<strong>Markdown</strong>")
    # beside the document: the side column, before the properties
    assert_operator body.index('id="qa"'), :<, body.index('aria-label="Properties"')
    assert_operator body.index('id="qa"'), :>, body.index("items-section")
  end

  test "reads only, for a viewer who may not act" do
    ui.opts[:local_only] = false
    get "/items/anfs-skck", {}, { "REMOTE_ADDR" => "192.168.1.20" }

    assert_has(panel, "Read-only here.", "files", "mac, pq")
    refute_has(panel, "<form")
  end

  test "draws no panel for an item with no questions" do
    fixtures[["dsm", "questions", "anfs-skck", "--repo", repo]] = []
    get "/items/anfs-skck"

    refute_has(body, 'id="qa"', "could not be read")
  end

  test "says in a quiet line when they could not be read (an older dsm)" do
    fixtures[["dsm", "questions", "anfs-skck", "--repo", repo]] = { "exit" => 1, "error" => "refused" }
    get "/items/anfs-skck"

    assert_has(body, "Its questions could not be read")
    refute_has(body, 'id="qa"')
  end
end

# the Items plugin's questions: POST /items/:id/answers, only as a job running dsm answer
class DsmAnswersTest < DsmQuestionsBase
  def answer(params) = write("/items/anfs-skck/answers", { repo:, **params }, method: :post)

  def argv = plugin_jobs.started.last[:argv]

  test "answers a bool, a select, a multi (none: -) and a text, the value after --, the note" do
    answer(q: "Q1", act: "answer", value: "true", note: "")
    assert_predicate(last_response, :ok?)
    assert_equal(["dsm", "answer", "anfs-skck", "Q1", "--repo", repo, "--note", "-", "--", "true"], argv)
    assert_equal({ subject: "anfs-skck", verb: "answer" }, plugin_jobs.started.last.slice(:subject, :verb))

    answer(q: "Q2", act: "answer", value: "sqlite", note: " later ")
    assert_equal(["dsm", "answer", "anfs-skck", "Q2", "--repo", repo, "--note", "later", "--", "sqlite"], argv)

    answer(q: "Q3", act: "answer", value: %w[mac linux])
    assert_equal(["dsm", "answer", "anfs-skck", "Q3", "--repo", repo, "--", "mac,linux"], argv)
    answer(q: "Q3", act: "answer")
    assert_equal(["dsm", "answer", "anfs-skck", "Q3", "--repo", repo, "--", "-"], argv)

    answer(q: "Q4", act: "answer", value: "-x\nand more", note: "n")
    assert_equal(["--", "-x\nand more"], argv.last(2))
  end

  test "sends one back to discuss, with its note; a blank text with a note is the note alone" do
    answer(q: "Q4", act: "discuss", value: "", note: "talk first")
    assert_equal(["dsm", "answer", "anfs-skck", "Q4", "--repo", repo, "--note", "talk first", "--discuss"], argv)

    answer(q: "Q4", act: "answer", value: " ", note: "just a note")
    assert_equal(["dsm", "answer", "anfs-skck", "Q4", "--repo", repo, "--note", "just a note"], argv)
  end

  test "refuses (422) a question that is no Q<n>, another act, a project it does not know, nothing to say" do
    [{ q: "Q1;x", act: "answer", value: "true" }, { q: "Q1", act: "withdraw" },
     { q: "Q1", act: "answer", value: "true", repo: "other/docs" },
     { q: "Q4", act: "answer", value: "" }].each do |params|
      answer(params)
      assert_equal(422, last_response.status, params.inspect)
    end
    assert_empty(plugin_jobs.started)
  end
end

# the Items plugin's questions: the inbox, /items/questions
class DsmQuestionsInboxTest < DsmQuestionsBase
  # each row's question: its link, the item's page (with its project) at its form
  def rows = body.scan(%r{<a href="/items/anfs-skck\?repo=anfs-dev/docs#qa-(Q\d)" class="font-medium">}).flatten

  test "lists the open questions, the oldest first, each linking to its form; the count and the facets" do
    get "/items/questions"

    assert_predicate(last_response, :ok?)
    assert_equal(%w[Q1 Q4], rows)
    assert_has(body, "2 of 4 questions", 'id="question-filters"', "Ship it behind a flag?")
    assert_match(/name="state" value="open" checked|name="state" value="open"[^>]*>/, body)
    assert_has(body, 'aria-current="page"') # its tab
  end

  test "shows the answered ones when the state filter asks, and filters by type" do
    get "/items/questions?state=answered"
    assert_equal(%w[Q2 Q3], rows)

    get "/items/questions?type=bool"
    assert_equal(%w[Q1], rows)
    assert_has(body, "Clear the filters")
  end

  test "sorts by a header" do
    get "/items/questions?sort=prompt&dir=desc"
    assert_equal(%w[Q1 Q4], rows)
    get "/items/questions?sort=prompt&dir=asc"
    assert_equal(%w[Q4 Q1], rows)
  end

  test "is in the rail under Items, with the open count, and on Home" do
    get "/items/questions"
    rail = body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_match(%r{href="/items/questions"[^>]*>.*?Questions.*?2}m, rail)

    get "/"
    assert_has(body, "Questions for you", "anfs-skck Q1: Ship it behind a flag?",
               'href="/items/anfs-skck?repo=anfs-dev/docs#qa-Q1"')
  end
end
