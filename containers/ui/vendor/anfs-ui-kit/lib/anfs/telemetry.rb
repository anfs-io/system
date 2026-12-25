# frozen_string_literal: true

module Anfs
  # Traces to the telemetry stack's collector (anfs-37q5x): OpenTelemetry's SDK, OTLP/HTTP exporter
  # and Rack instrumentation, one span per request. Off unless OTEL_EXPORTER_OTLP_ENDPOINT is set
  # (compose.yml passes ANFS_UI_OTLP_ENDPOINT): then nothing of OpenTelemetry is even required.
  #
  # With them, the request log (anfs-mszto): a line per request (Roda's common_logger, app.rb) on a
  # stdlib Logger to stdout, which OpenTelemetry's logger bridge also emits as a log record in the
  # request's context, so it reaches the collector's logs pipeline (VictoriaLogs) with its trace and
  # span ids. Exported as the spans are: a bounded queue, its own thread, the same timeouts.
  #
  # The collector down must not cost a request anything. Spans end in a BatchSpanProcessor: a
  # bounded queue (OTEL_BSP_MAX_QUEUE_SIZE, 2048) that drops the oldest when full, exported by its
  # own thread, never a request's. An export is bounded by EXPORT_TIMEOUT (the SDK's 30 s
  # otherwise: the processor's timeout overrides the exporter's), retries and all; a batch that
  # fails is dropped. Stopping waits at most SHUTDOWN_TIMEOUT for the last batch. Export failures
  # are logged at most once a minute (Errors).
  module Telemetry
    # The heartbeat, and the page updates (/updates/<show>: a request that never ends, a span open
    # for hours)
    UNTRACED = %w[/up /updates].freeze
    EXPORT_TIMEOUT = 5 # seconds, OTEL_EXPORTER_OTLP_TIMEOUT overrides
    SHUTDOWN_TIMEOUT = 2 # seconds

    module_function

    # Whether a request goes untraced and unlogged: one of UNTRACED, or under it
    def untraced?(path) = UNTRACED.any? { path.to_s == it || path.to_s.start_with?("#{it}/") }
    def untraced_request?(env) = untraced?(env["PATH_INFO"])

    def enabled?(env = ENV) = !env["OTEL_EXPORTER_OTLP_ENDPOINT"].to_s.strip.empty?

    # config.ru: configure the SDK and use the Rack middleware, when enabled; the middleware used,
    # or nil. exporter: a test's (the SDK's in-memory one); otherwise OTLP/HTTP to the endpoint.
    def install(builder, env: ENV, exporter: nil, log_exporter: nil)
      return unless enabled?(env)

      configure(env:, exporter:, log_exporter:)
      rack = OpenTelemetry::Instrumentation::Rack::Instrumentation.instance
      # Its install failed (the SDK logged why): the ui runs untraced rather than not at all
      return unless rack.installed?

      builder.use(*rack.middleware_args)
      rack.middleware_args.first
    end

    def configure(env:, exporter:, log_exporter: nil)
      load_sdk
      OpenTelemetry::SDK.configure do |c|
        c.service_name = env.fetch("OTEL_SERVICE_NAME", UIKit.name)
        c.error_handler = Errors.new(logger: OpenTelemetry.logger)
        processors(c, env:, exporter:, log_exporter:)
        c.use "OpenTelemetry::Instrumentation::Rack", untraced_requests: method(:untraced_request?)
        c.use "OpenTelemetry::Instrumentation::Logger"
      end
      quiet_sdk_logger
      at_exit { shutdown }
    end

    def processors(config, env:, exporter:, log_exporter:)
      config.add_span_processor(processor(exporter || otlp_exporter(env), env))
      config.add_log_record_processor(log_processor(log_exporter || otlp_log_exporter(env), env))
    end

    # The bridge emits every Logger's lines: not the SDK's own (an export's failure would be a log
    # record to export)
    def quiet_sdk_logger
      OpenTelemetry.logger.skip_otel_emit = true if OpenTelemetry.logger.respond_to?(:skip_otel_emit=)
    end

    def shutdown
      OpenTelemetry.tracer_provider.shutdown(timeout: SHUTDOWN_TIMEOUT)
      OpenTelemetry.logger_provider.shutdown(timeout: SHUTDOWN_TIMEOUT)
    end

    # app.rb's request log, when telemetry is on: a Logger on stdout that writes the line as it is
    # (common_logger's Common Log Format), which the bridge also emits; nil when off
    def request_logger(env = ENV, io: $stdout)
      return unless enabled?(env)

      require "logger"
      ::Logger.new(io, progname: UIKit.name, formatter: ->(_severity, _time, _progname, line) { "#{line.chomp}\n" })
    end

    def load_sdk
      require "opentelemetry/sdk"
      # Before the instrumentation installs: with Rack::Events there it uses its event handler (its
      # default, use_rack_events), else the older wrapping middleware
      require "rack/events"
      require "opentelemetry/instrumentation/rack"
      require "opentelemetry-logs-sdk"
      require "opentelemetry/instrumentation/logger"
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

    def otlp_log_exporter(env)
      require "opentelemetry/exporter/otlp_logs"
      OpenTelemetry::Exporter::OTLP::Logs::LogsExporter.new(timeout: export_timeout(env))
    end

    def log_processor(exporter, env)
      OpenTelemetry::SDK::Logs::Export::BatchLogRecordProcessor.new(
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

    # The request's route (anfs-d0ple): the pattern of what Roda matched, segment by segment, which
    # names the request's span (GET /:org/items/:item_id) and is its http.route, so Tempo's traces
    # and the collector's span metrics tell pages apart, by a bounded set of names. Roda's
    # match_hook_args calls route_matched on each match (app.rb): a literal stays, a named matcher
    # (symbol_matchers) is :<its name>, a class or a regexp :id, an array of literals the one that
    # matched. A String segment the route alone can name (an organisation, a space, a resource's
    # name) it names with route_segment. With telemetry off (or the request untraced) only the
    # array is kept. A path no route matched (a public file, a 404 at /) keeps the span's GET.
    module Route
      PARAM = ":id"

      def route_matched(matchers, captures)
        return unless matchers

        (@route_segments ||= []).concat(matchers.filter_map { route_part(it, captures) })
        name_span
      end

      # The last segment matched is text (":org", ":space", or a resource's own name)
      def route_segment(text)
        return if (segments = @route_segments.to_a).empty?

        segments[-1] = text
        name_span
      end

      def route = "/#{@route_segments.to_a.join("/")}"

      private

      # A matcher's segment, or nil for one that matches none (a terminal, true)
      def route_part(matcher, captures)
        case matcher
        when String then matcher
        when Symbol then ":#{matcher}"
        when Class, Regexp then PARAM
        when Array then (matcher.all?(String) && captures.find { matcher.include?(it) }) || PARAM
        end
      end

      def name_span
        return unless defined?(OpenTelemetry::Instrumentation::Rack)

        span = OpenTelemetry::Instrumentation::Rack.current_span
        return unless span.recording?

        span.name = "#{request.request_method} #{route}"
        span.set_attribute("http.route", route)
      end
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
