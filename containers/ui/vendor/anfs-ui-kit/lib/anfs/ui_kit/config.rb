# frozen_string_literal: true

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
    Config = Data.define(:name, :brand, :service, :top, :root, :plugins_env) do
      def initialize(name: "anfs-ui", brand: "anfs", service: "ui", top: "/admin", root: Dir.pwd, # rubocop:disable Metrics/ParameterLists
                     plugins_env: "ANFS_UI_PLUGINS")
        super
      end

      # The app's own static files (its icons, its manifest), served before the toolkit's
      def public_dir = File.join(root, "public")
    end

    # The toolkit's own files: its static files (the scripts, styles, vendored Turbo, Stimulus and
    # mermaid) and Tailwind's entry
    ROOT = File.expand_path("../../..", __dir__)
    PUBLIC = File.join(ROOT, "public")
    ASSETS = File.join(ROOT, "assets")
    VIEWS = File.join(ROOT, "lib", "views")

    @config = Config.new

    class << self
      attr_reader :config

      def configure(**settings) = (@config = Config.new(**@config.to_h, **settings))

      def name = config.name
      def brand = config.brand
      def service = config.service
      def top = config.top
      def root = config.root

      # Where a page's static files are looked for, in order: the app's public/, then the toolkit's
      def public_dirs = [config.public_dir, PUBLIC].uniq.select { File.directory?(it) }
    end
  end
end
