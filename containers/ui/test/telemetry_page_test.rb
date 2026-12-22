# frozen_string_literal: true

require "test_helper"
require "cgi"

# System's Telemetry: what is configured, never the DSN's key; the links; the test error's guard
class TelemetryPageTest < AppTest
  ORIGIN = { "HTTP_ORIGIN" => "http://localhost" }.freeze

  def setup = header("Host", "localhost")

  def app
    @app ||= Class.new(App) do
      opts[:store] = store_with
      opts[:jobs] = FakeJobs.new
      opts[:local_only] = false
    end.app
  end

  def csrf_token
    get "/admin/system/telemetry", {}, ORIGIN
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
  end

  DSN = "http://0123456789abcdef0123456789abcdef@host.containers.internal:8000/2"
  ON = { "OTEL_EXPORTER_OTLP_ENDPOINT" => "http://host.containers.internal:4318", "SENTRY_DSN" => DSN,
         "SENTRY_ENVIRONMENT" => nil, "ANFS_UI_GRAFANA_URL" => "http://localhost:8080",
         "ANFS_UI_GLITCHTIP_URL" => "http://localhost:8000/anfs/issues?project=2" }.freeze
  OFF = ON.transform_values { nil }.freeze

  test "says traces and errors are off, and the setting that turns each on" do
    with_env(OFF) { get "/admin/system/telemetry" }

    assert last_response.ok?
    assert_has last_response.body, "<h1>Telemetry</h1>", "ANFS_UI_OTLP_ENDPOINT", "ANFS_UI_SENTRY_DSN", ">Off<"
    refute_has last_response.body, ">On<", "/explore?"
  end

  test "shows the endpoint, GlitchTip's host and project, the release; never the DSN's key" do
    with_env(ON) { get "/admin/system/telemetry" }

    body = last_response.body
    assert_has body, "http://host.containers.internal:4318", "host.containers.internal:8000", "<code>2</code>",
               "anfs-ui@", "<code>local</code>", "Traces in Grafana", "Request log in Grafana", "Issues in GlitchTip",
               "http://localhost:8000/anfs/issues?project=2"
    refute_has body, "0123456789abcdef", DSN
    explore = body[%r{href="(http://localhost:8080/explore\?[^"]+)"}, 1]
    pane = JSON.parse(URI.decode_www_form_component(CGI.unescapeHTML(explore)[/panes=(.*)/, 1]))
    assert_equal '{resource.service.name="anfs-ui"}', pane.dig("a", "queries", 0, "query")
  end

  test "says a DSN that is not one is not sent" do
    with_env(ON.merge("SENTRY_DSN" => "not a dsn")) { get "/admin/system/telemetry" }

    assert_has last_response.body, "is set but is not a DSN"
    refute_has last_response.body, "not a dsn"
  end

  test "is in the System menu" do
    get "/admin/system/telemetry"

    assert_has last_response.body, %(href="/admin/system/telemetry")
  end

  test "offers the test error to this machine, with the session's CSRF token in the form" do
    get "/admin/system/telemetry", {}, ORIGIN

    form = last_response.body[%r{<form[^>]*action="/admin/system/telemetry/test-error".*?</form>}m]
    assert_has form, %(method="post"), %(name="_csrf"), "Raise a test error"
  end

  test "raises Anfs::TelemetryTestError on a guarded post" do
    token = csrf_token
    error = assert_raises(Anfs::TelemetryTestError) do
      post "/admin/system/telemetry/test-error", { "_csrf" => token }, ORIGIN
    end
    assert_has error.message, "A test error, raised on purpose"
  end

  test "refuses the test error without the token, from another origin, or from another machine" do
    post "/admin/system/telemetry/test-error", {}, ORIGIN
    assert_equal 403, last_response.status

    token = csrf_token
    post "/admin/system/telemetry/test-error", { "_csrf" => token }, { "HTTP_ORIGIN" => "http://evil.example" }
    assert_equal 403, last_response.status

    post "/admin/system/telemetry/test-error", { "_csrf" => token }, ORIGIN.merge("REMOTE_ADDR" => "192.168.1.20")
    assert_equal 403, last_response.status
    get "/admin/system/telemetry", {}, ORIGIN.merge("REMOTE_ADDR" => "192.168.1.20")
    refute_has last_response.body, "/admin/system/telemetry/test-error"
  end

  test "answers the slow request after a while, back to the page, and guards it as the test error" do
    App.opts[:slow_seconds] = 0.2
    get "/admin/system/telemetry", {}, ORIGIN
    assert_has last_response.body, %(action="/admin/system/telemetry/test-slow"), "Make a slow request"

    token = csrf_token
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    post "/admin/system/telemetry/test-slow", { "_csrf" => token }, ORIGIN
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :>=, 0.2
    assert_equal 303, last_response.status
    assert_equal "/admin/system/telemetry#test-slow", last_response.location

    post "/admin/system/telemetry/test-slow", {}, ORIGIN
    assert_equal 403, last_response.status
    post "/admin/system/telemetry/test-slow", { "_csrf" => token }, ORIGIN.merge("REMOTE_ADDR" => "192.168.1.20")
    assert_equal 403, last_response.status
  ensure
    App.opts.delete(:slow_seconds)
  end

  test "the old address answers with the new: the page 301, a trial's post 308, still a post" do
    get "/admin/telemetry"
    assert_equal 301, last_response.status
    assert_equal "/admin/system/telemetry", last_response.location

    %w[test-error test-slow].each do |trial|
      post "/admin/telemetry/#{trial}", {}, ORIGIN
      assert_equal 308, last_response.status
      assert_equal "/admin/system/telemetry/#{trial}", last_response.location
    end
  end

  test "is under System: its crumbs, and its entry under System in the rail, current" do
    get "/admin/system/telemetry"

    assert_has last_response.body, 'class="crumbs', 'href="/admin/system"'
    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_match %r{<a href="/admin/system/telemetry" class="rail-link" aria-current="page"}, rail
  end
