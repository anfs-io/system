# frozen_string_literal: true

# Questions beside an item (anfs-nvjor): the answer panel on the item's page, its POST as dsm
# answer (dsm.record.answer: the questions are dsm's records, called through anfs rpc). The reads
# are dsm's real --json (test/fixtures/questions-anfs-skck.json, recorded from dsm question list,
# its item renamed to anfs-skck); the inbox of every store's is dsm's plugin's (its
# questions_test.rb). Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "store_engine"
require_relative "counts_support"

# the Items plugin's questions: what every test below shares
class WimQuestionsBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def questions = (@questions ||= fixture("questions-anfs-skck.json"))

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      WimUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      WimUi::WSM_SPACES => [],
      ["wim.item.list", { "store" => repo }] => fixture("list.json"),
      ["wim.item.show", { "ref" => "anfs-skck", "store" => repo }] => fixture("show-anfs-skck.json"),
      ["dsm.question.list", { "id" => "anfs-skck", "store" => repo }] => questions,
      counts_key(repo) => [counts_for(repo, list: fixture("list.json"))],
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def panel = body[%r{<section id="qa".*?</section>}m]

  def question(id) = panel[%r{<article id="qa-#{id}".*?</article>}m]

  def setup
    super
    plugin_app(dir) do |method, params|
      # the models' reads (the list, an item's page) from the same fixtures (StoreEngine)
      engine = StoreEngine.answer(method, params, fixtures, item_type: fixture("item-type.json"))
      next engine unless engine.nil?

      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

# the Items plugin's questions: the answer panel, beside the document
class WimAnswerPanelTest < WimQuestionsBase
  test "draws a form per question, each its type's field, with what is answered and by whom" do
    get "/admin/items/anfs-skck"

    assert_predicate(last_response, :ok?)
    assert_has(panel, "Questions", "2 of 4 open")
    assert_has(question("Q1"), 'type="hidden" name="value" value="false"',
               'type="checkbox" name="value" value="true"',
               'name="q" value="Q1"',
               'action="/admin/items/anfs-skck/answers"', 'value="discuss"', "Asked by agent-code")
    assert_match(%r{<option value="files" selected>files</option>}, question("Q2"))
    assert_has(question("Q2"), "Answered by human:tester", "for now")
    assert_match(/name="value\[\]" value="mac" checked/, question("Q3"))
    assert_match(/name="value\[\]" value="linux" class/, question("Q3"))
    assert_has(question("Q4"), '<textarea name="value"', "<strong>Markdown</strong>")
    # beside the document: the side column, before the properties
    assert_operator body.index('id="qa"'), :<, body.index('aria-label="Properties"')
    assert_operator body.index('id="qa"'), :>, body.index("items-section")
  end

  test "puts the item and its questions in two panes, each scrolling on its own (anfs-0326r)" do
    get "/admin/items/anfs-skck"

    article = body[/<article class="items-item pane-layout [^"]*"/]
    refute_nil article, "the item is the ui-kit's .pane-layout"
    main = body.index('class="items-main')
    side = body.index('class="items-side')
    # the layout's two children: the item (heading, ask, body), then the side panel (questions, properties)
    assert_operator body.index("items-item-head"), :>, main
    assert_operator body.index("items-section"), :<, side
    assert_operator body.index('id="qa"'), :>, side
    refute_has(body[side..], "lg:sticky")
  end

  test "reads only, for a viewer who may not act" do
    ui.opts[:local_only] = false
    get "/admin/items/anfs-skck", {}, { "REMOTE_ADDR" => "192.168.1.20" }

    assert_has(panel, "Read-only here.", "files", "mac, pq")
    refute_has(panel, "<form")
  end

  test "draws no panel for an item with no questions" do
    fixtures[["dsm.question.list", { "id" => "anfs-skck", "store" => repo }]] = []
    get "/admin/items/anfs-skck"

    refute_has(body, 'id="qa"', "could not be read")
  end

  test "says in a quiet line when they could not be read (an older dsm)" do
    fixtures[["dsm.question.list", { "id" => "anfs-skck", "store" => repo }]] =
      { "exit" => 1, "error" => "refused" }
    get "/admin/items/anfs-skck"

    assert_has(body, "Its questions could not be read")
    refute_has(body, 'id="qa"')
  end
end

# the Items plugin's questions: POST /admin/items/:id/answers, only as a job running dsm.record.answer
class WimAnswersTest < WimQuestionsBase
  def answer(params) = write("/admin/items/anfs-skck/answers", { repo:, **params }, method: :post)

  def params = plugin_jobs.started.last[:request].params

  def call(question, **rest)
    { "id" => "anfs-skck", "question" => question, "store" => repo, **rest.transform_keys(&:to_s) }
  end

  test "answers a bool, a select, a multi (none: -) and a text, its value, the note" do
    answer(q: "Q1", act: "answer", value: "true", note: "")
    assert_predicate(last_response, :ok?)
    assert_equal("dsm.record.answer", plugin_jobs.started.last[:request].method)
    assert_equal(call("Q1", note: "-", value: "true"), params)
    assert_equal({ subject: "anfs-skck", verb: "answer" }, plugin_jobs.started.last.slice(:subject, :verb))

    answer(q: "Q2", act: "answer", value: "sqlite", note: " later ")
    assert_equal(call("Q2", note: "later", value: "sqlite"), params)

    answer(q: "Q3", act: "answer", value: %w[mac linux])
    assert_equal(call("Q3", value: "mac,linux"), params)
    answer(q: "Q3", act: "answer")
    assert_equal(call("Q3", value: "-"), params)

    answer(q: "Q4", act: "answer", value: "-x\nand more", note: "n")
    assert_equal("-x\nand more", params["value"])
  end

  test "sends one back to discuss, with its note; a blank text with a note is the note alone" do
    answer(q: "Q4", act: "discuss", value: "", note: "talk first")
    assert_equal(call("Q4", note: "talk first", discuss: true), params)

    answer(q: "Q4", act: "answer", value: " ", note: "just a note")
    assert_equal(call("Q4", note: "just a note"), params)
  end

  test "refuses (422) a question that is no Q<n>, another act, nothing to say" do
    [{ q: "Q1;x", act: "answer", value: "true" }, { q: "Q1", act: "withdraw" },
     { q: "Q4", act: "answer", value: "" }].each do |params|
      answer(params)
      assert_equal(422, last_response.status, params.inspect)
    end
    assert_empty(plugin_jobs.started)
  end
end
