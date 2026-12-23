# frozen_string_literal: true

module Anfs
  # The ui's Tailwind CSS (bin/tailwind builds it, the app serves it at /tailwind.css, the layout
  # links it with its version so Turbo reloads the page when it changes): built at start (bin/serve)
  # into a file outside /app, which the container mounts read-only; else the one a release image
  # built (public/tailwind.css, without the plugins, which are only mounted when it runs); else none
  # (the page has app.css alone).
  #
  # In development bin/serve keeps a watcher running, but a watcher in the podman machine on macOS
  # never hears an edit made on the host (no inotify across the mount), so a page also rebuilds it
  # first when a source is newer than the build (refresh): an edit's classes are there on its next
  # page, as rack-unreloader's views are.
  module Styles
    # The app's sources (its root's: Anfs::UIKit.root) and the toolkit's own views and assets
    APP_SOURCES = %w[views lib assets app.rb plugin_routes.rb organization_routes.rb].freeze
    MUTEX = Mutex.new

    module_function

    def built(env = ENV)
      env.fetch("ANFS_UI_TAILWIND_CSS") { File.join(env.fetch("TMPDIR", "/tmp"), UIKit.name, "tailwind.css") }
    end

    def fallback = File.join(UIKit.root, "public", "tailwind.css")

    def sources = [*APP_SOURCES.map { File.join(UIKit.root, it) }, UIKit::VIEWS, UIKit::ASSETS]

    # The file to serve, or nil
    def file(env = ENV) = [built(env), fallback].find { File.file?(it) }

    # The layout's link: /tailwind.css with its version, or nil when there is none
    def href(env = ENV)
      refresh(env) if env["RACK_ENV"] == "development"
      (file = file(env)) && "/tailwind.css?v=#{File.mtime(file).to_i}"
    end

    # Rebuilds when a source (the ui's, a plugin's) is newer than the build; one at a time, and a
    # failed build is not retried until a source changes again
    def refresh(env = ENV)
      newest = newest(sources + Plugins.dirs(env))
      MUTEX.synchronize do
        out = built(env)
        next if newest <= [File.file?(out) ? File.mtime(out).to_f : 0, @tried.to_f].max

        @tried = newest
        system({ "ANFS_UI_TAILWIND_CSS" => out }, File.join(UIKit.root, "bin", "tailwind"), out: File::NULL, err: File::NULL)
      end
    end

    def newest(paths)
      files = paths.flat_map { File.directory?(it) ? Dir[File.join(it, "**", "*.{rb,css,js}")] : [it] }
      files.filter_map { File.mtime(it).to_f if File.file?(it) }.max || 0
    end
  end
end
