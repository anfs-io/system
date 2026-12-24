# frozen_string_literal: true

module Views
  # The plugins' place in the layout (Work: anfs-xhlj S1 B) and their assets for the head. Work
  # opens the first plugin's first page; its count is the plugins' counts (Anfs::Plugin#count: what
  # waits on you), and on a phone it opens the page that count is of. Its navs are the rail's
  # entries (entries: Views::Rail's menu, anfs-nqwgb 2): where each says, with its children; a plugin
  # whose navs name no section is one entry in Work, its label, its first page, the other navs (and
  # the first's children) its children, as the rail showed it before.
  class PluginNav
    attr_reader :plugins, :path

    def initialize(plugins: [], path: nil)
      @plugins = plugins.to_a
      @path = path.to_s
    end

    # Where Work goes: the first plugin's first page (in Admin, as every path here: Anfs.place), of
    # the plugins with pages (one that only declares kinds, pcm's, has none); nil when there is none
    def home = (found = plugins.find { it.navs.any? }&.home) && at(found)

    # The top bar's search box: the first plugin's that declares one (Anfs::Plugin#search), or nil
    def search
      found = plugins.lazy.filter_map { it.search if it.respond_to?(:search) }.first
      found&.with(path: at(found.path))
    end

    # The search box in an organisation: a plugin's whose search is one of its organisation pages,
    # under /<org> (or a space's in it: its id); nil when none is
    def organization_search(org)
      plugins.each do |plugin|
        next unless plugin.respond_to?(:search) && (found = plugin.search)
        next unless plugin.respond_to?(:organization_page?) && plugin.organization_page?(found.path.split("/")[1])

        return found.with(path: Anfs.place(org, found.path))
      end
      nil
    end

    # What waits, over every plugin's counted entries
    def count = counts.sum { |_, n| n }

    # The first counted entry with something in it (a phone's Work), or nil
    def counted = (found = counts.find { |_, n| n.positive? }&.first&.path) && at(found)

    def stylesheets = plugins.select(&:stylesheet?).map { "/plugins/#{it.name}/plugin.css" }
    def scripts = plugins.select(&:script?).map { "/plugins/#{it.name}/index.js" }

    # Where the page's assets are: the app's public/ and the toolkit's, each plugin's (Anfs::Assets)
    def asset_roots
      Anfs::Assets.default_roots.merge(plugins.to_h { ["/plugins/#{it.name}", it.public_dir] })
    end

    # An organisation's rail entries (anfs-ky0g6): each plugin's navs under its organisation pages
    # (Anfs::Plugin#organization_pages), every path under /<org>, or a space's in it (org: its id,
    # anfs/technical: anfs-r569a); no counts (they are every organisation's)
    def organization_entries(org)
      plugins.flat_map do |plugin|
        next [] unless plugin.respond_to?(:organization_entries)

        plugin.organization_entries.map { org_entry(plugin, it, org) }
      end
    end

    # The first organisation page of the plugins under /<org> (a phone's Work), or nil
    def organization_home(org) = organization_entries(org).first&.href

    # [[section, Rail::Entry]], the plugins' in their order; none for a plugin of kinds alone (pcm's:
    # its kinds are the app's entries)
    def entries
      plugins.flat_map do |plugin|
        next [] if plugin.entries.empty? && plugin.kinds.any?
        next [[:work, single(plugin)]] unless plugin.sectioned?

        plugin.entries.map { [it.section || :work, entry(plugin, it)] }
      end
    end

    # [[collection key, Rail::Entry]] (anfs-0ha10): each plugin's entries, every one of them (its
    # sections are the collection's now), in the collection its directory is in
    # (Anfs::Collections#of_dir; nil: in none the app was told of)
    def collection_entries(collections)
      plugins.flat_map do |plugin|
        next [] if plugin.entries.empty? && plugin.kinds.any?

        key = collections.of_dir(plugin.dir)
        (plugin.sectioned? ? plugin.entries.map { entry(plugin, it) } : [single(plugin)]).map { [key, it] }
      end
    end

    # The plugins in a collection (its key; nil: those in none)
    def plugins_in(collections, key) = plugins.select { collections.of_dir(it.dir) == key }

    private

    # A plugin's path in Admin: /admin/items
    def at(path) = Anfs.place(nil, path)

    # A plugin whose navs name no section: one entry, its first page, the rest under it
    def single(plugin)
      first, *rest = plugin.entries
      return Rail::Entry.new(label: plugin.label, href: at(plugin.home), key: plugin.key, icon: :work) unless first

      Rail::Entry.new(label: plugin.label, href: at(plugin.home), key: plugin.key, icon: first.icon || :work,
                      count: plugin.count(first), children: [*plugin.children(first), *rest].map { entry(plugin, it) })
    end

    def entry(plugin, nav)
      Rail::Entry.new(label: nav.label, href: at(nav.path), key: (plugin.key if nav.path == plugin.home),
                      icon: nav.icon || :work, count: plugin.count(nav),
                      children: plugin.children(nav).map { entry(plugin, it) })
    end

    def org_entry(plugin, nav, org)
      Rail::Entry.new(label: nav.label, href: Anfs.place(org, nav.path), key: (plugin.key if nav.path == plugin.home),
                      icon: nav.icon || :work,
                      children: plugin.children(nav).select { plugin.organization_page?(it.path.to_s.split("/")[1]) }
                                      .map { org_entry(plugin, it, org) })
    end

    def counts
      @counts ||= plugins.flat_map { |plugin| plugin.navs.select(&:count).map { [it, plugin.count(it)] } }
                         .select { |_, n| n.is_a?(Integer) }
    end
  end

  # Where a plugin's page says what its last action started: put one on the page
  # (Views::PluginFlash.new); a write's answer (plugin_act) replaces it. job nil: the subject has a command
  # running already.
  class PluginFlash < Phlex::HTML
    def initialize(job: nil, request: nil)
      @job = job
      @request = request
    end

    def view_template
      div(id: "plugin-flash", class: "plugin-flash", role: "status", aria_live: "polite") do
        if @job
          plain "Running "
          a(href: "/commands/#{@job.id}") { code { @job.title } }
          plain ": the page updates when it ends."
        elsif @request
          span(class: "tone-warn") { "Already running for this item: the page updates when it ends." }
        end
      end
    end
  end
end
