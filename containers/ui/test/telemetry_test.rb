# frozen_string_literal: true

require "test_helper"
require "open3"
require "logger"
require "rack/builder"

class TelemetryOffTest < UiTest
  test "is off without OTEL_EXPORTER_OTLP_ENDPOINT: nothing of OpenTelemetry loaded, no middleware" do
    script = <<~RUBY
      require "./app"
      require "rack/builder"
      builder = Rack::Builder.new
      on = Anfs::Telemetry.install(builder)
      builder.run App.app
      print [on, $LOADED_FEATURES.grep(/opentelemetry/).size, builder.to_app.class.name].inspect
    RUBY
    out, err, status = Open3.capture3({ "OTEL_EXPORTER_OTLP_ENDPOINT" => "" }, "bundle", "exec", "ruby", "-e", script,
                                      chdir: File.expand_path("..", __dir__))

    assert status.success?, err
    assert_equal "[nil, 0, \"Proc\"]", out # Roda's app itself, no middleware
  end
end

# With an endpoint: the SDK's in-memory exporters in place of OTLP, installed once for the process
# (OpenTelemetry's SDK is configured once): the traces' tests and the request log's share it
module TelemetryInstalled
  def self.installed
    @installed ||= begin
      require "opentelemetry/sdk"
      require "opentelemetry-logs-sdk"
      exporter = OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new
      log_exporter = OpenTelemetry::SDK::Logs::Export::InMemoryLogRecordExporter.new
      builder = Rack::Builder.new
      on_env = { "OTEL_EXPORTER_OTLP_ENDPOINT" => "http://127.0.0.1:1" }
      on = Anfs::Telemetry.install(builder, env: on_env, exporter:, log_exporter:)
      log = StringIO.new
      ui = Class.new(App) do
        opts[:store] = store_with
        opts[:render_errors] = true
        opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new(
          { "anfs.organization.list" => [{ "organization" => "anfs", "ui" => true, "sources" => [] }] }
        ))
        request_log(Anfs::Telemetry.request_logger(on_env, io: log))
      end
      boom = Class.new(ui) { route { |_r| raise ArgumentError, "boom" } }
      builder.run lambda { |env|
        case env["PATH_INFO"]
        when "/updates/overview" then [200, { "content-type" => "text/event-stream" }, ["data: x\n\n"]]
        when "/boom" then boom.app.call(env)
        else ui.app.call(env)
        end
      }
      { exporter:, log_exporter:, log:, on:, app: builder.to_app }
    end
  end

  def installed = TelemetryInstalled.installed
  def exporter = installed[:exporter]
  def log = installed[:log]
  def app = installed[:app]

  def spans
    OpenTelemetry.tracer_provider.force_flush
    exporter.finished_spans
  end

  def log_records
    OpenTelemetry.logger_provider.force_flush
    installed[:log_exporter].emitted_log_records
  end

  def setup
    exporter.reset
    installed[:log_exporter].reset
    log.truncate(0)
    log.rewind
    header "Host", "localhost"
  end
end

class TelemetryTest < AppTest
  include TelemetryInstalled

  test "uses the Rack instrumentation's middleware" do
    assert_equal Rack::Events, installed[:on]
    assert_equal "Rack::Events", app.class.name
    assert OpenTelemetry::Instrumentation::Rack::Instrumentation.instance.installed?
  end

  test "makes one server span per request, with its status code (a 404 is not an error)" do
    get "/no-such-page"

    assert_equal 1, spans.size
    span = spans.first
    assert_equal :server, span.kind
    assert_equal "/no-such-page", span.attributes["url.path"]
    assert_equal 404, span.attributes["http.response.status_code"]
    assert_equal OpenTelemetry::Trace::Status::UNSET, span.status.code
    assert_equal "anfs-ui", span.resource.attribute_enumerator.to_h["service.name"]
  end

  test "leaves the heartbeat (/up) and the page updates (/updates/<show>) untraced" do
    get "/up"
    assert last_response.ok?
    get "/updates/overview"
    assert last_response.ok?

    assert_empty spans
  end

  test "records an exception the error_handler caught, and makes the span an error" do
    get "/boom"

    assert_equal 500, last_response.status
    span = spans.first
    assert_equal OpenTelemetry::Trace::Status::ERROR, span.status.code
    event = span.events.find { it.name == "exception" }
    assert_equal "ArgumentError", event.attributes["exception.type"]
    assert_equal "boom", event.attributes["exception.message"]
  end

  test "bounds an export: the processor's timeout is the exporter's (5 s), not the SDK's 30 s" do
    # an exporter of its own: shutting the processor down shuts its exporter down
    processor = Anfs::Telemetry.processor(OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new, {})

    assert_in_delta 5.0, processor.instance_variable_get(:@exporter_timeout_seconds)
    assert_in_delta 2.0, Anfs::Telemetry.export_timeout({ "OTEL_EXPORTER_OTLP_TIMEOUT" => "2" })
  ensure
    processor&.shutdown(timeout: 0)
  end
