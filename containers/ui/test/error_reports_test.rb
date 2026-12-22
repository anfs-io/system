# frozen_string_literal: true

require "test_helper"
require "open3"
require "rack/builder"

class ErrorReportsOffTest < UiTest
  test "is off without SENTRY_DSN: nothing of Sentry loaded, no middleware" do
    script = <<~RUBY
      require "./app"
      require "rack/builder"
      builder = Rack::Builder.new
      on = Anfs::ErrorReports.install(builder, version: "1.0.0")
      builder.run App.app
      print [on, $LOADED_FEATURES.grep(/sentry/).size, builder.to_app.class.name].inspect
    RUBY
    out, err, status = Open3.capture3({ "SENTRY_DSN" => "", "OTEL_EXPORTER_OTLP_ENDPOINT" => "" },
                                      "bundle", "exec", "ruby", "-e", script, chdir: File.expand_path("..", __dir__))

    assert status.success?, err
    assert_equal "[nil, 0, \"Proc\"]", out
  end
end

# With a DSN: Sentry's DummyTransport in place of HTTP (events kept, sent at once), installed once
class ErrorReportsTest < AppTest
  DSN = "http://0123456789abcdef0123456789abcdef@glitchtip.test:8000/2"

  def self.installed
    @installed ||= begin
      builder = Rack::Builder.new
      require "sentry-ruby"
      on = Anfs::ErrorReports.install(builder, version: "0.51.0", env: { "SENTRY_DSN" => DSN },
                                               transport: Sentry::DummyTransport)
      ui = Class.new(App) do
        opts[:store] = store_with
        opts[:render_errors] = true
      end
      boom = Class.new(ui) { route { |_r| raise ArgumentError, "boom" } }
      builder.run ->(env) { (env["PATH_INFO"] == "/boom" ? boom : ui).app.call(env) }
      { on:, app: builder.to_app }
    end
  end

  def app = self.class.installed[:app]
  def events = Sentry.get_current_client.transport.events

  def setup
    self.class.installed
    events.clear
    header "Host", "localhost"
  end

  test "uses Sentry's Rack middleware" do
    assert_equal Sentry::Rack::CaptureExceptions, self.class.installed[:on]
    assert Sentry.initialized?
  end

  test "reports an exception the error_handler caught: its class, message, stack, release, environment" do
    get "/boom"

    assert_equal 500, last_response.status
    assert_equal 1, events.size
    event = events.first.to_h
    exception = event.dig(:exception, :values).last
    assert_equal "ArgumentError", exception[:type]
    assert_has exception[:value], "boom"
    refute_empty exception.dig(:stacktrace, :frames)
    assert_equal "anfs-ui@0.51.0", event[:release]
    assert_equal "local", event[:environment]
    assert_equal "/boom", URI(event.dig(:request, :url)).path
  end

  test "reports nothing for a page that answers, or a 404" do
    get "/admin/system/telemetry"
    get "/no-such-page"

    assert_empty events
  end

  test "tags the request's trace id when a span is current" do
    require "opentelemetry/sdk"
    context = OpenTelemetry::Trace::SpanContext.new(trace_id: "\x01".b * 16, span_id: "\x02".b * 8)
    span = OpenTelemetry::Trace.non_recording_span(context)
    tags = OpenTelemetry::Trace.with_span(span) { Anfs::ErrorReports.trace_tags }

    assert_equal({ trace_id: "01" * 16 }, tags)
    assert_empty Anfs::ErrorReports.trace_tags
  end
end
