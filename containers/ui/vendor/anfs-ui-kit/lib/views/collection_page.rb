# frozen_string_literal: true

module Views
  # A page's head (anfs-0ha10, after anfs-console's: styling step 3): crumbs, an eyebrow, the title,
  # one line of what it is, and what goes on its right (a count, a status, actions)
  class PageHead < Phlex::HTML
    def initialize(title:, eyebrow: nil, description: nil, trail: [])
      @title = title
      @eyebrow = eyebrow
      @description = description
      @trail = trail
    end

    def view_template(&aside)
      div(class: "page-head-block mb-6 space-y-3") do
        render Crumbs.new(trail: @trail) if @trail.size > 1
        div(class: "flex flex-wrap items-end justify-between gap-4") do
          div(class: "min-w-0 space-y-1") do
            p(class: "m-0 text-xs font-medium uppercase tracking-wider text-muted-foreground") { @eyebrow } if @eyebrow
            h1(class: "m-0 text-2xl font-semibold tracking-tight text-balance") { @title }
            p(class: "m-0 max-w-prose text-sm text-muted-foreground") { @description } if @description
          end
          div(class: "flex flex-wrap items-center gap-2", &aside) if aside
        end
      end
    end
  end

  # One figure of a dashboard (Anfs::Dashboard::Figure) as a stat tile: its label, its value
  # (coloured by its tone when it asks for attention), its note under it; a link when it has a page
  class StatTile < Phlex::HTML
    VALUE = { warn: "text-warning", bad: "text-destructive" }.freeze

    def initialize(figure:)
      @figure = figure
    end

    def view_template
      attrs = { class: "stat-tile group flex min-w-0 flex-col rounded-xl border border-border bg-card p-4 " \
                       "text-card-foreground no-underline transition-colors" \
                       "#{" hover:border-foreground/20 hover:bg-accent/40" if @figure.href}",
                data: { tile: @figure.label.downcase.gsub(/[^a-z0-9]+/, "-"), tone: @figure.tone } }
      @figure.href ? a(href: @figure.href, **attrs) { body } : div(**attrs) { body }
    end

    private

    def body
      span(class: "text-xs font-medium text-muted-foreground") { @figure.label }
      span(class: "mt-2 text-2xl font-semibold tabular-nums #{VALUE[@figure.tone]}".strip) { @figure.value.to_s }
      span(class: "mt-1 truncate text-xs text-muted-foreground", title: @figure.note) { @figure.note } if note?
    end

    def note? = !@figure.note.to_s.empty?
  end

  # A collection's dashboard (anfs-0ha10): its head, its tiles (Anfs::Dashboard's figures, each
  # from a command through the toolkit API), then what is in it: each member's pages, as the menu
  # has them
  class CollectionPage < Phlex::HTML
    # collection: an Anfs::Collections::Collection; figures: its dashboard's; entries: its menu
    # section's (Views::Rail::Entry), its own first entry (this page) left out
    def initialize(collection:, figures:, entries: [])
      @collection = collection
      @figures = figures
      @entries = entries
    end

    def view_template
      div(id: "collection-#{@collection.key}", class: "collection-page max-w-5xl") do
        render PageHead.new(eyebrow: "Overview", title: @collection.label,
                            description: "What the #{@collection.label} tools say now, from their commands.")
        tiles
        members
      end
    end

    private

    def tiles
      return empty if @figures.empty?

      div(class: "mb-6 grid grid-cols-2 gap-3 md:grid-cols-4", data: { tiles: @figures.size }) do
        @figures.each { render StatTile.new(figure: it) }
      end
    end

    def empty
      p(class: "mb-6 text-sm text-muted-foreground") do
        plain "Its door package declares no tiles (meta.ui.collection.dashboard in #{@collection.door}'s package.yml)."
      end
    end

    def members
      return if @entries.empty?

      render RubyUI::Card.new(class: "collection-members overflow-hidden") do
        div(class: "border-b border-border px-4 py-3 text-sm font-medium") { "In #{@collection.label}" }
        ul(class: "m-0 list-none divide-y divide-border p-0") do
          @entries.each { member(it) }
        end
      end
    end

    def member(entry)
      li do
        a(href: entry.href, class: "flex items-center gap-3 px-4 py-2.5 text-sm no-underline hover:bg-accent/40") do
          icon(entry.icon)
          span(class: "flex-1") { entry.label }
          span(class: "text-xs tabular-nums text-warning") { entry.total.to_s } if entry.total.positive?
        end
      end
    end

    def icon(name)
      paths = name.is_a?(Array) ? name : Rail::ICONS.fetch(name&.to_sym, Rail::ICONS[:dot])
      svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", class: "size-4 text-muted-foreground", aria_hidden: "true") do |s|
        paths.each { s.path(d: it) }
      end
    end
  end
end
