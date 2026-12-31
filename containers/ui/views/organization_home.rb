# frozen_string_literal: true

# After organization.rb (its constants: MUTED, H2): app.rb requires both, development loads views/ in order

module Views
  module Org
    # Home's parts: a section's heading, a card of lines, a box of lines, the catalog's counts, one line
    module HomeParts
      TILE = "org-tile flex min-h-16 flex-col justify-center rounded-lg border border-border bg-background px-4 " \
             "py-3 shadow-xs hover:border-ring hover:no-underline"

      private

      def heading(title, href, count)
        h2(class: "#{H2} flex items-baseline gap-2") do
          a(href:) { title }
          span(class: "text-sm font-normal tabular-nums #{MUTED}") { count.to_s } if count
        end
      end

      def card(title, href, count, &)
        render RubyUI::Card.new(class: "overflow-hidden rounded-lg shadow-xs") do
          header(class: "flex items-baseline gap-2 px-4 pt-3 pb-1") do
            h2(class: "m-0 text-sm font-semibold") { a(href:) { title } }
            span(class: "text-sm font-semibold tabular-nums text-warning") { count.to_s }
          end
          ul(class: "m-0 list-none divide-y divide-border p-0", &)
        end
      end

      def box(&)
        render RubyUI::Card.new(class: "overflow-hidden rounded-lg shadow-xs") do
          ul(class: "m-0 list-none divide-y divide-border p-0", &)
        end
      end

      # Its catalog's counts (@org, @counts), each a link to the kind's list
      def catalog
        section(aria_label: "Catalog", class: "org-catalog-counts") do
          h2(class: H2) { "Catalog" }
          nav(class: "flex flex-wrap gap-x-4 gap-y-1 text-sm #{MUTED}") do
            @counts.each do |key, count|
              a(href: @org.path(key), class: "inline-flex min-h-8 items-center gap-1 hover:text-foreground") do
                plain Anfs::CatalogFilters.label(key)
                strong(class: "font-semibold text-foreground tabular-nums") { count.to_s }
              end
            end
          end
        end
      end

      def row_link(href, text, note: nil, muted: false)
        a(href:, class: "flex min-h-11 items-center gap-3 px-4 py-2 text-sm hover:bg-accent hover:no-underline " \
                        "#{MUTED if muted}") do
          span(class: "min-w-0 flex-1 truncate") { text }
          span(class: "shrink-0 text-xs #{MUTED}") { note } if note
          span(class: "shrink-0 #{MUTED}", aria_hidden: "true") { "›" }
        end
      end
    end

    # A plugin's figures on an organisation's Home (Anfs::Plugin::Figures: wim's Items, its stats
    # now): a tile each, its value in its tone, a link where it has one. Its includer has @figures
    module HomeFigures
      TONES = { "warning" => "text-warning", "destructive" => "text-destructive", "success" => "text-success" }.freeze
      FIGURE = "org-figure flex flex-col gap-0.5 rounded-lg border border-border bg-background px-4 py-3 " \
               "hover:no-underline"

      private

      def figures
        @figures.each do |group, figures|
          section(aria_label: group.label, class: "org-figures") do
            heading(group.label, group.path, nil)
            div(class: "grid grid-cols-2 gap-3 lg:grid-cols-4") { figures.each { figure(it) } }
          end
        end
      end

      def figure(figure)
        send(figure.href ? :a : :div, href: figure.href, class: "#{FIGURE} #{"hover:border-ring" if figure.href}") do
          span(class: "flex items-baseline justify-between gap-2") do
            span(class: "text-sm text-foreground") { figure.label }
            span(class: "font-mono text-2xl font-semibold tabular-nums #{tone(figure)}") { figure.value.to_s }
          end
          span(class: "truncate font-mono text-xs #{MUTED}") { figure.note.to_s } if figure.note
        end
      end

      def tone(figure) = TONES.fetch(figure.tone.to_s, "text-foreground")
    end

    # An organisation's Home (/<org>, anfs-ky0g6): what waits on the person in its stores (the
    # plugins' attention, scoped to it), its running containers as tiles (each a link to its page),
    # then its root space's page (root: the space named as it is, its Home), its other spaces, its
    # catalog's counts; with no root space, its recent activity (its events, the newest first).
    class Home < Phlex::HTML
      include Views::Clock
      include HomeParts
      include HomeFigures

      SHOWN = 3
      RECENT = 8

      # needs: the plugins' attention for it ([[Anfs::Plugin::Attention, [Line]]]); figures: the
      # plugins' figures ([[Anfs::Plugin::Figures, [Figure]]]); containers, spaces: its rows
      # (Anfs::CatalogFilters::Row; Spaces' rows); counts: {key => n} of its catalog; events: its
      # log's entries, newest first
      # rubocop:disable-next Metrics/ParameterLists
      # add: its Add a space (AddSpaces), nil for none
      def initialize(org:, needs: [], figures: [], containers: [], spaces: [], counts: {}, events: [],
                     now: Time.now, root: nil, add: nil)
        @org = org
        @add = add
        @root = root
        @needs = needs.reject { |_, lines| lines.empty? }
        @figures = figures
        @containers = containers
        @spaces = spaces
        @counts = counts
        @events = events
        @now = now
      end

      def view_template
        div(id: "org-home", class: "#{@root ? "max-w-7xl" : "mx-auto max-w-4xl"} space-y-6") do
          header(class: "page-head block") do
            p(class: "m-0 text-xs font-medium tracking-wide #{MUTED} uppercase") { "Organization" }
            h1(class: "m-0 text-2xl font-semibold") { @org.name }
          end
          div(class: "max-w-4xl space-y-6") do
            figures
            waiting
            containers
          end
          render @root if @root
          div(class: "max-w-4xl space-y-6") do
            spaces
            render @add if @add
            catalog
            activity unless @root
          end
        end
      end

      private

      def waiting
        return p(class: "org-quiet m-0 text-sm #{MUTED}") { "Nothing in #{@org.name} waits on you." } if @needs.empty?

        @needs.each do |attention, lines|
          card(attention.label, attention.path, lines.size) do
            lines.first(SHOWN).each { |line| li { row_link(line.href, line.text, note: line.note) } }
            li { row_link(attention.path, "#{lines.size - SHOWN} more", muted: true) } if lines.size > SHOWN
          end
        end
      end

      def containers
        running = @containers.select { it.status.start_with?("running") }
        section(aria_label: "Running containers", class: "org-containers") do
          heading("Running containers", @org.path("containers"), running.size)
          next p(class: "muted m-0 text-sm") { none_running } if running.empty?

          div(class: "grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3") do
            running.each do |row|
              a(href: @org.path("containers", row.name), class: TILE) do
                span(class: "flex items-center gap-2") do
                  span(class: "size-2 rounded-full bg-success", aria_hidden: "true")
                  span(class: "font-medium") { row.name }
                end
                span(class: "truncate text-xs #{MUTED}") { row.description } unless row.description.empty?
              end
            end
          end
        end
      end

      def none_running
        return "#{@org.name} has no containers." if @containers.empty?

        "None of its #{@containers.size} containers is running."
      end

      def spaces
        section(aria_label: "Spaces", class: "org-spaces") do
          heading("Spaces", @org.path("spaces"), @spaces.size)
          next p(class: "muted m-0 text-sm") { none_here } if @spaces.empty?

          box do
            @spaces.each do |space, href|
              li { row_link(href, space.space, note: Anfs::SpaceFilters.status(space)) }
            end
          end
        end
      end

      def none_here = "#{@org.name} has no #{"other " if @root}spaces on this computer."

      def activity
        section(aria_label: "Recent activity", class: "org-activity") do
          heading("Recent activity", @org.path("events"), nil)
          next p(class: "muted m-0 text-sm") { "No events about #{@org.name} yet." } if @events.empty?

          box do
            @events.first(RECENT).each do |entry|
              li do
                a(href: @org.path("events", entry.id),
                  class: "flex min-h-11 items-center gap-3 px-4 py-2 text-sm hover:bg-accent hover:no-underline") do
                  span(class: "min-w-0 flex-1 truncate") { Anfs::EventDescription.line(entry) }
                  span(class: "shrink-0 text-xs #{MUTED}") { clock(entry.time, style: :day, now: @now) }
                end
              end
            end
          end
        end
      end
    end

    # The organisation switcher (after Cloudflare's account menu and Tailscale's tailnet menu), at
    # the top of the rail and of the phone's top bar: the current one (or Admin), a menu of every
    # organisation declared on the machine, New organization, and Admin. A plain <details>: it works
    # without JS, and the keyboard opens it.
    class Switcher < Phlex::HTML
      ITEM = "flex min-h-9 items-center gap-2 rounded-md px-2 text-sm hover:bg-accent hover:no-underline " \
             "aria-[current=page]:bg-selected aria-[current=page]:font-medium pointer-coarse:min-h-11"

      # orgs: [Organization]; current: the one the page is in, or nil (Admin, Help); refused: [[name, why]]
      def initialize(orgs:, current: nil, refused: [], admin: false)
        @orgs = orgs
        @current = current
        @refused = refused
        @admin = admin
      end

      def view_template
        details(class: "org-switcher relative") do
          summary(class: "org-switcher-button flex h-9 cursor-pointer list-none items-center gap-2 rounded-md " \
                         "border border-border bg-background px-2 text-sm hover:bg-accent",
                  aria_label: "Organization: #{label}", title: "Switch organization") do
            span(class: "org-avatar inline-flex size-5 shrink-0 items-center justify-center rounded bg-primary " \
                        "text-[11px] font-semibold text-primary-foreground uppercase", aria_hidden: "true") do
              label[0]
            end
            span(class: "org-switcher-name min-w-0 flex-1 truncate font-medium") { label }
            chevron
          end
          menu
        end
      end

      private

      def label = @current&.name || (@admin ? "Admin" : "Organizations")

      def menu
        div(class: "org-switcher-menu absolute top-full left-0 z-50 mt-1 w-64 rounded-lg border border-border " \
                   "bg-popover p-1 text-popover-foreground shadow-md", role: "menu") do
          p(class: "m-0 px-2 pt-1 pb-1 text-xs font-medium #{MUTED}") { "Organizations" }
          ul(class: "m-0 list-none p-0") do
            @orgs.each do |org|
              li do
                a(href: org.path, class: ITEM, role: "menuitem",
                  aria_current: ("page" if org.name == @current&.name)) { org.name }
              end
            end
            @refused.each do |name, why|
              li(class: "px-2 py-1 text-xs #{MUTED}", title: why) { "#{name}: not shown (#{why})" }
            end
          end
          hr(class: "my-1 border-border")
          a(href: "/new", class: ITEM, role: "menuitem") { "+ New organization" }
          a(href: Anfs::ADMIN, class: ITEM, role: "menuitem", aria_current: ("page" if @admin)) { "Admin" }
        end
      end

      def chevron
        svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", class: "size-3.5 shrink-0",
            aria_hidden: "true") { |s| s.path(d: "m7 15 5 5 5-5M7 9l5-5 5 5") }
      end
    end

    # New organization (/new): the form is anfs-fdmwe's (anfs organization new); until it is here,
    # what to run
    class New < Phlex::HTML
      def view_template
        section(id: "org-new", class: "panel mx-auto max-w-2xl") do
          header(class: "page-head block") { h1(class: "m-0 text-xl font-semibold") { "New organization" } }
          render RubyUI::Card.new(class: "rounded-lg p-5 shadow-xs") do
            p(class: "m-0 text-sm") { "The form to start an organisation here is coming. Until then, in a terminal:" }
            pre(class: "mt-3 rounded-md bg-muted p-3 text-xs") { "anfs organization create <name> [<github owner>]" }
            p(class: "m-0 mt-3 text-sm #{MUTED}") do
              plain "It shows in the switcher as soon as it is added. "
              a(href: Anfs::Help.path) { "Help" }
            end
          end
        end
      end
    end

    # The spaces right under a space, on its page in its organisation: each a link to its page (its
    # path), its status; and the list of every space under it
    class SubSpaces < Phlex::HTML
      # spaces: [[row, href]]; all: the list of every space under it
      def initialize(spaces:, all:)
        @spaces = spaces
        @all = all
      end

      def view_template
        ul(class: "sub-spaces m-0 flex list-none flex-col gap-1 p-0 text-sm") do
          @spaces.each do |row, href|
            li(class: "flex min-w-0 items-baseline gap-2") do
              a(href:, class: "min-w-0 flex-1 truncate font-medium") { row.space.split("/").last }
              span(class: "shrink-0 text-xs #{MUTED}") { row.status.to_s }
            end
          end
        end
        a(href: @all, class: "mt-2 inline-block text-sm") { "Every space under it ›" }
      end
    end

    # A space's events, on its page in its organisation: the newest few, each a link to it, and the
    # whole list of them (the root space's: its organisation's Events, filtered to it; a sub-space's
    # its own, /<org>/<path>/events)
    class SpaceEvents < Phlex::HTML
      include Views::Clock

      SHOWN = 6

      def initialize(org:, space:, events:, now: Time.now)
        @org = org
        @space = space
        @events = events
        @now = now
      end

      def view_template
        return p(class: "muted m-0 text-sm") { "No events in this space yet." } if @events.empty?

        ul(class: "space-events m-0 flex list-none flex-col gap-1 p-0 text-sm") do
          @events.first(SHOWN).each do |entry|
            li(class: "flex min-w-0 items-baseline gap-2") do
              a(href: "#{base}/#{entry.id}", class: "min-w-0 flex-1 truncate") do
                Anfs::EventDescription.line(entry)
              end
              span(class: "shrink-0 text-xs #{MUTED}") { clock(entry.time, style: :day, now: @now) }
            end
          end
        end
        a(href: all_href, class: "mt-2 inline-block text-sm") { "All #{@events.size} events ›" }
      end

      private

      def root? = @space == @org.name
      def base = root? ? @org.path("events") : "/#{@space}/events"

      def all_href
        return base unless root?

        "#{base}?#{URI.encode_www_form(@events.map(&:space).uniq.map { ["space", it] })}"
      end
    end
  end
end