end

class TelemetryStatusTest < UiTest
  test "keeps a DSN's host, port and project, not its key" do
    status = Anfs::TelemetryStatus.from_env({ "SENTRY_DSN" => "https://k3y@errors.example/7" }, version: "1.2.3")

    assert_attributes status, dsn_host: "errors.example", dsn_project: "7", dsn_invalid: false,
                              release: "anfs-ui@1.2.3", environment: "local", traces?: false, errors?: true
    refute_includes status.inspect, "k3y"
  end

  test "links only to an http(s) URL" do
    status = Anfs::TelemetryStatus.from_env({ "ANFS_UI_GRAFANA_URL" => "javascript:alert(1)" })

    assert_nil status.grafana_url
    assert_nil status.traces_url
  end
end

# System's "The ui's performance" (from an organisation's Home, anfs-z1jkv: the machine's): the ui's
# dashboard, Grafana and GlitchTip in a new tab, each when its URL is set, and Telemetry
class SystemPerformanceTest < AppTest
  def setup = header("Host", "localhost")

  def app
    @app ||= Class.new(App) do
      opts[:store] = store_with
      opts[:jobs] = FakeJobs.new
    end.app
  end

  def performance = last_response.body[%r{<section id="performance".*?</section>}m]

  test "a tile for the ui's dashboard, Grafana and GlitchTip, each opening in a new tab, then Telemetry" do
    with_env("ANFS_UI_GRAFANA_URL" => "http://localhost:8080/", "ANFS_UI_GLITCHTIP_URL" => "http://localhost:8000/") do
      get "/admin/system"
    end

    assert_has performance, "The ui&#39;s performance", "ui dashboard",
               'href="http://localhost:8080/d/anfs-ui/anfs-ui"', 'href="http://localhost:8080/"',
               'href="http://localhost:8000/"', "Grafana", "GlitchTip",
               'target="_blank"', 'rel="noopener noreferrer"', "(opens in a new tab)", 'href="/admin/system/telemetry"'
  end

  test "only the tiles whose URL is set; none, Telemetry alone" do
    with_env("ANFS_UI_GRAFANA_URL" => nil, "ANFS_UI_GLITCHTIP_URL" => "http://localhost:8000") { get "/admin/system" }
    assert_has performance, "GlitchTip"
    refute_has performance, "Grafana"

    with_env("ANFS_UI_GRAFANA_URL" => "javascript:alert(1)", "ANFS_UI_GLITCHTIP_URL" => nil) { get "/admin/system" }
    refute_has performance, "_blank", "javascript:"
    assert_has performance, 'href="/admin/system/telemetry"'
  end
end
