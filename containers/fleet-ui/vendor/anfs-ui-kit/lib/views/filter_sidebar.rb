# frozen_string_literal: true

module Views
  # A list's filters in a sidebar beside it (anfs-wcnh2, anfs-oyg9s): Events, and the
  # plugins' lists (anfs/dsm's items). One GET form into the page's Turbo frame, every choice in
  # the URL: without JS its Apply button sends it; with JS (facets_controller.js) a ticked box, a
  # date, or the search after a pause sends it, and Back shows the choices its list was made with
  # (the form reset to its markup as it connects).
  # On a desktop it folds away (its «, or FilterFold's arrow at the table's corner; kept per
  # browser); on a phone it is a sheet that FilterOpen's Filters button opens
  # (filter_sidebar_controller.js). FilterLayout puts it beside the list.
  #
  # A page's sidebar is a subclass: it gives its sections (sections; section, search, checklist,
  # facet_list, segmented, hidden are the parts) and what rides along unseen (hidden_fields: the
  # negations and the order, not_fields and order_fields; the project), and its filters (an
  # Anfs::Facets: Views::ListPage's), id, path and frame to super. Each choice shows how many it
  # would show, the others held; counts: false shows none and counts nothing (dsm's Items: a long
  # list's sidebar is drawn without the count pass, Anfs::Facets#choices' counted: false):
  #
  #   class Sidebar < Views::FilterSidebar
  #     def initialize(filters:) = super(filters:, id: "item-filters", path: "/items", frame: "items-page")
  #     def hidden_fields
  #       not_fields
  #       order_fields
  #     end
  #     def sections
  #       search(value: filters.query, placeholder: "Search id or title…")
  #       facet_list(ItemFilters["unit"], find: "Find a unit…")
  #     end
  #   end
  class FilterSidebar < Phlex::HTML
    include RubyUI

    # On a desktop a pane of its own (anfs-kygen): the layout's height, scrolling by itself
    SIDEBAR = "filter-sidebar md:-ml-1 md:w-64 md:shrink-0 md:overflow-y-auto md:overscroll-contain md:pr-2 " \
              "md:pb-6 md:pl-1 md:filters-closed:hidden " \
              "max-md:sheet-shut:hidden max-md:fixed max-md:inset-0 max-md:z-40 max-md:overflow-y-auto " \
              "max-md:bg-background max-md:p-4 max-md:pb-[calc(1rem+env(safe-area-inset-bottom))]"
    HEADING = "mb-1.5 text-xs font-semibold tracking-wide text-muted-foreground uppercase"
    SEGMENT = "inline-flex h-7 flex-1 items-center justify-center rounded px-1.5 text-xs text-muted-foreground " \
              "hover:text-foreground hover:no-underline aria-[current=true]:bg-background " \
              "aria-[current=true]:text-foreground aria-[current=true]:shadow-sm pointer-coarse:h-10"
    CHECK = "flex min-h-7 cursor-pointer items-center gap-2 rounded px-1 text-sm hover:bg-accent " \
            "pointer-coarse:min-h-10"
    BOX = "size-3.5 shrink-0 accent-[var(--accent)]"
    FIND = "mb-1.5 h-7 w-full rounded-md border border-input bg-background px-2 text-xs " \
           "placeholder:text-muted-foreground pointer-coarse:h-10"

    attr_reader :id, :path, :frame, :filters

    # id: the aside's (the Filters button's target); path: the form's action, the list's; frame: the
    # Turbo frame the form and the sidebar's links reload; filters: the list's Anfs::Facets; counts:
    # whether facet_list counts its choices (false: none counted, none shown)
    def initialize(id:, path:, frame:, filters: nil, counts: true)
      @filters = filters
      @id = id
      @path = path
      @frame = frame
      @counts = counts
    end

    def view_template
      aside(id:, aria_label: "Filters", class: SIDEBAR, data: { filter_sidebar_target: "sidebar" }) do
        form(method: "get", action: path, class: "filter-sidebar-form flex flex-col gap-4", **form_data) do
          head
          hidden_fields
          sections
          Button(type: :submit, variant: :secondary, size: :sm, data: { facets_target: "apply" }) { "Apply" }
        end
      end
    end

    # What a link in the sidebar carries: the frame, and the address advanced
    def link = { turbo_frame: frame, turbo_action: "advance" }

    private

    # A subclass's: what rides along unseen (hidden), and the sections
    def hidden_fields; end
    def sections; end

    def form_data
      { data: { turbo_frame: frame, turbo_action: "advance", controller: "facets",
                action: "formdata->facets#prune change->facets#changed input->facets#typed" } }
    end

    # Its title, and « (a desktop: fold it away) or × (a phone: close the sheet)
    def head
      div(class: "flex items-center justify-between") do
        h2(class: "m-0 text-sm font-semibold") { "Filters" }
        button(type: "button", class: "inline-flex size-8 cursor-pointer items-center justify-center rounded-md " \
                                      "border-0 bg-transparent text-muted-foreground hover:bg-accent " \
                                      "pointer-coarse:size-11",
               title: "Hide the filters", aria_label: "Hide the filters", aria_controls: id,
               data: { action: "filter-sidebar#close" }) do
          span(class: "max-md:hidden", aria_hidden: "true") { "«" }
          span(class: "md:hidden", aria_hidden: "true") { "×" }
        end
      end
    end

    # The words: q
    # The words: q, with its × (Views::SearchClear) while it has some. While it has the focus a reload
    # of the frame keeps the field (facets_controller.js: a morph), so typing keeps it and the sheet.
    def search(value:, placeholder:, label: placeholder, max: 200)
      render SearchClear.new(value:) do
        Input(type: :search, name: "q", value:, autocomplete: "off", placeholder:, aria_label: label, id: "#{id}-q",
              maxlength: max, class: "h-8 w-full pr-8 pointer-coarse:h-11 pointer-coarse:pr-11",
              data: { keys_filter: "" })
      end
    end

    # A titled part; aside: a small link beside the title (Leave them out, Show only them)
    def section(title, aside: nil, **, &)
      div(class: "filter-section", **) do
        div(class: "flex items-baseline justify-between gap-2") do
          h3(class: HEADING) { title }
          a(href: aside.last, data: link, class: "text-xs") { aside.first } if aside
        end
        yield
      end
    end

    # A filter's choices as checkboxes, each with how many it would show: [[value, label, count,
    # checked]] (count nil: none shown, the choice not dimmed). find: a search over the list in the
    # page (nothing sent), for a long one. negation: [negated, href]: whether the ticked are left out
    # (not=<name>), and the link that turns it over.
    def checklist(name, title, choices, find: nil, negation: nil)
      negated, toggle = negation
      aside = toggle && [negated ? "Show only them" : "Leave them out", toggle] if choices.any? { it[3] }
      list = "#{id}-#{name}"
      section(title, aside:) do
        p(class: "mb-1 text-xs text-muted-foreground") { "Leaving out the ticked." } if negated
        if find
          input(type: "search", autocomplete: "off", placeholder: find, aria_label: find,
                data: { list: "##{list}", action: "input->facets#narrow" }, class: FIND)
        end
        ul(id: list, class: "filter-list filter-#{name} m-0 flex max-h-72 list-none flex-col overflow-y-auto p-0") do
          choices.each { |value, text, count, checked| check(name, value, text, count, checked) }
        end
      end
    end

    def check(name, value, text, count, checked)
      li(data: { text: "#{text} #{value}" }) do
        label(class: "#{CHECK} #{"text-muted-foreground" if count&.zero?}") do
          input(type: "checkbox", name:, value:, checked:, class: BOX)
          span(class: "min-w-0 flex-1 truncate", title: value) { text }
          span(class: "text-xs tabular-nums text-muted-foreground") { count.to_s } if count
        end
      end
    end

    # A one-of-a-few choice as links, the chosen one current: [[label, href, current, aria_label]]
    def segmented(options)
      div(class: "flex h-8 items-center gap-0.5 rounded-md bg-muted p-0.5 pointer-coarse:h-11") do
        options.each do |text, href, current, aria|
          a(href:, data: link, class: SEGMENT, aria_current: ("true" if current), aria_label: aria) { text }
        end
      end
    end
  end

  # Its parts over the list's Anfs::Facets (anfs-8fdma)
  class FilterSidebar
    # Whether facet_list counts its choices (counts: false, none)
    def counts? = @counts

    private

    # A declared facet's choices (Anfs::Facets#choices: each with how many it would show, the others
    # held; none counted unless counts?) as a checklist, its ticked left out or shown only by the link
    # beside its title. The block gives a choice's label (default: the value); find: a search over a
    # list longer than find_over.
    def facet_list(facet, title = facet.label, find: nil, find_over: 0, max: nil)
      rows = filters.choices(facet, max:, counted: counts?).map do |value, n|
        [value, block_given? ? yield(value) : value, n, filters.selected?(facet.key, value)]
      end
      checklist(facet.key, title, rows, find: (find if rows.size > find_over),
                                        negation: [filters.negated?(facet.key), filters.toggled(path, facet.key)])
    end

    # A field that rides along unseen
    def hidden(name, value) = input(type: "hidden", name:, value:)

    # What every filtered list keeps unseen: the negations; the order and the page size (order_fields)
    def not_fields = (filters.negated & filters.selected.keys).each { hidden("not", it) }

    def order_fields
      filters.sort.pairs.each { |name, value| hidden(name, value) }
      hidden(Anfs::Pager::PER_KEY, filters.per) if filters.per && filters.per != Anfs::Pager::PER.to_s
    end
  end

  # The sidebar beside the list: the element filter_sidebar_controller.js runs on (open, close,
  # fold, Esc), the page's header above them when given (head:), the sidebar, then the list (the
  # block).
  #
  # On a desktop the two are panes (anfs-kygen): the page is fixed (app.tailwind.css gives the
  # layout the rest of the viewport's height), and the sidebar and the list scroll each on its own,
  # the list's table header staying at its pane's top. The head (a component or a proc: the title,
  # the Filters button, the count, Clear, a summary) sits above both panes and does not scroll; it is
  # inside the layout so the Filters button reaches the controller, and inside the page's frame so a
  # filter's reload brings its count. The list's pane begins with the gap beside the sidebar (its
  # padding, so FilterFold's arrow in it is not clipped), and takes the gap back into the page's
  # margin when the sidebar is folded. A filter, a sort or a page reloads the frame: the list starts
  # at its top, the sidebar keeps its scroll (filter_sidebar_controller.js).
  class FilterLayout < Phlex::HTML
    MAIN = "filter-main min-w-0 flex-1 md:min-h-0 md:overflow-y-auto md:overscroll-contain md:scroll-pt-10 " \
           "md:pb-6 md:pl-6 md:filters-closed:-ml-6"

    def initialize(sidebar:, head: nil, **attrs)
      @sidebar = sidebar
      @head = head
      @attrs = attrs
    end

    def view_template(&)
      div(**@attrs, class: "filter-layout md:flex md:min-h-0 md:flex-col #{@attrs[:class]}",
                    data: { controller: "filter-sidebar", action: "keydown->filter-sidebar#escape" }) do
        div(class: "filter-head md:flex-none") { render @head } if @head
        div(class: "filter-panes md:flex md:min-h-0 md:flex-1") do
          render @sidebar
          div(class: MAIN, &)
        end
      end
    end
  end

  # The arrow at the list's top-left corner, beside its first column header (anfs-oyg9s), on a
  # desktop: folds the sidebar away (pointing left) and brings it back (pointing right). Put it
  # first in a relative element around the table: it sits in the gap left of it, and stays at the
  # pane's top beside the header as the list scrolls (anfs-kygen: a sticky line of no height).
  class FilterFold < Phlex::HTML
    def initialize(target:)
      @target = target
    end

    def view_template
      div(class: "filter-fold-line z-10 h-0 md:sticky md:top-0") { arrow }
    end

    private

    def arrow
      button(type: "button", aria_controls: @target, aria_expanded: "true",
             title: "Hide the filters", aria_label: "Hide the filters",
             data: { action: "filter-sidebar#toggle", filter_sidebar_target: "fold" },
             class: "filter-fold absolute -left-6 top-2 z-10 hidden size-5 min-w-0 cursor-pointer items-center " \
                    "justify-center rounded border-0 bg-transparent p-0 text-muted-foreground hover:bg-accent " \
                    "hover:text-foreground md:inline-flex") do
        svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 24 24", fill: "none", stroke: "currentColor",
            stroke_width: "2", stroke_linecap: "round", stroke_linejoin: "round",
            class: "size-4 filters-closed:rotate-180", aria_hidden: "true") { |s| s.path(d: "m15 18-6-6 6-6") }
      end
    end
  end

  # The Filters button: on a phone it opens the sheet (on a desktop the sidebar is beside the list,
  # FilterFold folds it); count: the filters in use, shown when some are
  class FilterOpen < Phlex::HTML
    def initialize(target:, count: 0)
      @target = target
      @count = count
    end

    def view_template
      a(href: "##{@target}", aria_controls: @target, data: { action: "filter-sidebar#open" },
        class: "filter-open inline-flex h-8 items-center gap-1.5 rounded-md border border-border bg-background " \
               "px-2.5 text-sm hover:bg-accent hover:no-underline md:hidden pointer-coarse:h-11") do
        svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
            class: "size-4", aria_hidden: "true") { |s| s.path(d: "M3 5h18M6 12h12M10 19h4") }
        plain "Filters"
        span(class: "rounded-full bg-selected px-1.5 text-xs text-primary") { @count.to_s } if @count.positive?
      end
    end
  end
end
