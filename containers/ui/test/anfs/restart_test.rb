# frozen_string_literal: true

require "test_helper"

# The stale banner's Restart (anfs-zpilh). The toolkit API is FakeTools, which records what it was
# asked: nothing here restarts anything.
module RestartAnswers
  STARTED = { "name" => "ui-restart" }.freeze
  NONE = FakeTools.failure("no detached call ui-restart", exit: nil, code: -32_004)

  # FakeTools for the Restart: anfs.call.create's result is start (the call started, unless changed),
  # anfs.call.show's is status (none on record, until set)
  def restart_tools
    @start_answer = STARTED
    @status = nil
    FakeTools.new do |method, _params|
      method == "anfs.call.create" ? @start_answer : @status || NONE
    end
  end

  def detaches = @tools.calls.select { it.first == "anfs.call.create" }.map(&:last)
  def asked = @tools.calls.size
end

class RestartTest < UiTest
  include RestartAnswers

  def setup
    @tools = restart_tools
    @now = 100.0
    @restart = Anfs::Restart.new(rpc: @tools, every: 3, clock: -> { @now }, started_at: 1_000)
  end

  test "is down then up of ui only, one detached call of the toolkit API, with -y" do
    @restart.start
    assert_equal [{ "calls" => [{ "method" => "pcm.container.down", "params" => { "container" => "ui" } },
                                { "method" => "pcm.container.up", "params" => { "container" => "ui" } }],
                    "name" => "ui-restart", "yes" => true }], detaches
    assert_predicate @restart.state, :running?
  end

  test "asks the host how it went while it runs, at most every few seconds" do
    @restart.start
    @status = { "name" => "ui-restart", "status" => "running" }
    @now += 1
    assert_predicate @restart.state, :running?
    assert_equal 1, asked
    @now += 3
    @status = { "name" => "ui-restart", "status" => "failed", "exit" => 1, "ended" => 1_200,
                "command" => %w[pcm down ui -y], "error" => "pcm: ui: podman compose down failed" }
    assert_attributes @restart.state, status: "failed", error: "pcm: ui: podman compose down failed"
    @now += 30
    @restart.state
    assert_equal 2, asked
  end

  test "a failure from before this process started is not its concern; nothing on record is nothing" do
    assert_nil @restart.state
    other = Anfs::Restart.new(rpc: @tools, started_at: 1_000)
    @status = { "name" => "ui-restart", "status" => "failed", "ended" => 900, "error" => "old" }
    assert_nil other.state
    late = Anfs::Restart.new(rpc: @tools, started_at: 1_000)
    @status = { "name" => "ui-restart", "status" => "failed", "ended" => 1_100, "error" => "pcm up failed" }
    assert_equal "pcm up failed", late.state.error
  end

  test "a refusal is a failure at once, with the API's error" do
    @start_answer = FakeTools.failure("refused: a write method (anfs.call.create) under the read grant", exit: nil, code: -32_002)
    @restart.start
    assert_attributes @restart.state, status: "failed", error: "refused: a write method (anfs.call.create) under the read grant"
  end

  test "keeps what it knew when the API cannot be reached" do
    @restart.start
    @status = FakeTools.failure("the toolkit API at tcp://127.0.0.1:1: Connection refused", exit: nil)
    @now += 3
    assert_predicate @restart.state, :running?
  end

  test "is not offered without the toolkit API (on the host the container is not this process)" do
    bare = Anfs::Restart.new(rpc: FakeTools.new(socket: false) { flunk "no call without the API" })
    refute_predicate bare, :available?
    assert_nil bare.state
  end
end

class RestartAppTest < AppTest
  include RestartAnswers

  MESSAGE = "anfs-ui 0.36.0 is on disk, 0.35.0 is running: restart it"
  ORIGIN = { "HTTP_ORIGIN" => "http://localhost" }.freeze

  # Anfs::Stale as the banner reads it: the message, nil when the code on disk is what runs
  FakeStale = Struct.new(:message)

  def setup
    @tools = restart_tools
    @stale = FakeStale.new(MESSAGE)
    @restart = Anfs::Restart.new(rpc: @tools)
    stale = @stale
    restart = @restart
    @app = Class.new(App) do
      opts[:stale] = stale
      opts[:restart] = restart
      opts[:remote_actions] = false
      opts[:local_only] = false
    end.app
    header "Host", "localhost"
  end

  attr_reader :app

  def token(env = ORIGIN)
    get "/admin", {}, env
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
  end

  test "shows Restart on the stale banner, confirmed, to a viewer who may act" do
    get "/admin"
    assert_has last_response.body, MESSAGE, '<form method="post" action="/restart"',
               %(data-turbo-confirm="#{Views::StaleBanner.confirm}")
  end

  test "shows no Restart to a viewer who may not act, nor without the toolkit API, nor when not stale" do
    get "/admin", {}, "REMOTE_ADDR" => "192.168.1.20"
    assert_has last_response.body, MESSAGE
    refute_has last_response.body, 'action="/restart"'

    stale = @stale
    bare = Class.new(App) do
      opts[:stale] = stale
      opts[:restart] = Anfs::Restart.new(rpc: FakeTools.new(socket: false) { nil })
    end
    page = Rack::MockRequest.new(bare.app).get("/admin", "HTTP_HOST" => "localhost", "REMOTE_ADDR" => "127.0.0.1")
    assert_has page.body, MESSAGE
    refute_has page.body, 'action="/restart"'

    @stale.message = nil
    get "/admin"
    refute_has last_response.body, 'class="stale', 'action="/restart"'
  end

  test "POST /restart starts the detached call and answers with the page refreshed, now Restarting…" do
    post "/restart", {}, ORIGIN.merge("HTTP_X_CSRF_TOKEN" => token)
    assert_predicate last_response, :ok?
    assert_equal PageUpdates::REFRESH, last_response.body
    assert_equal 1, detaches.size

    @status = { "name" => "ui-restart", "status" => "running" }
    get "/admin"
    assert_has last_response.body, "Restarting…", 'data-controller="restart"',
               %(data-restart-boot-value="#{@restart.boot}"), 'data-restart-url-value="/restart"'
    refute_has last_response.body, 'action="/restart"'
  end

  test "GET /restart is the page's poll: this process and the restart's status" do
    @restart.start
    get "/restart"
    assert last_response.headers["content-type"].start_with?("application/json")
    assert_equal({ "boot" => @restart.boot, "status" => "running" }, JSON.parse(last_response.body))
  end

  test "a failed restart stays on the banner with pcm's error, and offers Restart again" do
    @status = { "name" => "ui-restart", "status" => "failed", "exit" => 1, "ended" => Time.now.to_i,
                "error" => "pcm: ui did not start" }
    get "/admin"
    assert_has last_response.body, MESSAGE, "The restart failed: pcm: ui did not start", 'action="/restart"'
  end

  test "refuses another origin, a missing token, a viewer who may not act, and a ui that is not stale" do
    post "/restart", {}, { "HTTP_ORIGIN" => "http://evil.example" }
    assert_equal 403, last_response.status
    post "/restart", {}, ORIGIN
    assert_equal 403, last_response.status
    post "/restart", {}, ORIGIN.merge("REMOTE_ADDR" => "192.168.1.20", "HTTP_X_CSRF_TOKEN" => token)
    assert_equal 403, last_response.status
    @stale.message = nil
    post "/restart", {}, ORIGIN.merge("HTTP_X_CSRF_TOKEN" => token)
    assert_equal 422, last_response.status
    assert_empty detaches
  end
end
