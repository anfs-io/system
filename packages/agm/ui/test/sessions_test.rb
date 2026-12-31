# frozen_string_literal: true

# A space's agents for a person with no terminal (rugby, anfs-0pksx): the Agents section on a
# space's page (Launch agent, its dialog's choices from agm harness check, the sessions), a
# session's page (its screen, the message box, Stop, Open in Terminal) and their writes, each a
# job of agm's command. agm's real --json, recorded from agm.bats' stubs (harnesses h1, signed in
# or not, h2 whose command is missing, h3 not installed; two sessions on a stub host and a headless
# one). No agm runs here, and no session starts.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

class AgmSessionsTest < PluginTest
  # The Launch dialog's read: agm harness check for the space (its Remote Control there)
  CHECK = ["agm.harness.check", { "space" => "mine/marketing" }].freeze

  def dir = (@dir ||= File.expand_path("..", __dir__))

  def fixtures
    @fixtures ||= {
      "agm.session.list" => fixture("session-list.json"),
      "agm.harness.list" => fixture("harness-list.json"),
      CHECK => fixture("harness-check.json"),
      "agm.hook.list" => [],
      ["agm.guard.show", { "space" => "mine/marketing" }] => fixture("guard-show-mine-marketing.json"),
      ["agm.session.show", { "session" => "mktid12345-aaaa" }] => fixture("session-show-marketing-1.json"),
      ["agm.session.logs", { "session" => "mktid12345-aaaa", "lines" => 300 }] => "Harness One\n> what next?\n",
      ["agm.session.show", { "session" => "mktid12345-bbbb" }] => fixture("session-show-marketing-2-starting.json"),
      ["agm.session.logs", { "session" => "mktid12345-bbbb", "lines" => 300 }] => "the store did not answer\n",
      ["wsm.space.show", { "space" => "mine/marketing" }] => fixture("wsm-show-mine-marketing.json")
    }
  end

  def body = last_response.body

  def section = body[%r{<section [^>]*data-plugin-section="agents".*?</section>}m]

  def organizations!(*names)
    orgs = names.map do |name|
      { "organization" => name, "origin" => nil, "resolve" => "auto", "priority" => 1, "layer" => "machine",
        "ui" => true, "sources" => [] }
    end
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
  end

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
    organizations!("mine")
  end

  def frame(path, id)
    header "Turbo-Frame", id
    get path
  ensure
    header "Turbo-Frame", nil
  end

  def started = plugin_jobs.started.map { [it[:verb], it[:request].method, it[:request].params] }

  test "a space's page: Agents first, what an agent is, Launch agent and its dialog, the sessions in a frame" do
    get "/admin/spaces/mine/marketing"

    assert_predicate last_response, :ok?
    assert_equal "agents", body.scan(/data-plugin-section="([^"]+)"/).flatten.first
    assert_has section, "An agent is an AI assistant", ">Launch agent<", "<dialog", "Launch an agent",
               'src="/mine/marketing/sessions/new"', 'loading="lazy"', 'id="agm-sessions"',
               'src="/mine/marketing/sessions"', 'id="plugin-flash"'
  end

  test "the dialog: the ready ones to choose, the first chosen; a signed-out one's Sign in; the others' fix" do
    fixtures[CHECK] = fixture("harness-check-ready.json")
    get "/mine/marketing/sessions/new"

    assert_predicate last_response, :ok?
    assert_has body, '<turbo-frame id="agm-launch"', "Choose an agent", 'value="h1"', "checked",
               "Harness One is signed in", 'action="/mine/marketing/sessions"', ">Start<",
               "Not installed on this computer: h3",
               "Ask whoever looks after this computer to run: ppm install -r mine/h2"
    refute_includes body, "Sign in to"

    fixtures[CHECK] = fixture("harness-check.json")
    plugin_app_changed!
    get "/mine/marketing/sessions/new"

    assert_has body, "No agent is ready to start yet", "Harness One is not signed in: sign in, then try again",
               'action="/admin/harnesses/h1/login"', "Sign in to Harness One", "takes you to your browser"
    assert_match(/<button[^>]*disabled[^>]*>Start</, body)
  end

  test "the dialog's Remote Control: a box for a harness that declares it, ticked when agm turns it on" do
    fixtures[CHECK] = fixture("harness-check-ready.json")
    get "/mine/marketing/sessions/new"

    box = body[%r{<div class="agm-remote-control.*?</div>}m]

    assert box, body
    assert_has box, 'data-harness="h1"', 'type="checkbox"', 'name="remote_control[]"', 'value="h1"',
               'form="agm-launch-form"', "checked", "Remote Control (use it from your phone)",
               "answer it in the message box.", "It is called mine-marketing there.",
               'aria-describedby="agm-remote-control-h1-help"'
    assert_equal 1, body.scan("agm-remote-control ").size

    # not the coordinator's session (another holds it): the box, not ticked
    rows = fixture("harness-check-ready.json")
    rows[0]["remote_control_default"] = false
    fixtures[CHECK] = rows
    plugin_app_changed!
    get "/mine/marketing/sessions/new"
    box = body[%r{<div class="agm-remote-control.*?</div>}m]

    refute_includes box, "checked"

    # a harness that declares none: no box
    rows[0]["remote_control"] = false
    plugin_app_changed!
    get "/mine/marketing/sessions/new"

    refute_includes body, "agm-remote-control"
    assert_has body, 'value="h1"', ">Start<"
  end

  # (the SDK's typed agm.session.show carries remote_control and its name: anfs-ts6zw, rugby-remote)
  test "a session's page says Remote Control is on, and its name" do
    key = ["agm.session.show", { "session" => "mktid12345-aaaa" }]
    fixtures[key] = fixtures[key].merge("remote_control" => true, "remote_control_name" => "mine-marketing")
    get "/mine/marketing/sessions/mktid12345-aaaa"

    assert_predicate last_response, :ok?
    assert_has body, "Remote Control is on: open it from your phone or the web as", "<strong>mine-marketing</strong>"
  end

  test "a session's page with Remote Control off says nothing of it" do
    get "/mine/marketing/sessions/mktid12345-aaaa"

    assert_predicate last_response, :ok?
    assert_has body, "Agent 1"
    refute_includes body, "Remote Control is on"
  end

  test "a space's sessions: its own and those under it, by number, harness, status in plain words; no headless" do
    frame "/mine/marketing/sessions", "agm-sessions"

    assert_predicate last_response, :ok?
    assert_equal %w[mktid12345-aaaa h1:aaaa1111], body.scan(/data-session="([^"]+)"/).flatten
    assert_has body, '<turbo-frame id="agm-sessions"', ">Agent 1<", "Harness One", "Waiting for you",
               'href="/mine/marketing/sessions/mktid12345-aaaa"', "started 4m ago"
    frame "/mine/sessions", "agm-sessions"

    assert_equal %w[mktid12345-aaaa acmeid1234-bbbb h1:aaaa1111], body.scan(/data-session="([^"]+)"/).flatten
    assert_has body, "Working"
    fixtures["agm.session.list"] = []
    plugin_app_changed!
    frame "/mine/marketing/sessions", "agm-sessions"

    assert_has body, "No agents are running here yet. Launch one to get started."
  end

  test "a space's sessions: one started in a terminal (its coordinator), never linked, said where it is joined" do
    frame "/mine/marketing/sessions", "agm-sessions"

    item = body[%r{<li [^>]*data-session="h1:aaaa1111".*?</li>}m]

    assert item, body
    assert_has item, 'data-host="terminal"', ">Agent started in a terminal<", "Harness One", ">Running<",
               "started 10m ago", "coordinator", "talk to it there", 'title="h1:aaaa1111"'
    refute_includes item, "href="
    refute_includes body, "No agents are running here yet"
  end

  test "Agents: every session on this host (Admin's), each linked to its space's page" do
    get "/admin/sessions"

    assert_predicate last_response, :ok?
    assert_has body, "Every agent on this computer", 'href="/mine/marketing/sessions/mktid12345-aaaa"',
               'href="/mine/sessions/acmeid1234-bbbb"'
  end

  test "a session's page: its agent, Open in Terminal, Stop (confirmed), the screen's frame, the message box" do
    get "/mine/marketing/sessions/mktid12345-aaaa"

    assert_predicate last_response, :ok?
    assert_has body, "Agent 1 · Harness One", "Working in mine/marketing", ">Open in Terminal<",
               'action="/mine/marketing/sessions/mktid12345-aaaa/terminal"', 'method="delete"', "Stop this agent?",
               'src="/mine/marketing/sessions/mktid12345-aaaa/screen"', 'name="text"', ">Send<", 'id="plugin-flash"'
  end

  test "its screen: the status now in plain words, then what the agent shows" do
    frame "/mine/marketing/sessions/mktid12345-aaaa/screen", "agm-screen"

    assert_predicate last_response, :ok?
    assert_has body, '<turbo-frame id="agm-screen"', "Waiting for you", "waiting for you: send it a message",
               "&gt; what next?"
  end

  test "its screen while its harness has not started: Starting, what its screen says below" do
    frame "/mine/marketing/sessions/mktid12345-bbbb/screen", "agm-screen"

    assert_predicate last_response, :ok?
    assert_has body, ">Starting<", "Its h1 has not started yet.", "the store did not answer"
    refute_includes body, "Waiting for you"
  end

  test "starting's hint: why, when agm session show gives it" do
    session = AgmUi::Session.new(session: "mine/marketing/2", name: "mktid12345-bbbb", space: "mine/marketing",
                                 harness: "h1", host: "sh1", coordinator: "no", status: "starting", age: nil,
                                 since: nil, model: nil, remote_control: false, remote_control_name: nil,
                                 harness_running: false, why: "the secrets store did not answer within 10s")
    html = Views::Sessions::Screen.new(result: Anfs::Result.new(rows: "", error: nil, exit_code: 0),
                                       session:).call

    assert_includes html, "Its h1 has not started yet. Its screen says: the secrets store did not answer"
  end

  test "a session that ended, or another space's: not running any more (404)" do
    get "/mine/marketing/sessions/gone1234-zzzz"

    assert_equal 404, last_response.status
    assert_has body, "This agent is not running any more."
    get "/mine/sessions/mktid12345-aaaa"

    assert_equal 404, last_response.status
  end

  test "the writes: Start, a message (typed), Open in Terminal, Stop, Sign in, each agm's command as a job" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions", { "harness" => "h1" }, method: :post, token: token
    write "/mine/marketing/sessions", { "harness" => "h1", "remote_control" => ["h1"] }, method: :post, token: token
    write "/mine/marketing/sessions/mktid12345-aaaa/messages", { "text" => "  read the brief  " }, method: :post,
                                                                                                   token: token
    write "/mine/marketing/sessions/mktid12345-aaaa/terminal", {}, method: :post, token: token
    write "/mine/marketing/sessions/mktid12345-aaaa", {}, method: :delete, token: token
    write "/admin/harnesses/h1/login", {}, method: :post, token: token

    assert_equal [
      ["launch", "agm.session.create",
       { "harness" => "h1", "space" => "mine/marketing", "shell" => true, "no_remote_control" => true, "yes" => true }],
      ["launch", "agm.session.create",
       { "harness" => "h1", "space" => "mine/marketing", "shell" => true, "remote_control" => true, "yes" => true }],
      ["send", "agm.session.send", { "to" => "mktid12345-aaaa", "text" => ["read the brief"], "typed" => true,
                                     "yes" => true }],
      ["open", "agm.session.open", { "session" => "mktid12345-aaaa", "yes" => true }],
      ["stop", "agm.session.remove", { "session" => "mktid12345-aaaa", "yes" => true }],
      ["login", "agm.harness.login", { "harness" => "h1", "yes" => true }]
    ], started
  end

  test "Start keeps the dialog: its answer puts the Start under way in the dialog's frame (anfs-iwhln)" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions", { "harness" => "h1" }, method: :post, token: token

    assert_predicate last_response, :ok?
    assert_includes last_response.headers["content-type"], "turbo-stream"
    assert_has body, '<turbo-stream action="replace" target="agm-launch">', '<turbo-frame id="agm-launch"',
               'data-choices="/mine/marketing/sessions/new"', '<turbo-frame id="agm-starting"',
               'src="/mine/marketing/sessions/new/feed"', "Starting h1…", 'data-launch-state="running"'
  end

  test "its progress: starting, read again; then the session's page; or why it did not start" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions", { "harness" => "h1" }, method: :post, token: token
    job = plugin_jobs["feed"]
    job.output << "checking h1"
    frame("/mine/marketing/sessions/new/feed", "agm-starting")

    assert_predicate last_response, :ok?
    assert_has body, '<turbo-frame id="agm-starting"', "Starting Harness One…", "checking h1",
               'data-controller="harnesses--launching"', 'data-harnesses--launching-every-value="1"'

    job.status = "ok"
    job.output << "  mine/marketing/1  started  h1 on sh1, as mktid12345-aaaa"
    frame("/mine/marketing/sessions/new/feed", "agm-starting")

    assert_has body, "Agent 1 started: opening its page…",
               'data-harnesses--launching-url-value="/mine/marketing/sessions/mktid12345-aaaa"'
    refute_has body, "harnesses--launching-every-value"

    job.status = "failed"
    job.output.replace(["agm: no harness h1 is installed", "next: agm harness ls"])
    frame("/mine/marketing/sessions/new/feed", "agm-starting")

    assert_has body, "Harness One did not start", "agm: no harness h1 is installed", "next: agm harness ls",
               ">Try again<", 'href="/mine/marketing/sessions/new"', 'data-turbo-frame="agm-launch"',
               'href="/commands/feed"', 'data-launch-state="ended"'
    refute_has body, "harnesses--launching"
  end

  test "a Start that worked whose session the list does not show yet says it started, with Close" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions", { "harness" => "h1" }, method: :post, token: token
    plugin_jobs["feed"].status = "ok"
    plugin_jobs["feed"].output << "  mine/marketing/3  started  h1 on sh1, as mktid12345-zzzz"
    frame("/mine/marketing/sessions/new/feed", "agm-starting")

    assert_has body, "Started. It shows in this space&#39;s agents in a moment.", "harnesses--launch#close"
  end

  test "a Start's progress is its space's: another space's, or no such job, is not found" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions", { "harness" => "h1" }, method: :post, token: token
    get "/mine/sessions/new/feed"

    assert_equal 404, last_response.status
    get "/mine/marketing/sessions/new/nope"

    assert_equal 404, last_response.status
  end

  test "a write it refuses: an empty message, a harness no path could carry (422); from elsewhere (403)" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions/mktid12345-aaaa/messages", { "text" => "   " }, method: :post, token: token

    assert_equal 422, last_response.status
    write "/mine/marketing/sessions", { "harness" => "../x" }, method: :post, token: token

    assert_equal 422, last_response.status
    custom_request("POST", "/mine/marketing/sessions", { "harness" => "h1" },
                   { "HTTP_ORIGIN" => "http://evil.example", "HTTP_X_CSRF_TOKEN" => token })

    assert_equal 403, last_response.status
    assert_empty plugin_jobs.started
  end

  test "a refused Start says why, for the dialog to show above its buttons (anfs-iwhln)" do
    token = csrf_token("/mine/marketing/sessions/mktid12345-aaaa")
    write "/mine/marketing/sessions", { "harness" => "../x" }, method: :post, token: token

    assert_equal 422, last_response.status
    assert_equal Anfs::UIKit::REFUSALS[422], body
    write "/mine/marketing/sessions", { "harness" => "h1" }, method: :post, token: "a-token-from-before"

    assert_equal 403, last_response.status
    assert_equal Anfs::UIKit::STALE_PAGE, body
    assert_equal "1", last_response.headers["anfs-reload"]
  end

  private

  # A read changed (a test's fixture): the plugin forgets what it kept, as a job's end makes it
  def plugin_app_changed! = ui.opts[:plugins].each(&:changed!)
end
