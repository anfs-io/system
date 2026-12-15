# frozen_string_literal: true

module Views
  # The plugins' entries in the nav (after the kinds, before Events and Activity), and their
  # assets for the layout's head. The entry whose path is the longest prefix of this page's is the
  # current one; an entry's count (Anfs::Plugin#count) is shown beside it when it is not zero.
  class PluginNav < Phlex::HTML
    attr_reader :plugins

    def initialize(plugins: [], path: nil)
      @plugins = plugins.to_a
      @path = path.to_s
    end

    def view_template
      entries.each do |plugin, nav|
        a(href: nav.path, class: "plugin-nav #{Layout::LINK}", **(nav == here ? { aria_current: "page" } : {})) do
          plain nav.label
          count = plugin.count(nav)
          if count.is_a?(Integer) && count.positive?
            span(class: "count ml-1.5 rounded-full bg-warning px-1.5 text-xs font-semibold text-warning-foreground") do
              count.to_s
            end
          end
        end
      end
    end

    def stylesheets = plugins.select(&:stylesheet?).map { "/plugins/#{it.name}/plugin.css" }
    def scripts = plugins.select(&:script?).map { "/plugins/#{it.name}/index.js" }

    private

    def entries = @entries ||= plugins.flat_map { |plugin| plugin.navs.map { [plugin, it] } }

    def here
      entries.map(&:last).select { @path == it.path || @path.start_with?("#{it.path}/") }.max_by { it.path.size }
    end
  end

  # Where a plugin's page says what its last action started: put one on the page
  # (Views::PluginFlash.new); POST <prefix>/action replaces it. job nil: the subject has a command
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
          a(href: "/jobs/#{@job.id}") { code { @job.title } }
          plain ": the page updates when it ends."
        elsif @argv
          span(class: "tone-warn") { "Already running for this item: see Activity." }
        end
      end
    end
  end
end