end

# The request's span named by its route's pattern, and its http.route (anfs-d0ple)
class TelemetryRouteTest < AppTest
  include TelemetryInstalled

  def span_for(path)
    get path
    spans.reverse.find { it.attributes["url.path"] == path }
  end

  test "names the span by the route's pattern: literals as they are, a named matcher by its name" do
    { "/admin/telemetry" => "/admin/telemetry",
      "/admin/events/01a17ef9-2490-7d18-adf2-7beeedff1261" => "/admin/events/:event_id",
      "/admin/packages" => "/admin/packages",
      "/commands/abc123" => "/commands/:id" }.each do |path, route|
      span = span_for(path)
      assert_equal "GET #{route}", span.name, path
      assert_equal route, span.attributes["http.route"], path
    end
  end

  test "names an organisation, its resources by their names, a space under it as :space" do
    assert_equal "GET /:org", span_for("/anfs").name
    assert_equal "GET /:org/events", span_for("/anfs/events").name
    assert_equal "GET /:org/:space", span_for("/anfs/no-such-space").name
  end

  test "keeps a path no route took bounded: an unknown first segment is :id, a public file GET" do
    assert_equal "GET /:id", span_for("/no-such-page").name
    span = span_for("/app.js")
    assert_equal "GET", span.name
    assert_nil span.attributes["http.route"]
  end
end

class TelemetryRouteUnitTest < UiTest
  Request = Struct.new(:request_method)
  Scope = Struct.new(:request) { include Anfs::Telemetry::Route }

  test "an array of literals is the one that matched; of anything else, :id; a terminal adds nothing" do
    scope = Scope.new(Request.new("POST"))
    scope.route_matched(["jobs", %w[install remove]], ["remove"])
    scope.route_matched([String, Object.new], ["x"])
    scope.route_matched(nil, nil)
    scope.route_matched([[String, true]], ["y"])

    assert_equal "/jobs/remove/:id/:id", scope.route
    scope.route_segment(":space")
    assert_equal "/jobs/remove/:id/:space", scope.route
  end
end

# The request log: a line per request, bridged to OpenTelemetry's logs with its request's ids
class TelemetryRequestLogTest < AppTest
  include TelemetryInstalled

  test "logs a line per request, on stdout and as a log record with the request's trace and span ids" do
    get "/no-such-page"

    assert_match %r{\A\S+ - - \[[^\]]+\] "GET /no-such-page HTTP/1.0" 404 \S+ [\d.]+\n\z}, log.string
    # this request's (the exporters are the suite's: another test's may be in them too)
    span = spans.reverse.find { it.attributes["url.path"] == "/no-such-page" }
    record = log_records.find { it.trace_id&.unpack1("H*") == span.hex_trace_id }
    assert_equal log.string, record.body
    assert_equal "INFO", record.severity_text
    assert_equal span.hex_trace_id, record.trace_id.unpack1("H*")
    assert_equal span.hex_span_id, record.span_id.unpack1("H*")
    assert_equal "anfs-ui", record.resource.attribute_enumerator.to_h["service.name"]
  end

  test "logs no line for the heartbeat or the page updates" do
    get "/up"
    get "/updates/overview"

    assert_empty log.string
  end

  test "keeps the SDK's own warnings out of the log records" do
    OpenTelemetry.logger.warn("OpenTelemetry: Unable to export 1 spans")

    refute(log_records.any? { it.body.to_s.include?("Unable to export") })
  end
end

class TelemetryErrorsTest < UiTest
  test "logs a warning at most once a minute, then says how many it held back" do
    out = StringIO.new
    now = [0.0]
    errors = Anfs::Telemetry::Errors.new(logger: Logger.new(out), every: 60, clock: -> { now[0] })
    errors.call(message: "Unable to export 3 spans")
    5.times { errors.call(message: "Unable to export 1 spans") }
    now[0] = 61
    errors.call(exception: StandardError.new("Connection refused"))

    lines = out.string.lines
    assert_equal 2, lines.size
    assert_has lines[0], "WARN", "OpenTelemetry: Unable to export 3 spans"
    assert_has lines[1], "Connection refused", "(and 5 more since the last)"
  end
end
