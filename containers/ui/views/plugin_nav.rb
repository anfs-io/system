# frozen_string_literal: true

module Views
  # The plugins' place in the layout (Work: anfs-xhlj S1 B) and their assets for the head. Work
  # opens the first plugin's first page; its count is the plugins' counts (Anfs::Plugin#count: what
  # waits on you), and on a phone it opens the page that count is of. A plugin's own entries are
  # its pages' tabs (Items: List, Board, Waiting on you).
  class PluginNav
    attr_reader :plugins

    def initialize(plugins: [], path: nil)
      @plugins = plugins.to_a
      @path = path.to_s
    end

    # Where Work goes: the first plugin's first page, nil when there is no plugin
    def home = plugins.first&.home

    # What waits, over every plugin's counted entries
    def count = counts.sum { |_, n| n }

    # The first counted entry with something in it (a phone's Work), or nil
    def counted = counts.find { |_, n| n.positive? }&.first&.path

    def stylesheets = plugins.select(&:stylesheet?).map { "/plugins/#{it.name}/plugin.css" }
    def scripts = plugins.select(&:script?).map { "/plugins/#{it.name}/index.js" }

    # Where the page's assets are: the ui's public/, each plugin's (Anfs::Assets)
    def asset_roots
      { "" => Anfs::Assets::UI_PUBLIC }.merge(plugins.to_h { ["/plugins/#{it.name}", it.public_dir] })
    end

    private

    def counts
      @counts ||= plugins.flat_map { |plugin| plugin.navs.select(&:count).map { [it, plugin.count(it)] } }
                         .select { |_, n| n.is_a?(Integer) }
    end
  end

  # Where a plugin's page says what its last action started: put one on the page
  # (Views::PluginFlash.new); a write's answer (plugin_act) replaces it. job nil: the subject has a command
  # running already.
  class PluginFlash < Phlex::HTML
    def initialize(job: nil, argv: nil)
      @job = job
      @argv = argv
    end

    def view_template
      div(id: "plugin-flash", class: "plugin-flash", role: "status", aria_live: "polite") do
        if @job
          plain "Running "
          a(href: "/commands/#{@job.id}") { code { @job.title } }
          plain ": the page updates when it ends."
        elsif @argv
          span(class: "tone-warn") { "Already running for this item: the page updates when it ends." }
        end
      end
    end
  end
end
