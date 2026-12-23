# frozen_string_literal: true

require "digest"
require "json"

module Anfs
  # The page's scripts and stylesheets by their content (anfs-oyg9s): a path with ?v=<digest> (the
  # layout's script and link tags), and an import map that sends every module's import (app.js's
  # "./controllers/…", a controller's "../prefs.js", a plugin's "/app.js") to its versioned URL. A
  # file that changes is a new URL, so a browser never runs a module it kept from an earlier ui with
  # one it fetched from this one (anfs/ui 0.18: a kept local_time.js without dayStyle failed the
  # whole module graph, and with it every control the page's script drives). The unversioned files
  # are served no-cache (app.rb) as well.
  #
  # roots: { url prefix => directory, or directories looked in in order }, "" the app's public/ then
  # the toolkit's (Anfs::UIKit.public_dirs), "/plugins/<name>" a plugin's. A digest is read again
  # only when the file's size or time changes (development edits them).
  module Assets
    MUTEX = Mutex.new
    @digests = {}

    module_function

    def default_roots = { "" => UIKit.public_dirs }

    # A path as the page links it: with its content's digest, or as it is when there is no such file
    def path(url, roots = default_roots)
      file = file(url, roots)
      file ? "#{url}?v=#{digest(file)}" : url
    end

    # A stylesheet that @imports others (styles.css imports app.css): its digest covers them too, so
    # a change to app.css is a new URL, and a tracked link reloads the page on the next Turbo visit
    # (anfs/ui 0.25: a Turbo visit kept the old app.css, and the new rail drew unstyled).
    def bundle(url, imports, roots = default_roots)
      files = [url, *imports].filter_map { file(it, roots) }
      return url if files.empty?

      "#{url}?v=#{Digest::SHA256.hexdigest(files.map { digest(it) }.join)[0, 10]}"
    end

    # Every module under the roots, by its path: { "/app.js" => "/app.js?v=…" }
    def imports(roots = default_roots)
      roots.flat_map do |prefix, dirs|
        # the first directory's file wins, as file finds it: the later ones' first, then overwritten
        Array(dirs).reverse.flat_map do |dir|
          Dir[File.join(dir, "**", "*.js")].map do |file|
            url = "#{prefix}/#{file.delete_prefix("#{dir}/")}"
            [url, "#{url}?v=#{digest(file)}"]
          end
        end
      end.to_h
    end

    # The import map's JSON, safe inside a <script> (no "</")
    def importmap(roots = default_roots) = JSON.generate({ imports: imports(roots) }).gsub("<", "\\u003c")

    def file(url, roots)
      prefix, dirs = roots.select { |p, _| url.start_with?("#{p}/") }.max_by { |p, _| p.size }
      return unless dirs

      Array(dirs).each do |dir|
        file = File.expand_path(url.delete_prefix(prefix).delete_prefix("/"), dir)
        return file if file.start_with?("#{dir}/") && File.file?(file)
      end
      nil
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
