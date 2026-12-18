# frozen_string_literal: true

require "digest"
require "json"

module Anfs
  # The page's scripts and stylesheets by their content (anfs-oyg9s): a path with ?v=<digest> (the
  # layout's script and link tags), and an import map that sends every module's import (app.js's
  # "./controllers/…", a controller's "../prefs.js", a plugin's "/app.js") to its versioned URL. A
  # file that changes is a new URL, so a browser never runs a module it kept from an earlier ui with
  # one it fetched from this one (core/ui 0.18: a kept local_time.js without dayStyle failed the
  # whole module graph, and with it every control the page's script drives). The unversioned files
  # are served no-cache (app.rb) as well.
  #
  # roots: { url prefix => directory }, "" the ui's public/, "/plugins/<name>" a plugin's. A digest
  # is read again only when the file's size or time changes (development edits them).
  module Assets
    UI_PUBLIC = File.expand_path("../../public", __dir__)
    MUTEX = Mutex.new
    @digests = {}

    module_function

    # A path as the page links it: with its content's digest, or as it is when there is no such file
    def path(url, roots = { "" => UI_PUBLIC })
      file = file(url, roots)
      file ? "#{url}?v=#{digest(file)}" : url
    end

    # A stylesheet that @imports others (styles.css imports app.css): its digest covers them too, so
    # a change to app.css is a new URL, and a tracked link reloads the page on the next Turbo visit
    # (core/ui 0.25: a Turbo visit kept the old app.css, and the new rail drew unstyled).
    def bundle(url, imports, roots = { "" => UI_PUBLIC })
      files = [url, *imports].filter_map { file(it, roots) }
      return url if files.empty?

      "#{url}?v=#{Digest::SHA256.hexdigest(files.map { digest(it) }.join)[0, 10]}"
    end

    # Every module under the roots, by its path: { "/app.js" => "/app.js?v=…" }
    def imports(roots = { "" => UI_PUBLIC })
      roots.flat_map do |prefix, dir|
        Dir[File.join(dir, "**", "*.js")].map do |file|
          url = "#{prefix}/#{file.delete_prefix("#{dir}/")}"
          [url, "#{url}?v=#{digest(file)}"]
        end
      end.to_h
    end

    # The import map's JSON, safe inside a <script> (no "</")
    def importmap(roots = { "" => UI_PUBLIC }) = JSON.generate({ imports: imports(roots) }).gsub("<", "\\u003c")

    def file(url, roots)
      prefix, dir = roots.select { |p, _| url.start_with?("#{p}/") }.max_by { |p, _| p.size }
      return unless dir

      file = File.expand_path(url.delete_prefix(prefix).delete_prefix("/"), dir)
      file if file.start_with?("#{dir}/") && File.file?(file)
    end

    def digest(file)
      stat = File.stat(file)
      key = [stat.size, stat.mtime.to_f]
      MUTEX.synchronize do
        cached = @digests[file]
        next cached.last if cached&.first == key

        Digest::SHA256.file(file).hexdigest[0, 10].tap { @digests[file] = [key, it] }
      end
    end
  end
end
