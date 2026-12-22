# frozen_string_literal: true

module Views
  # Admin's Telemetry (anfs-mszto): where this ui's traces, request log and errors go, as its settings
  # say (Anfs::TelemetryStatus: the OTLP endpoint, whether a DSN is set, its host and project, never
  # its key), links to them in Grafana and GlitchTip, and a button that raises a test error (POST
  # /admin/telemetry/test-error, for a viewer who may act), to see one arrive, and one that makes a
  # slow request (POST /admin/telemetry/test-slow, SLOW_SECONDS), to see the slow-route alert fire.
  class Telemetry < Phlex::HTML
    PATH = "#{Anfs::ADMIN}/telemetry".freeze
    TEST_ERROR = "#{PATH}/test-error".freeze
    TEST_SLOW = "#{PATH}/test-slow".freeze
    SLOW_SECONDS = 3
    LINK = "font-medium text-primary underline-offset-4 hover:underline"

    # status: Anfs::TelemetryStatus; offer: whether the viewer may raise the test error
    def initialize(status:, offer: false)
      @status = status
      @offer = offer
    end

    def view_template
      div(id: "telemetry", class: "max-w-3xl") do
        header(class: "page-head") { h1 { "Telemetry" } }
        p(class: "mb-5 text-sm text-muted-foreground") do
          plain "Where this ui sends its traces, its request log and its errors. Each is off until its " \
                "setting is set in the ui's settings (~/.config/pcm/containers/ui/local.env), then "
          code { "pcm down ui && pcm up ui" }
          plain "."
        end
        section(class: "grid grid-cols-1 gap-3 sm:grid-cols-2") do
          traces
          errors
        end
        test_error
        test_slow
      end
    end

    private

    def traces
      card("Traces and the request log", @status.traces?) do
        if @status.traces?
          row("Collector", @status.otlp_endpoint)
          row("Service", @status.service)
          links([["Traces in Grafana", @status.traces_url], ["Request log in Grafana", @status.logs_url]])
        else
          off("ANFS_UI_OTLP_ENDPOINT", "http://host.containers.internal:4318, with pcm up telemetry")
        end
      end
    end

    def errors
      card("Errors", @status.errors?) do
        if @status.errors?
          row("GlitchTip", @status.dsn_host)
          row("Project", @status.dsn_project)
          row("Release", @status.release || "unknown")
          row("Environment", @status.environment)
          links([["Issues in GlitchTip", @status.glitchtip_url]])
        elsif @status.dsn_invalid
          p(class: "tone-bad m-0 text-sm") { "ANFS_UI_SENTRY_DSN is set but is not a DSN: errors are not sent." }
        else
          off("ANFS_UI_SENTRY_DSN", "the CONTAINER_DSN of pcm bind glitchtip, with pcm up glitchtip")
        end
      end
    end

    def card(title, on, &)
      render RubyUI::Card.new(class: "telemetry-card rounded-lg px-4 py-3 shadow-xs") do
        div(class: "mb-2 flex items-baseline justify-between") do
          h2(class: "m-0 text-sm font-semibold") { title }
          span(class: "text-xs font-medium #{on ? "tone-good" : "text-muted-foreground"}") { on ? "On" : "Off" }
        end
        dl(class: "m-0 grid grid-cols-[max-content_1fr] gap-x-3 gap-y-1 text-sm", &)
      end
    end

    def row(name, value)
      dt(class: "text-muted-foreground") { name }
      dd(class: "m-0 [overflow-wrap:anywhere]") { code { value } }
    end

    def off(setting, hint)
      dt(class: "text-muted-foreground") { "Setting" }
      dd(class: "m-0") { code { setting } }
      dt(class: "text-muted-foreground") { "On this machine" }
      dd(class: "m-0 [overflow-wrap:anywhere]") { hint }
    end

    def links(pairs)
      pairs = pairs.select(&:last)
      return if pairs.empty?

      dt(class: "text-muted-foreground") { "Open" }
      dd(class: "m-0 flex flex-wrap gap-x-3") do
        pairs.each { |label, href| a(href:, class: LINK, target: "_blank", rel: "noopener") { label } }
      end
    end

    def test_error
      render TelemetryTrial.new("test-error", "Test error", TEST_ERROR, "Raise a test error", offer: @offer) do
        plain "Raises "
        code { Anfs::TelemetryTestError.name }
        plain ": the request's trace is marked an error, and GlitchTip gets the issue with its stack trace."
      end
    end

    def test_slow
      render TelemetryTrial.new("test-slow", "Slow request", TEST_SLOW, "Make a slow request", offer: @offer) do
        plain "Answers after #{SLOW_SECONDS} seconds: over the slow-route alert's threshold, when the " \
              "telemetry stack's alerts are on."
      end
    end
  end

  # One of Telemetry's trials: a section with a button that posts to its action (a plain post, no
  # Turbo: the answer is shown whole, the failure page for the test error), for a viewer who may act
  class TelemetryTrial < Phlex::HTML
    def initialize(id, title, action, button, offer:)
      @id = id
      @title = title
      @action = action
      @button = button
      @offer = offer
    end

    def view_template(&)
      section(id: @id, class: "mt-6") do
        h2(class: "mb-1 text-sm font-semibold") { @title }
        p(class: "mb-3 text-sm text-muted-foreground", &)
        if @offer
          form(method: "post", action: @action, class: @id, data: { turbo: "false" }) do
            input(type: "hidden", name: "_csrf", value: context[:app]&.csrf_token)
            render(RubyUI::Button.new(type: :submit, variant: :outline, size: :sm)) { @button }
          end
        else
          p(class: "text-sm") { "Only from this machine, or with ANFS_UI_REMOTE_ACTIONS=1." }
        end
      end
    end
  end
end
