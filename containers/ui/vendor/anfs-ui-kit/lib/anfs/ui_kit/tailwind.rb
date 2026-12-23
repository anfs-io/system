# frozen_string_literal: true

require "fileutils"

module Anfs
  module UIKit
    # An app's Tailwind CSS, built with Tailwind 4's standalone binary (the tailwindcss-ruby gem: no
    # Node) from the toolkit's assets/app.tailwind.css, plus the sources only known now: the
    # toolkit's views, the app's (its root), ruby_ui's components (the installed gem) and every
    # plugin the app's plugins variable lists (in the container, /plugins/<source>/<package>,
    # mounted at run time). An app's bin/tailwind is this:
    #
    #   Anfs::UIKit::Tailwind.exec(ARGV)   # [--watch] [--out FILE]; default Anfs::Styles.built
    module Tailwind
      module_function

      def exec(argv, env: ENV)
        require "tailwindcss/ruby"
        out = (index = argv.index("--out")) ? File.expand_path(argv.fetch(index + 1)) : Styles.built(env)
        command = [Tailwindcss::Ruby.executable, "-i", write_entry(out, env), "-o", out, "--minify"]
        command << "--watch=always" if argv.include?("--watch") # always: its stdin is no terminal in the container
        Kernel.exec(*command)
      end

      # The entry beside the output (<out>.entry.css), written; its path
      def write_entry(out, env)
        FileUtils.mkdir_p(File.dirname(out))
        entry = File.join(File.dirname(out), "#{File.basename(out, ".css")}.entry.css")
        File.write(entry, entry_css(Plugins.dirs(env)))
        entry
      end

      # The entry: the toolkit's styles, then every source Tailwind scans for classes
      def entry_css(plugins)
        gem_dir = File.join(Gem::Specification.find_by_name("ruby_ui").gem_dir, "lib", "ruby_ui")
        [%(@import "#{File.join(ASSETS, "app.tailwind.css")}";),
         *[VIEWS, UIKit.root, gem_dir, *plugins.map { File.expand_path(it) }].map { %(@source "#{it}";) }]
          .join("\n") << "\n"
      end
    end
  end
end
