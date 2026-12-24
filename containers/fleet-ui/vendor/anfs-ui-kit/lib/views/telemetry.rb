# frozen_string_literal: true

module Views
  # Where the collector and the DSN are from the app: podman's host in a container, loopback
  # natively (anfs-0ha10)
  module TelemetryHints
    module_function

    def otlp = "http://#{Anfs::UIKit.native? ? "127.0.0.1" : "host.containers.internal"}:4318, with pcm up telemetry"
    def dsn = "the #{"CONTAINER_" unless Anfs::UIKit.native?}DSN of pcm bind glitchtip, with pcm up glitchtip"
  end

  # An app's Telemetry (anfs-mszto; at <top>/telemetry: anfs's ui /admin/telemetry, the fleet's
  # /telemetry): where this app's traces, request log and errors go, as its settings say
  # (Anfs::TelemetryStatus: the OTLP endpoint, whether a DSN is set, its host and project, never its
  # key), links to them in Grafana and GlitchTip, and a button that raises a test error (POST
  # TEST_ERROR, for a viewer who may act), to see one arrive, and one that makes a slow request (POST
  # TEST_SLOW, SLOW_SECONDS), to see the slow-route alert fire.
  class Telemetry < Phlex::HTML
    def self.path = "#{Anfs::UIKit.top}/telemetry"
    def self.test_error = "#{path}/test-error"
    def self.test_slow = "#{path}/test-slow"
    SLOW_SECONDS = 3
    LINK = "font-medium text-primary underline-offset-4 hover:underline"

    # status: Anfs::TelemetryStatus; offer: whether the viewer may raise the test error; parent: the
    # crumb above it ([label, href]), or nil
    def initialize(status:, offer: false, parent: nil)
      @status = status
      @offer = offer
      @parent = parent
    end

    def view_template
      div(id: "telemetry", class: "max-w-3xl") do
        render Crumbs.new(trail: [@parent, ["Telemetry", nil]].compact) if @parent
        header(class: "page-head") { h1 { "Telemetry" } }
        p(class: "mb-5 text-sm text-muted-foreground") do
          plain "Where this ui sends its traces, its request log and its errors. Each is off until its " \
                "setting is set in its settings (#{Anfs::UIKit.config.settings}), then "
          code { Failure.restart }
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
          off("ANFS_UI_OTLP_ENDPOINT", TelemetryHints.otlp)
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
          off("ANFS_UI_SENTRY_DSN", TelemetryHints.dsn)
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
      render TelemetryTrial.new("test-error", "Test error", self.class.test_error, "Raise a test error",
                                offer: @offer) do
        plain "Raises "
        code { Anfs::TelemetryTestError.name }
        plain ": the request's trace is marked an error, and GlitchTip gets the issue with its stack trace."
      end
    end

    def test_slow
      render TelemetryTrial.new("test-slow", "Slow request", self.class.test_slow, "Make a slow request",
                                offer: @offer) do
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

  # System's "The ui's performance" (anfs-z1jkv's tiles, from an organisation's Home: they are the
  # machine's): the ui's dashboard, Grafana and GlitchTip, each a tile opening it in a new tab when its
  # URL is set (Anfs::TelemetryStatus#tiles), then Telemetry, this ui's own page of where they go
  class TelemetryTiles < Phlex::HTML
    TILE = "flex min-h-16 flex-col justify-center rounded-lg border border-border bg-background px-4 py-3 " \
           "shadow-xs hover:border-ring hover:no-underline"
    MUTED = "text-muted-foreground"

    # tiles: [[label, note, url]] (Anfs::TelemetryStatus#tiles)
    def initialize(tiles:)
      @tiles = tiles
    end

    def view_template
      section(id: "performance", aria_label: "The ui's performance", class: "mb-7") do
        h2(class: "mb-2 text-sm font-semibold") { "The ui's performance" }
        div(class: "grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4") do
          @tiles.each { |label, note, href| outside(label, note, href) }
          a(href: Telemetry.path, class: "telemetry-tile #{TILE}") do
            span(class: "font-medium") { "Telemetry" }
            span(class: "truncate text-xs #{MUTED}") { "What is on, where it goes, the test error" }
          end
        end
      end
    end

    private

    def outside(label, note, href)
      a(href:, target: "_blank", rel: "noopener noreferrer", class: TILE) do
        span(class: "flex items-center gap-2") do
          span(class: "font-medium") { label }
          external
          span(class: "sr-only") { "(opens in a new tab)" }
        end
        span(class: "truncate text-xs #{MUTED}") { note }
      end
    end

    # Lucide's external-link
    def external
      svg(class: "size-3.5 #{MUTED}", viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2",
          stroke_linecap: "round", stroke_linejoin: "round", aria_hidden: "true") do |s|
        s.path(d: "M15 3h6v6")
        s.path(d: "M10 14 21 3")
        s.path(d: "M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6")
      end
    end
  end
end
