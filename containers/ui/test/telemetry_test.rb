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

# With an endpoint: the SDK's in-memory exporter in place of OTLP, installed once for the class
class TelemetryTest < AppTest
  def self.installed
    @installed ||= begin
      require "opentelemetry/sdk"
      exporter = OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new
      builder = Rack::Builder.new
      on = Anfs::Telemetry.install(builder, env: { "OTEL_EXPORTER_OTLP_ENDPOINT" => "http://127.0.0.1:1" },
                                            exporter:)
      ui = Class.new(App) do
        opts[:store] = store_with
        opts[:render_errors] = true
      end
      boom = Class.new(ui) { route { |_r| raise ArgumentError, "boom" } }
      builder.run lambda { |env|
        case env["PATH_INFO"]
        when "/updates" then [200, { "content-type" => "text/event-stream" }, ["data: x\n\n"]]
        when "/boom" then boom.app.call(env)
        else ui.app.call(env)
        end
      }
      { exporter:, on:, app: builder.to_app }
    end
  end

  def exporter = self.class.installed[:exporter]
  def app = self.class.installed[:app]

  def spans
    OpenTelemetry.tracer_provider.force_flush
    exporter.finished_spans
  end

  def setup
    exporter.reset
    header "Host", "localhost"
  end

  test "uses the Rack instrumentation's middleware" do
    assert_equal Rack::Events, self.class.installed[:on]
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

  test "leaves the heartbeat (/up) and the page updates (/updates) untraced" do
    get "/up"
    assert last_response.ok?
    get "/updates"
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
