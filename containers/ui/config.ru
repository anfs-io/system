# frozen_string_literal: true

# In development the views are reloaded when they change, so an edit on the host shows on the
# next request. Only views/: app.rb and lib/ hold the store, the hub and the poller's threads,
# which a reload would orphan (for those: anfs ui restart; on hold, the container's pcm down ui &&
# pcm up ui), and every page says so while it is needed: Anfs::Stale.
if ENV["RACK_ENV"] == "development"
  require "phlex"
  require "rack/unreloader"
  # The toolkit (its views, ruby_ui's components) before the views (they subclass its classes), and
  # outside the reloader: loaded by a view, they would be taken for that view's classes and removed
  # when it reloads
  require_relative "lib/anfs/kit"
  Unreloader = Rack::Unreloader.new(subclasses: %w[Phlex::HTML], reload: true) { App.app }
  Unreloader.require(File.expand_path("views", __dir__))
end

require_relative "app"

# Traces to the telemetry stack, only when OTEL_EXPORTER_OTLP_ENDPOINT is set (compose.yml:
# ANFS_UI_OTLP_ENDPOINT); unset, nothing of OpenTelemetry is loaded. /up and /updates untraced.
Anfs::Telemetry.install(self)
# Errors to GlitchTip, only when SENTRY_DSN is set (compose.yml: ANFS_UI_SENTRY_DSN); unset, nothing of
# Sentry is loaded. Inside the traces' middleware, so an error names its request's trace.
Anfs::ErrorReports.install(self, version: App.opts[:stale]&.started_version)

# The bus is a dependency (container.yml depends:): unreachable or broken, the page says so and
# the lists are only reconciled.
# A job's preview (ANFS_UI_PREVIEW, a job's sandbox) never joins it: its pages say so, not that it
# is down, and the lists are only reconciled.
preview = Anfs::BusStatus.preview
App.opts[:bus_status].off(preview) if preview
bus = Anfs::Bus.new(config: Anfs::Bus::Config.from_env, status: App.opts[:bus_status]) unless preview
# An upgrade.* event: the settings plugin forgets what it read of the host's updates, its page and
# the banner are drawn again (anfs-x3638)
on_upgrade = lambda {
  settings = Anfs::Updates.plugin(App.opts[:plugins])
  next unless settings

  settings.changed!
  App.opts[:hub].changed(settings.key)
}
poller = Anfs::Poller.new(store: App.opts[:store], hub: App.opts[:hub], bus:, on_upgrade:).start
App.opts[:events] = poller.events
# The event log's files (compose.yml mounts the host's read-only at _ANFS_UI_EVENTS_DIR; on the host,
# its own), read once in the background: Events says so meanwhile, and shows them when read
events_dir = ENV.fetch("_ANFS_UI_EVENTS_DIR") do
  File.join(ENV.fetch("XDG_STATE_HOME", File.expand_path("~/.local/state")), "anfs", "events")
end
Thread.new do
  poller.events.load(events_dir)
  App.opts[:hub].changed("events")
end
# Re-read a tool's lists as soon as a command run from here has finished; a plugin forgets what it
# read, as do the ui's own pages (Home's wsm show: Anfs::RPC#cached), and its page is refreshed.
App.opts[:jobs] = Anfs::Jobs.new(hub: App.opts[:hub], on_finish: lambda { |owner|
  App.opts[:rpc].changed!
  owner.is_a?(Anfs::Plugin) ? owner.changed! : poller.nudge(owner.tool)
})

# Every kind's path (<noun>_path, path(record)), from the kinds register, before the app is frozen
App.record_paths!

app = defined?(Unreloader) ? Unreloader : App.freeze.app
# The Home's, each organisation's and each of their spaces' reads before anyone asks (Anfs::Warmup):
# the first page after a restart shows at once
Anfs::Warmup.start(app, paths: lambda {
  Anfs::Warmup.paths(App.opts[:organizations], spaces: -> { App.opts[:store].rows("spaces").map(&:space) })
})
run app
