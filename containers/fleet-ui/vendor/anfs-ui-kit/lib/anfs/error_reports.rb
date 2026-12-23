# frozen_string_literal: true

module Anfs
  # Errors to GlitchTip (Sentry's protocol) with Sentry's Ruby SDK (anfs-mszto): off unless SENTRY_DSN
  # is set (compose.yml passes ANFS_UI_SENTRY_DSN), and then nothing of Sentry is even required. On,
  # Sentry's Rack middleware gives each request its scope (the URL, the method, the headers Sentry
  # keeps without PII), and the error_handler reports what it caught (Roda answers the 500 itself, so
  # the middleware never sees the exception): grouped by GlitchTip, with its stack trace, the ui's
  # version as the release, SENTRY_ENVIRONMENT (ANFS_UI_ENVIRONMENT, local) as the environment, and
  # the request's trace id as the tag trace_id when traces are on (Tempo has the request).
  #
  # GlitchTip down costs a request nothing: an event is queued for Sentry's background worker (its
  # own threads, a bounded queue), sent with short timeouts, and dropped when it fails.
  module ErrorReports
    # The release: anfs-ui@<container.yml's version>, as Sentry names one (package@version)
    def self.release(version) = "#{UIKit.name}@#{version}"
    ENVIRONMENT = "local"

    module_function

    def enabled?(env = ENV) = !env["SENTRY_DSN"].to_s.strip.empty?

    # config.ru: Sentry configured and its Rack middleware used, when enabled; the middleware, or nil.
    # version: the ui's (container.yml); transport: a test's (Sentry's DummyTransport), sent at once.
    def install(builder, version:, env: ENV, transport: nil)
      return unless enabled?(env)

      configure(env:, version:, transport:)
      builder.use Sentry::Rack::CaptureExceptions
      Sentry::Rack::CaptureExceptions
    end

    def configure(env:, version:, transport: nil)
      require "sentry-ruby"
      Sentry.init do |c|
        c.dsn = env["SENTRY_DSN"].strip
        c.release = release(version) if version
        c.environment = env.fetch("SENTRY_ENVIRONMENT", "").then { it.empty? ? ENVIRONMENT : it }
        errors_only(c)
        test_transport(c, transport) if transport
      end
    end

    # Errors only: traces are OpenTelemetry's (Anfs::Telemetry), no PII, and no Net::HTTP or Redis
    # patches (the OTLP exporters' calls are no breadcrumbs of the request)
    def errors_only(config)
      config.send_default_pii = false
      config.traces_sample_rate = nil
      config.enabled_patches = []
      config.auto_session_tracking = false
      config.sdk_logger.level = ::Logger::WARN
    end

    # A test's transport, and the events sent at once (no background worker)
    def test_transport(config, transport)
      config.transport.transport_class = transport
      config.background_worker_threads = 0
    end

    # The error_handler's: the exception to GlitchTip, in the request's scope. Nothing when off.
    def capture(error)
      return unless defined?(Sentry) && Sentry.initialized?

      Sentry.capture_exception(error, tags: trace_tags)
    end

    # The request's trace id (Anfs::Telemetry's span), so the issue leads to its trace in Tempo
    def trace_tags
      return {} unless defined?(OpenTelemetry::Trace)

      context = OpenTelemetry::Trace.current_span.context
      context.valid? ? { trace_id: context.hex_trace_id } : {}
    end
  end
end
