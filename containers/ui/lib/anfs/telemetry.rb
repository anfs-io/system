# frozen_string_literal: true

module Anfs
  # Traces to the telemetry stack's collector (anfs-37q5x): OpenTelemetry's SDK, OTLP/HTTP exporter
  # and Rack instrumentation, one span per request. Off unless OTEL_EXPORTER_OTLP_ENDPOINT is set
  # (compose.yml passes ANFS_UI_OTLP_ENDPOINT): then nothing of OpenTelemetry is even required.
  #
  # The collector down must not cost a request anything. Spans end in a BatchSpanProcessor: a
  # bounded queue (OTEL_BSP_MAX_QUEUE_SIZE, 2048) that drops the oldest when full, exported by its
  # own thread, never a request's. An export is bounded by EXPORT_TIMEOUT (the SDK's 30 s
  # otherwise: the processor's timeout overrides the exporter's), retries and all; a batch that
  # fails is dropped. Stopping waits at most SHUTDOWN_TIMEOUT for the last batch. Export failures
  # are logged at most once a minute (Errors).
  module Telemetry
    # The heartbeat, and the page updates (a request that never ends: a span open for hours)
    UNTRACED = %w[/up /updates].freeze
    EXPORT_TIMEOUT = 5 # seconds, OTEL_EXPORTER_OTLP_TIMEOUT overrides
    SHUTDOWN_TIMEOUT = 2 # seconds

    module_function

    def enabled?(env = ENV) = !env["OTEL_EXPORTER_OTLP_ENDPOINT"].to_s.strip.empty?

    # config.ru: configure the SDK and use the Rack middleware, when enabled; the middleware used,
    # or nil. exporter: a test's (the SDK's in-memory one); otherwise OTLP/HTTP to the endpoint.
    def install(builder, env: ENV, exporter: nil)
      return unless enabled?(env)

      configure(env:, exporter:)
      rack = OpenTelemetry::Instrumentation::Rack::Instrumentation.instance
      # Its install failed (the SDK logged why): the ui runs untraced rather than not at all
      return unless rack.installed?

      builder.use(*rack.middleware_args)
      rack.middleware_args.first
    end

    def configure(env:, exporter:)
      load_sdk
      OpenTelemetry::SDK.configure do |c|
        c.service_name = env.fetch("OTEL_SERVICE_NAME", "anfs-ui")
        c.error_handler = Errors.new(logger: OpenTelemetry.logger)
        c.add_span_processor(processor(exporter || otlp_exporter(env), env))
        c.use "OpenTelemetry::Instrumentation::Rack", untraced_endpoints: UNTRACED.dup # it compacts the list in place
      end
      at_exit { OpenTelemetry.tracer_provider.shutdown(timeout: SHUTDOWN_TIMEOUT) }
    end

    def load_sdk
      require "opentelemetry/sdk"
      # Before the instrumentation installs: with Rack::Events there it uses its event handler (its
      # default, use_rack_events), else the older wrapping middleware
      require "rack/events"
      require "opentelemetry/instrumentation/rack"
    end

    def otlp_exporter(env)
      require "opentelemetry/exporter/otlp"
      OpenTelemetry::Exporter::OTLP::Exporter.new(timeout: export_timeout(env))
    end

    def processor(exporter, env)
      OpenTelemetry::SDK::Trace::Export::BatchSpanProcessor.new(
        exporter, exporter_timeout: export_timeout(env) * 1000
      )
    end

    def export_timeout(env) = Float(env.fetch("OTEL_EXPORTER_OTLP_TIMEOUT", EXPORT_TIMEOUT))

    # The error_handler's: the exception on the request's span, and the span an error (Roda's
    # error_handler answers the 500 itself, so the middleware never sees the exception). Nothing
    # when telemetry is off.
    def record(error)
      return unless defined?(OpenTelemetry::Trace)

      span = OpenTelemetry::Trace.current_span
      span.record_exception(error)
      span.status = OpenTelemetry::Trace::Status.error(error.class.name)
    end

    # OpenTelemetry's error handler: one warning a minute at most, saying how many it held back.
    # The SDK's own logs every failed batch (each schedule delay while the collector is down).
    class Errors
      def initialize(logger:, every: 60, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
        @logger = logger
        @every = every
        @clock = clock
        @mutex = Mutex.new
        @last = nil
        @held = 0
      end

      def call(exception: nil, message: nil)
        return unless (held = due)

        line = ["OpenTelemetry:", message, exception&.message].compact.join(" ")
        line += " (and #{held} more since the last)" if held.positive?
        @logger.warn(line)
      end

      private

      # How many were held back since the last line, when one is due; else nil (one more held)
      def due
        @mutex.synchronize do
          now = @clock.call
          if @last && now - @last < @every
            @held += 1
            next
          end

          @last = now
          @held.tap { @held = 0 }
        end
      end
    end
  end
end
