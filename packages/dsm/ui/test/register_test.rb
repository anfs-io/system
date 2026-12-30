# frozen_string_literal: true

# The register (anfs-zil8n): the Register page (dsm notice list, a list page of the shared
# parts), a notice's page (dsm notice show: RACI, what names it, the answer panel for the
# responses), its POST as dsm notice respond, the rail's count and Home's lines. The reads are
# dsm's real --json (test/fixtures/notices.json, notice-show*.json, recorded from a temp tree:
# org/marketing posted v1 to org/tech Informed, v2 superseding it with org/tech Responsible and
# org/product Consulted, and a proposal Consulting org/tech; read as org/tech's store).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"
require_relative "counts_support"

# the docs store plugin's register: what every test below shares
class DsmRegisterBase < PluginTest
  include CountsSupport

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def repo = (@repo ||= "anfs-dev/docs")

  def notices = (@notices ||= fixture("notices.json"))

  def v1 = (@v1 ||= notices[0]["id"])

  def v2 = (@v2 ||= notices[1]["id"])

  def proposal = (@proposal ||= notices[2]["id"])

  # dsm count' rows have a date, as notice list's
  def owed_notices = notices.map { it.merge("date" => it["posted_at"][0, 10]) }

  def fixtures
    @fixtures ||= {
      "dsm.store.list" => fixture("store-list.json"),
      DsmUi::WSM_REPOS => fixture("wsm-repo-list.json"),
      DsmUi::WSM_SPACES => [],
      ["dsm.notice.list", { "store" => repo }] => notices,
      ["dsm.notice.show", { "id" => v2, "store" => repo }] => fixture("notice-show.json"),
      ["dsm.notice.show", { "id" => proposal, "store" => repo }] => fixture("notice-show-proposed.json"),
      counts_key(repo) => [counts_for(repo, notices: owed_notices)],
      ["agm.message.list", { "to" => "person" }] => []
    }
  end

  def body = last_response.body

  def rows = body.scan(/<tr class="register-row[^"]*" data-id="([^"]+)"/).flatten

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

class DsmRegisterRailTest < DsmRegisterBase
  test "is in the rail under Work, with what is owed, and on Home" do
    get "/admin/register"
    rail = body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_match(%r{href="/admin/register"[^>]*>.*?Register.*?1}m, rail)

    get "/admin"
    assert_has(body, "Notices for you", "#{proposal} Colour palette (org/tech: consulted)",
               %(href="/admin/register/#{proposal}"))
  end
end

# the docs store plugin's register: the Register page, /admin/register
class DsmRegisterPageTest < DsmRegisterBase
  test "lists every notice, the newest first, with the count, the facets and the store's space" do
    get "/admin/register"

    assert_predicate(last_response, :ok?)
    assert_equal([proposal, v2, v1], rows)
    assert_has(body, "Register", "3 notices", 'id="notice-filters"', "Brand guideline v2", "Colour palette")
    assert_has(body, "Posted by", "My role", "org/marketing")
    assert_has(body, "Responsible", "Consulted", "Informed")
    assert_has(body, %(href="/admin/register/#{v2}"))
    refute_has(body, "could not be read")
  end

  test "filters by state and by my role, with Clear; sorts by a header" do
    get "/admin/register?state=final"
    assert_equal([v2], rows)
    assert_has(body, "Clear the filters")

    get "/admin/register?role=consulted"
    assert_equal([proposal], rows)

    get "/admin/register?sort=title&dir=asc"
    assert_equal([v1, v2, proposal], rows)
  end

  test "says so when nothing is posted" do
    fixtures[["dsm.notice.list", { "store" => repo }]] = []
    get "/admin/register"
    assert_predicate(last_response, :ok?)
    assert_has(body, "Nothing is posted in the register yet.")
  end

  test "says so when the register could not be read (an older dsm)" do
    fixtures[["dsm.notice.list", { "store" => repo }]] = { "exit" => 1, "error" => "unknown command" }
    get "/admin/register"
    assert_predicate(last_response, :ok?)
    assert_has(body, "unknown command")
  end
end

# the docs store plugin's register: a notice, /admin/register/:id
class DsmNoticeTest < DsmRegisterBase
  def raci = body[%r{<section class="items-section register-raci">.*?</section>}m]

  def panel = body[%r{<section id="qa".*?</section>}m]

  test "shows what it says, each addressed space's status, what acts on it, and what names it" do
    get "/admin/register/#{v2}"

    assert_predicate(last_response, :ok?)
    assert_has(body, "Brand guideline v2", "<strong>new logo</strong>", "m1m2m3m4m5:mkt-br4n")
    assert_match(%r{data-space="org/tech" data-role="responsible".*?acting.*?tech-a1a1}m, raci)
    assert_match(%r{data-space="org/product" data-role="consulted".*?commented.*?Fine by us}m, raci)
    assert_has(raci, "Accountable")
    assert_has(body, "Named by", "Apply the brand", "Supersedes", v1)
    assert_has(body, "org/tech: Responsible")
  end

  test "reads no notice for a segment the store's rules say is no id (dsm's grammar, the SDK's Store)" do
    short = v2.sub(/-[0-9a-z]+\z/, "-b4")
    get "/admin/register/#{short}"
    assert_equal(404, last_response.status)
    refute_has(body, "Brand guideline v2")
    get "/admin/register/#{v2}"
    assert_has(body, "Brand guideline v2")
  end

  test "draws the answer panel for the responses, posting to the notice's responses" do
    get "/admin/register/#{proposal}"

    assert_has(panel, "Responses", %(action="/admin/register/#{proposal}/responses"),
               'name="q" value="Q1"')
    refute_has(panel, 'name="repo"')
  end

  test "reads only for a viewer who may not act" do
    ui.opts[:local_only] = false
    get "/admin/register/#{proposal}", {}, { "REMOTE_ADDR" => "192.168.1.20" }

    assert_has(panel, "Read-only here.")
    refute_has(panel, "<form")
  end
end

# the docs store plugin's register: POST /admin/register/:id/responses, only as a job running dsm.notice.respond
class DsmResponsesTest < DsmRegisterBase
  def respond(params) = write("/admin/register/#{proposal}/responses", { repo:, **params }, method: :post)

  def params = plugin_jobs.started.last[:request].params

  test "acknowledges, comments, and sends one to discuss" do
    respond(q: "Q1", act: "answer", value: "true", note: "")
    assert_predicate(last_response, :ok?)
    assert_equal(Anfs::Request.of("dsm.notice.respond", id: proposal, store: repo, question: "Q1", ack: "yes", comment: "-"),
                 plugin_jobs.started.last[:request])
    assert_equal({ subject: proposal, verb: "respond" }, plugin_jobs.started.last.slice(:subject, :verb))

    respond(q: "Q1", act: "answer", value: "false", note: " not yet ")
    assert_equal({ "ack" => "no", "comment" => "not yet" }, params.slice("ack", "comment"))

    respond(q: "Q1", act: "discuss", note: "talk first")
    assert_equal({ "comment" => "talk first", "discuss" => true }, params.slice("comment", "discuss"))
  end

  test "refuses (422) a question that is no Q<n>, another act" do
    [{ q: "Q1;x", act: "answer", value: "true" }, { q: "Q1", act: "withdraw" }].each do |params|
      respond(params)
      assert_equal(422, last_response.status, params.inspect)
    end
    assert_empty(plugin_jobs.started)
  end
end
