# frozen_string_literal: true

require "json"
require "uri"

module Anfs
  # What System's Telemetry raises on purpose (POST /admin/system/telemetry/test-error): its own class, so
  # GlitchTip groups the test errors as one issue, apart from real ones
  class TelemetryTestError < StandardError; end

  # Where this ui's signals go, as System's Telemetry shows it (anfs-mszto), from its environment:
  # traces and the request log (OTEL_EXPORTER_OTLP_ENDPOINT), errors (SENTRY_DSN: only whether it is
  # set, its host and its project, never its key), the release and environment they are tagged
  # with, and where a browser finds them: Grafana (ANFS_UI_GRAFANA_URL) and GlitchTip
  # (ANFS_UI_GLITCHTIP_URL).
  # The ui's own dashboard in Grafana (anfs/telemetry's dashboards/anfs/anfs-ui.json, uid anfs-ui)
  GRAFANA_DASHBOARD = "/d/anfs-ui/anfs-ui"

  TelemetryStatus = Data.define(:otlp_endpoint, :dsn_host, :dsn_project, :dsn_invalid, :service,
                                :environment, :release, :grafana_url, :glitchtip_url) do
    def self.from_env(env, version: nil)
      new(otlp_endpoint: present(env["OTEL_EXPORTER_OTLP_ENDPOINT"]), **dsn_fields(present(env["SENTRY_DSN"])),
          service: env.fetch("OTEL_SERVICE_NAME", "anfs-ui"),
          environment: present(env["SENTRY_ENVIRONMENT"]) || ErrorReports::ENVIRONMENT,
          release: (format(ErrorReports::RELEASE, version) if version),
          grafana_url: url(env["ANFS_UI_GRAFANA_URL"]), glitchtip_url: url(env["ANFS_UI_GLITCHTIP_URL"]))
    end

    def self.present(value) = value.to_s.strip.then { it.empty? ? nil : it }

    def self.dsn_fields(dsn)
      host, project = dsn_parts(dsn.to_s)
      { dsn_host: host, dsn_project: project, dsn_invalid: !dsn.nil? && host.nil? }
    end

    # A DSN's host (with its port) and project id; its key (the userinfo) is never kept
    def self.dsn_parts(dsn)
      return [nil, nil] if dsn.empty?

      uri = URI.parse(dsn)
      return [nil, nil] unless uri.is_a?(URI::HTTP) && uri.host && uri.user

      [[uri.host, (uri.port unless uri.port == uri.default_port)].compact.join(":"), uri.path.split("/").last]
    rescue URI::InvalidURIError
      [nil, nil]
    end

    # Only an http(s) URL is linked to
    def self.url(value)
      value = value.to_s.strip
      value if value.match?(%r{\Ahttps?://[^\s"'<>]+\z})
    end

    # System's tiles to the telemetry stack's own pages (a new tab), each when its URL is set: the
    # ui's dashboard, Grafana's home (every dashboard, Explore), GlitchTip's issues
    def tiles
      grafana = grafana_url&.chomp("/")
      [(["ui dashboard", "Requests, latency and errors in Grafana", "#{grafana}#{GRAFANA_DASHBOARD}"] if grafana),
       (["Grafana", "Dashboards, traces and logs", grafana_url] if grafana),
       (["GlitchTip", "Errors from the ui and the stack", glitchtip_url] if glitchtip_url)].compact
    end

    def traces? = !otlp_endpoint.nil?
    def errors? = !dsn_host.nil?

    # Grafana's Explore: the ui's traces in Tempo, and its request log in VictoriaLogs (the
    # datasources anfs/telemetry provisions, uids tempo and victorialogs), the last hour
    def traces_url = explore("tempo", "tempo", %({resource.service.name="#{service}"}), queryType: "traceql")
    def logs_url = explore("victorialogs", "victoriametrics-logs-datasource", %(service.name:"#{service}"))

    private

    def explore(uid, type, query, **extra)
      return unless grafana_url

      pane = { datasource: uid, range: { from: "now-1h", to: "now" },
               queries: [{ refId: "A", datasource: { type:, uid: }, query:, **extra }] }
      "#{grafana_url.chomp("/")}/explore?schemaVersion=1&panes=#{URI.encode_www_form_component(JSON.generate(a: pane))}"
    end
  end
end
