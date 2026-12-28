# frozen_string_literal: true

require "securerandom"

module Anfs
  # The toolkit's settings, one set per process (each app is its own process): what an app is
  # called and where its own files are, which the shared parts read instead of naming anfs's ui.
  #
  #   Anfs::UIKit.configure(name: "fleet-ui", brand: "fleet", service: "fleet-ui", top: "",
  #                         root: __dir__, plugins_env: "ANFS_FLEET_PLUGINS")
  module UIKit
    # name: the app's name in its messages and its telemetry (anfs-ui); brand: the word in the top
    # bar and the title (anfs); service: its pcm container, which the stale banner's Restart takes
    # down and up (ui); top: where its pages that belong to no organisation are (anfs's ui: /admin;
    # an app with no organisations: ""); root: the app's directory (its container.yml, public/,
    # views/: Anfs::Stale, Anfs::Styles); plugins_env: the variable pcm lists the app's plugins in
    # (container.yml's plugins: <meta path>: ANFS_<FIRST>_PLUGINS)
    #
    # How it runs (anfs-0ha10): as a container through pcm (the default: the Restart is `pcm down`
    # then `pcm up` of its service, its version container.yml's), or natively as a user service
    # (native: true, anfs/ui: the Restart is restart_with, the toolkit API's methods, its words
    # restart_says, its log logs_says, and its version version_at's, a package.yml). settings_at:
    # where a person sets the app's settings, as the pages say it
    Config = Data.define(:name, :brand, :service, :top, :root, :plugins_env, :native, :restart_with,
                         :restart_says, :logs_says, :version_at, :settings_at) do
      def initialize(name: "anfs-ui", brand: "anfs", service: "ui", top: "/admin", root: Dir.pwd, # rubocop:disable Metrics/ParameterLists
                     plugins_env: "_ANFS_UI_PLUGINS", native: false, restart_with: nil, restart_says: nil,
                     logs_says: nil, version_at: nil, settings_at: nil)
        super
      end

      # The app's own static files (its icons, its manifest), served before the toolkit's
      def public_dir = File.join(root, "public")

      # The Restart's calls: the native app's own (restart_with), else its container's down and up
      def restart_calls
        restart_with || [{ method: "pcm.container.down", params: { container: service } },
                         { method: "pcm.container.up", params: { container: service } }]
      end

      # What a person runs to restart it, as a page says it
      def restart_command = restart_says || "pcm down #{service} && pcm up #{service}"

      # What a person runs when a gem the app needs is missing: natively its restart, which checks
      # the bundle first (anfs ui restart); a container's image built again, then up
      def rebuild_command = native ? restart_command : "pcm build #{service} && pcm up #{service}"

      # What a person runs to read its log, as a page says it
      def logs_command = logs_says || "pcm logs #{service}"

      # How long, in seconds, a page waits for it to answer again after a Restart before it says
      # what to run: a native restart is a service's stop and start (seconds), a container's down
      # and up minutes
      def restart_wait = native ? 60 : 180

      # Where its settings are set, as a page says it
      def settings = settings_at || "~/.config/anfs/tools/pcm/containers/#{service}/local.env"
    end

    # The toolkit's own files: its static files (the scripts, styles, vendored Turbo, Stimulus and
    # mermaid) and Tailwind's entry
    ROOT = File.expand_path("../../..", __dir__)
    PUBLIC = File.join(ROOT, "public")
    ASSETS = File.join(ROOT, "assets")
    VIEWS = File.join(ROOT, "lib", "views")

    @config = Config.new
    # This process, for a page to tell it from another (anfs-k8nhl): the page's served value
    # (Views::Shell), what the page updates send when they connect (Anfs::PageUpdates) and the
    # Restart's poll (Anfs::Restart#boot). Another process is a new version, or a restart.
    @boot = SecureRandom.hex(6)

    class << self
      attr_reader :config, :boot

      def configure(**settings) = (@config = Config.new(**@config.to_h, **settings))

      def name = config.name
      def brand = config.brand
      def service = config.service
      def top = config.top
      def root = config.root
      def native? = config.native

      # Whether this process runs in a container (podman's /run/.containerenv, docker's /.dockerenv):
      # every request then comes from its forwarder, never loopback (the guard, roda.rb)
      def in_container?(files = ["/run/.containerenv", "/.dockerenv"]) = files.any? { File.exist?(it) }

      # Where a page's static files are looked for, in order: the app's public/, then the toolkit's
      def public_dirs = [config.public_dir, PUBLIC].uniq.select { File.directory?(it) }
    end
  end
end
