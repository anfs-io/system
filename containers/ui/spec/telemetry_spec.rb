# frozen_string_literal: true

require "open3"
require "logger"
require "rack/builder"

RSpec.describe Anfs::Telemetry do
  include Rack::Test::Methods

  it "is off without OTEL_EXPORTER_OTLP_ENDPOINT: nothing of OpenTelemetry loaded, no middleware" do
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

    expect(status).to be_success, err
    expect(out).to eq("[nil, 0, \"Proc\"]") # Roda's app itself, no middleware
  end

  describe "with an endpoint (the SDK's in-memory exporter in place of OTLP)" do
    before(:context) do
      require "opentelemetry/sdk"
      @exporter = OpenTelemetry::SDK::Trace::Export::InMemorySpanExporter.new
      @builder = Rack::Builder.new
      @on = described_class.install(@builder, env: { "OTEL_EXPORTER_OTLP_ENDPOINT" => "http://127.0.0.1:1" },
                                              exporter: @exporter)
      ui = Class.new(App) do
        opts[:store] = store_with
        opts[:render_errors] = true
      end
      boom = Class.new(ui) { route { |_r| raise ArgumentError, "boom" } }
      @builder.run lambda { |env|
        case env["PATH_INFO"]
        when "/stream" then [200, { "content-type" => "text/event-stream" }, ["data: x\n\n"]]
        when "/boom" then boom.app.call(env)
        else ui.app.call(env)
        end
      }
    end

    let(:app) { @builder.to_app }
    let(:spans) do
      OpenTelemetry.tracer_provider.force_flush
      @exporter.finished_spans
    end

    before do
      @exporter.reset
      header "Host", "localhost"
    end

    it "uses the Rack instrumentation's middleware" do
      expect(@on).to eq(Rack::Events)
      expect(app.class.name).to eq("Rack::Events")
      expect(OpenTelemetry::Instrumentation::Rack::Instrumentation.instance).to be_installed
    end

    it "makes one server span per request, with its status code (a 404 is not an error)" do
      get "/no-such-page"

      expect(spans.size).to eq(1)
      span = spans.first
      expect(span.kind).to eq(:server)
      expect(span.attributes).to include("url.path" => "/no-such-page", "http.response.status_code" => 404)
      expect(span.status.code).to eq(OpenTelemetry::Trace::Status::UNSET)
      expect(span.resource.attribute_enumerator.to_h).to include("service.name" => "anfs-ui")
    end

    it "leaves the heartbeat (/up) and the event stream (/stream) untraced" do
      get "/up"
      expect(last_response).to be_ok
      get "/stream"
      expect(last_response).to be_ok

      expect(spans).to be_empty
    end

    it "records an exception the error_handler caught, and makes the span an error" do
      get "/boom"

      expect(last_response.status).to eq(500)
      span = spans.first
      expect(span.status.code).to eq(OpenTelemetry::Trace::Status::ERROR)
      event = span.events.find { it.name == "exception" }
      expect(event.attributes).to include("exception.type" => "ArgumentError", "exception.message" => "boom")
    end

    it "bounds an export: the processor's timeout is the exporter's (5 s), not the SDK's 30 s" do
      processor = described_class.processor(@exporter, {})

      expect(processor.instance_variable_get(:@exporter_timeout_seconds)).to eq(5.0)
      expect(described_class.export_timeout({ "OTEL_EXPORTER_OTLP_TIMEOUT" => "2" })).to eq(2.0)
    ensure
      processor&.shutdown(timeout: 0)
    end
  end

  describe Anfs::Telemetry::Errors do
    let(:out) { StringIO.new }
    let(:now) { [0.0] }
    let(:errors) { described_class.new(logger: Logger.new(out), every: 60, clock: -> { now[0] }) }

    it "logs a warning at most once a minute, then says how many it held back" do
      errors.call(message: "Unable to export 3 spans")
      5.times { errors.call(message: "Unable to export 1 spans") }
      now[0] = 61
      errors.call(exception: StandardError.new("Connection refused"))

      lines = out.string.lines
      expect(lines.size).to eq(2)
      expect(lines[0]).to include("WARN", "OpenTelemetry: Unable to export 3 spans")
      expect(lines[1]).to include("Connection refused", "(and 5 more since the last)")
    end
  end
end
