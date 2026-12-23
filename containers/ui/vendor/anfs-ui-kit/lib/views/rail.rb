# frozen_string_literal: true

module Views
  # The rail (anfs-wcnh2; anfs-nqwgb 1-2, after Cloudflare's dashboard and Tailscale's console): on a
  # desktop the places as icons down the far left, each with its tooltip to its right; hovered (after
  # OPEN_DELAY, public/rail.js) or with the keyboard's focus in it, a labelled menu over the page (no
  # reflow: the rail is fixed, the body keeps its 3.5rem), its entries in sections and an entry's
  # children a tree under it, the current page's branch open. Leaving it closes it after a grace;
  # Esc closes it until the pointer or the focus leaves. Never on a phone (its tab bar).
  #
  # The sections are the app's (Rail::Menu): anfs's ui's Home on its own, Work (Spaces, then each
  # plugin's entries: Items, Documents), Toolkit (every other kind), a plugin's own section, Observe
  # (Events, Telemetry). The foot, pinned at the lower left while the body scrolls: anfs's Help.
  class Rail < Phlex::HTML
    # The sections an app usually has, in their order; a plugin's own goes after Toolkit, labelled by
    # its name
    SECTIONS = { work: "Work", toolkit: "Toolkit", observe: "Observe" }.freeze
    # Toolkit's kinds in the order they are used (anfs-nqwgb 2); a kind not named here goes last
    KINDS = %w[packages containers images machines sources stacks repos skills].freeze

    # The kinds as entries (keys: those; else all), in KINDS' order
    def self.kind_entries(keys = nil)
      list = keys ? Anfs::KINDS.values_at(*keys).compact : Anfs::KINDS.values
      list.sort_by { KINDS.index(it.key) || KINDS.size }.map do |kind|
        Entry.new(label: kind.label, href: kind.path, key: kind.key, icon: kind.key.to_sym)
      end
    end

    # An entry: its page (href), key (what the page's `show` is: a kind's key, plugin:<name>), icon
    # (ICONS' name or path data), its own count (nil none) and children (Entries)
    Entry = Data.define(:label, :href, :key, :icon, :count, :children) do
      def initialize(label:, href:, key: nil, icon: nil, count: nil, children: []) # rubocop:disable Metrics/ParameterLists
        super(label:, href:, key:, icon:, count: count.is_a?(Integer) && count.positive? ? count : nil, children:)
      end

      # Its count and its children's, all the way down
      def total = (count || 0) + children.sum(&:total)

      def walk = [self, *children.flat_map(&:walk)]

      # The path it is at, without a query
      def at = href.to_s.split("?", 2).first
    end
    Section = Data.define(:key, :label, :entries)

    # The rail's entries, and which is current: home (an Entry), sections (Sections, those with no
    # entries left out) and foot (Entries pinned at the lower left); path: the request's; show: the
    # page's `show` (the layout's), which names the current entry when no href is at the path;
    # place: the key of the entry a page with neither is under (a command's page: Events)
    class Menu
      attr_reader :home, :sections, :foot

      def initialize(home:, sections:, path:, show: nil, foot: [], place: nil) # rubocop:disable Metrics/ParameterLists
        @home = home
        @sections = sections.reject { it.entries.empty? }
        @foot = foot
        @path = path.to_s
        @show = show.to_s
        @place = place
      end

      def entries = [home, *sections.flat_map(&:entries), *foot]

      # The entry the page is (the longest href the path is at or under; else the one its show names;
      # else its place's), and the ones it is under
      def current = (@current ||= find_current)
      def branch = (@branch ||= current ? entries.flat_map { trail(it, current) || [] } : [])

      # The plugins' entries grouped by their section (PluginNav#entries' [section, entry] pairs) as
      # Sections: wanted's keys first, in order, each with its own entries before the plugins' (own:
      # {key => [Entry]}), then a plugin's own sections, labelled by their names, then last's
      def self.sections(plugin_entries, first: {}, own: {}, last: {})
        theirs = plugin_entries.group_by(&:first).transform_values { it.map(&:last) }
        tail = last.keys.to_h { [it, theirs.delete(it).to_a] }
        list = first.map do |key, label|
          Section.new(key:, label:, entries: own.fetch(key, []) + theirs.delete(key).to_a)
        end
        theirs.each { |key, entries| list << Section.new(key:, label: key.to_s.tr("_-", "  ").capitalize, entries:) }
        list + last.map { |key, label| Section.new(key:, label:, entries: tail[key] + own.fetch(key, [])) }
      end

      private

      def find_current
        all = entries.flat_map(&:walk)
        # Home is current at itself only: every page of its place is under it
        under = all.select { at?(it.at) && (!it.equal?(home) || @path == it.at) }.max_by { it.at.size }
        under || keyed(all, @show) || keyed(all, @place)
      end

      def keyed(all, key) = key.to_s.empty? ? nil : all.find { it.key.to_s == key.to_s }

      def at?(href)
        return false if href.empty?

        @path == href || @path.start_with?("#{href}/")
      end

      # [entry, ..., target]: the entries from entry down to target, nil when target is not under it
      def trail(entry, target)
        return [] if entry.equal?(target)

        entry.children.each do |child|
          path = trail(child, target)
          return [entry, *path] if path
        end
        nil
      end
    end

    def initialize(menu:)
      @menu = menu
      @ids = 0
    end

    def view_template
      nav(aria_label: "Places (rail)", class: "rail", data: { controller: "rail", action: ACTIONS }) do
        div(class: "rail-body") do
          ul(class: "rail-list") { item(@menu.home, 0) }
          @menu.sections.each { section(it) }
        end
        # Help (anfs-nqwgb 6), and the profile (5) to come, at the lower left
        div(class: "rail-foot", data: { rail_foot: "" }) do
          ul(class: "rail-list") { @menu.foot.each { item(it, 0) } }
        end
      end
    end

    ACTIONS = "mouseenter->rail#enter mouseleave->rail#leave focusin->rail#focus focusout->rail#blur " \
              "keydown->rail#key turbo:before-cache@document->rail#reset"

    private

    def section(section)
      id = "rail-section-#{section.key}"
      div(class: "rail-section", role: "group", aria_labelledby: id) do
        p(id:, class: "rail-heading") { section.label }
        ul(class: "rail-list") { section.entries.each { item(it, 0) } }
      end
    end

    def item(entry, depth)
      return leaf(entry, depth) if entry.children.empty?

      under = @menu.branch.include?(entry)
      open = under || @menu.current.equal?(entry)
      list = "rail-tree-#{@ids += 1}"
      li(class: "rail-item", data: { open: ("" if open), tree: "", current: ("branch" if under) }) do
        div(class: "rail-row") do
          link(entry, depth)
          twist(entry, open, list)
        end
        children(entry, depth, list, open)
      end
    end

    def leaf(entry, depth)
      li(class: "rail-item") { div(class: "rail-row") { link(entry, depth) } }
    end

    # A top-level entry is an icon (its tooltip to its right while the rail is narrow) and its label;
    # a child is its label alone
    def link(entry, depth)
      top = depth.zero?
      a(href: entry.href, class: "rail-link", aria_current: ("page" if @menu.current.equal?(entry)),
        **(top ? { title: entry.label, aria_label: entry.label } : {}),
        data: { depth: (depth if depth.positive?), **(top ? { controller: "tip", tip_side_value: "right" } : {}) }) do
        icon(entry.icon || :dot) if top
        span(class: "rail-label") { entry.label }
        counts(entry)
      end
    end

    # Its own count, and (closed, or the rail narrow) its whole branch's
    def counts(entry)
      if entry.children.empty?
        badge("rail-n", entry.count) if entry.count
      else
        badge("rail-n rail-n-own", entry.count) if entry.count
        badge("rail-n rail-n-all", entry.total) if entry.total.positive?
      end
    end

    def badge(css, count) = span(class: css, aria_label: "#{count} waiting on you") { count.to_s }

    def twist(entry, open, list)
      button(type: "button", class: "rail-twist", aria_expanded: open.to_s, aria_controls: list,
             aria_label: "Pages under #{entry.label}", data: { action: "rail#twist" }) do
        svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
            stroke_linejoin: "round", class: "size-4", aria_hidden: "true") { |s| s.path(d: "m9 18 6-6-6-6") }
      end
    end

    def children(entry, depth, list, open)
      ul(id: list, class: "rail-list rail-children", hidden: !open) do
        entry.children.each { item(it, depth + 1) }
      end
    end

    def icon(name)
      paths = name.is_a?(Array) ? name : ICONS.fetch(name.to_sym, ICONS[:dot])
      svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", class: "rail-icon size-5", aria_hidden: "true") do |s|
        paths.each { s.path(d: it) }
      end
    end
  end

  # The rail's icons
  class Rail
    # Lucide's (ISC) outlines, 24x24, stroke currentColor; a plugin's nav names one (icon: :docs)
    ICONS = {
      home: ["M3 10.5 12 3l9 7.5", "M5 9.5V20a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9.5"],
      work: ["M9 11l3 3 8-8", "M20 12v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h9"],
      system: ["M4 4h16v6H4z", "M4 14h16v6H4z", "M8 7h.01", "M8 17h.01"],
      events: ["M22 12h-4l-3 9L9 3l-3 9H2"],
      docs: ["M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7z", "M14 2v4a2 2 0 0 0 2 2h4", "M16 13H8",
             "M16 17H8", "M10 9H8"],
      packages: ["m7.5 4.27 9 5.15", "M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 " \
                                     "1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z", "m3.3 7 8.7 5 8.7-5", "M12 22V12"],
      containers: ["M22 7.7c0-.6-.4-1.2-.8-1.5l-6.3-3.9a1.72 1.72 0 0 0-1.7 0l-10.3 6c-.5.2-.9.8-.9 1.4v6.6c0 " \
                   ".5.4 1.2.8 1.5l6.3 3.9a1.72 1.72 0 0 0 1.7 0l10.3-6c.5-.3.9-1 .9-1.5z", "M10 21.9V14L2.1 9.1",
                   "m10 14 11.9-6.9", "M14 19.8v-8.1", "M18 17.5V9.4"],
      images: ["M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0", "M10 12a2 2 0 1 0 4 0 2 2 0 1 0-4 0", "M6 12a6 6 0 0 1 6-6"],
      machines: ["M4 3h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z", "M8 21h8", "M12 17v4"],
      sources: ["M6 3v12", "M18 9a3 3 0 1 0 0-6 3 3 0 0 0 0 6z", "M6 21a3 3 0 1 0 0-6 3 3 0 0 0 0 6z",
                "M18 9a9 9 0 0 1-9 9"],
      stacks: ["M12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 " \
               "0 0 0-1.83z", "m22 17.65-9.17 4.16a2 2 0 0 1-1.66 0L2 17.65", "m22 12.65-9.17 4.16a2 2 0 0 1-1.66 " \
                                                                              "0L2 12.65"],
      repos: ["M4 19.5v-15A2.5 2.5 0 0 1 6.5 2H20v20H6.5a2.5 2.5 0 0 1 0-5H20"],
      skills: ["m21.64 3.64-1.28-1.28a1.21 1.21 0 0 0-1.72 0L2.36 18.64a1.21 1.21 0 0 0 0 1.72l1.28 1.28a1.2 1.2 0 " \
               "0 0 1.72 0L21.64 5.36a1.2 1.2 0 0 0 0-1.72", "m14 7 3 3", "M5 6v4", "M19 14v4", "M10 2v2", "M7 8H3",
               "M21 16h-4", "M11 3H9"],
      spaces: ["M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 " \
               "2v13a2 2 0 0 0 2 2z"],
      help: ["M12 7v14", "M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 " \
                         "1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z"],
      blueprints: ["M3 5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z", "M3 9h18", "M9 21V9"],
      targets: ["M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0", "M6 12a6 6 0 1 0 12 0 6 6 0 1 0-12 0",
                "M10 12a2 2 0 1 0 4 0 2 2 0 1 0-4 0"],
      hosts: ["M2 4h20v6H2z", "M2 14h20v6H2z", "M6 7h.01", "M6 17h.01"],
      dot: ["M8 12a4 4 0 1 0 8 0 4 4 0 1 0-8 0"]
    }.freeze
  end
end
