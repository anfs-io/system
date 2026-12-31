# frozen_string_literal: true

module Views
  # anfs's rail (the toolkit's Views::Rail draws it): Admin's sections, or an organisation's.
  #
  # Admin's: Home on its own; Work (Spaces, where the person's work is, then each plugin's entries:
  # Items, Documents); Toolkit (every other kind, a plugin's too: pcm's Containers); a plugin's own
  # section; Observe (Events, Notifications, Telemetry, Recordings). The foot: Help (anfs-nqwgb 6,
  # core's docs). System, the machine's page (node, Tailscale, packages), is the fleet ui's now
  # (anfs-k61py).
  class AnfsMenu < Rail::Menu
    # The kinds that are Work's, not Toolkit's (anfs-qen3r), before the plugins' entries
    WORK = %w[spaces].freeze
    # A bell (Lucide's): Notifications' icon
    BELL = ["M10.268 21a2 2 0 0 0 3.464 0",
            "M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 " \
            "4.499-1.411 5.956-2.738 7.326"].freeze

    # A circle in a circle (Lucide's circle-dot): Recordings' icon
    RECORD = ["M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18", "M12 13a1 1 0 1 0 0-2 1 1 0 0 0 0 2"].freeze

    # nav: PluginNav (the plugins' entries, the request's path); show: the page's `show` (Layout);
    # hub: Help's sections, its children (Anfs::Help#contents, anfs-a4jut: one level); org: the
    # organisation the page is in (its own menu: anfs-ky0g6), nil for Admin's; space: the space
    # under its root the page is in (anfs/technical: anfs-r569a), whose pages its work's are;
    # catalog: the kinds its catalog lists (its polled ones when not given)
    # collections: Admin's sections are those (Anfs::Collections, anfs-0ha10) when it has any;
    # recordings: true, Observe has Recordings (ANFS_UI_RECORDING is not 0)
    def initialize(nav:, show:, hub: [], org: nil, space: nil, catalog: nil, collections: nil, recordings: false) # rubocop:disable Metrics/ParameterLists
      @recordings = recordings
      foot = [Rail::Entry.new(label: HelpPages::TITLE, href: Anfs::Help.path, key: "help", icon: :help,
                              children: hub.map { Rail::Entry.new(label: it.title, href: Anfs::Help.path(it.key)) })]
      home, sections = if org
                         [Rail::Entry.new(label: "Home", href: org.path, key: "org", icon: :home),
                          organization(nav, org, space || org.name, catalog || Anfs::CatalogFilters.kinds)]
                       else
                         [Rail::Entry.new(label: "Admin", href: Anfs::ADMIN, key: "overview", icon: :home),
                          collections.to_a.any? ? by_collection(nav, collections) : admin(nav.entries)]
                       end
      # A command's page is Events' (Layout.place_of)
      super(home:, sections:, foot:, path: nav.path, show:,
            place: (Layout.place_of(show) == :events ? "events" : nil))
    end

    private

    # An organisation's: its spaces, the plugins' pages under it (Items), its events, each the
    # page's space's (place: /anfs/technical/items in anfs/technical, else /anfs/items); then its
    # catalog, a kind each (the organisation's: its polled kinds, then the register's it lists)
    def organization(nav, org, place, catalog)
      work = [Rail::Entry.new(label: "Spaces", href: Anfs.place(place, "/spaces"), key: "org-spaces", icon: :spaces),
              *nav.organization_entries(place),
              Rail::Entry.new(label: "Events", href: Anfs.place(place, "/events"), key: "org-events", icon: :events)]
      entries = catalog.map do |key|
        Rail::Entry.new(label: Anfs::CatalogFilters.label(key), href: org.path(key), key: "org-#{key}",
                        icon: Rail::ICONS.key?(key.to_sym) ? key.to_sym : :dot)
      end
      [Rail::Section.new(key: :work, label: org.name, entries: work),
       Rail::Section.new(key: :catalog, label: "Catalog", entries:)]
    end

    def admin(plugin_entries)
      toolkit = Anfs::KINDS.keys - WORK
      Rail::Menu.sections(plugin_entries, first: { work: "Work", toolkit: "Toolkit" }, last: { observe: "Observe" },
                                          own: { work: Rail.kind_entries(WORK), toolkit: Rail.kind_entries(toolkit),
                                                 observe: observed })
    end

    # Admin's sections by collection (anfs-0ha10): each installed one in its order, labelled by it,
    # its overview first, then its kinds (a kind's tool's package's collection: Spaces wsm's,
    # Packages ppm's), its plugins' pages; Events and Telemetry, and whatever is in none, core's
    # (or the first's)
    def by_collection(nav, collections)
      fallback = collections.fallback
      kinds = Anfs::KINDS.values.group_by { collections.of_tool(it.tool) || fallback }
      pages = nav.collection_entries(collections).group_by { it.first || fallback }
      collections.map do |collection|
        key = collection.key
        Rail::Section.new(key: key.to_sym, label: collection.label,
                          entries: [overview(collection), *kind_entries(kinds[key]), *pages.fetch(key, []).map(&:last),
                                    *(key == fallback ? observed : [])])
      end
    end

    # Kinds' entries, Work's (Spaces) first
    def kind_entries(kinds) = Rail.kind_entries(kinds.to_a.map(&:key)).sort_by { WORK.include?(it.key) ? 0 : 1 }

    def overview(collection)
      Rail::Entry.new(label: "Overview", href: collection.path, key: "collection-#{collection.key}",
                      icon: collection.icon || :dot)
    end

    def observed
      [Rail::Entry.new(label: "Events", href: Events::PATH, key: "events", icon: :events),
       Rail::Entry.new(label: Notifications::TITLE, href: Notifications::PATH, key: "notifications", icon: BELL),
       Rail::Entry.new(label: "Telemetry", href: Telemetry.path, key: "telemetry", icon: :system),
       (Rail::Entry.new(label: Recordings::TITLE, href: Recordings::PATH, key: "recordings", icon: RECORD) if
         @recordings)].compact
    end
  end
end
