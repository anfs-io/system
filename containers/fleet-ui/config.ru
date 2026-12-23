# frozen_string_literal: true

# In development the views are reloaded when they change (only views/: app.rb and lib/ hold the
# store, the hub and the lister's threads; for those: pcm down fleet-ui && pcm up fleet-ui, and
# every page says so while it is needed: Anfs::Stale).
if ENV["RACK_ENV"] == "development"
  require "phlex"
  require "rack/unreloader"
  # The toolkit before the views (they subclass its classes), outside the reloader
  require_relative "lib/kit"
  Unreloader = Rack::Unreloader.new(subclasses: %w[Phlex::HTML], reload: true) { App.app }
  Unreloader.require(File.expand_path("views", __dir__))
end

require_relative "app"

# Traces and errors, only when their settings are set (the toolkit's; README: Telemetry)
Anfs::Telemetry.install(self)
Anfs::ErrorReports.install(self, version: App.opts[:stale]&.started_version)

# The kinds listed at start, then every while, and again when a command run from here ends: through
# the toolkit API alone (no bus)
lister = Anfs::Lister.new(store: App.opts[:store], hub: App.opts[:hub], rpc: App.opts[:rpc]).start
App.opts[:jobs] = Anfs::Jobs.new(hub: App.opts[:hub], on_finish: lambda { |owner|
  App.opts[:rpc].changed!
  owner.is_a?(Anfs::Plugin) ? owner.changed! : lister.nudge(owner.tool)
})

run defined?(Unreloader) ? Unreloader : App.freeze.app
