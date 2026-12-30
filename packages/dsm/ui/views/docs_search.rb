# frozen_string_literal: true

module Views
  module Docs
    # The search page's filters (anfs/ui's Views::FilterSidebar over DsmUi::SearchFilters): the
    # words (what dsm searches for: a new search when they change), then each facet of what it
    # found (Type, Store when there are two, Kind, State, Unit), the words and the project riding
    # along. Search was a tab of Items; it is the docs store's (/docs/search, anfs-rp3dk)
    class SearchSidebar < Views::FilterSidebar
      ID = "search-filters"
      PATH = "/docs/search"
      FRAME = "search-page"
      # A facet's own search box past this many choices
      FIND = 8

      def initialize(filters:, path: PATH) = super(filters:, id: ID, path:, frame: FRAME)

      private

      def hidden_fields
        not_fields
      end

      def sections
        search(value: @filters.query, placeholder: "Search items, documents, commits…",
               label: "Search the stores you see", max: Anfs::Facets::QUERY_MAX)
        DsmUi::SearchFilters.facets.each do |facet|
          known = @filters.known(facet)
          next if known.empty? || (facet.key == "store" && known.size < 2)

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: FIND)
        end
      end
    end

    # What dsm search found (anfs-yntw1, anfs-hw0r8), in its order (the work first, the best
    # matches first, nearest store first): each row its ref, what it is (its title, and under it
    # the snippet, what matched marked), its type and its store. A row with a page links to it, in
    # its own store. No words yet: what to type; none found: the shared "nothing matches".
    class Search < Views::ListTable
      include Parts

      CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"
      ROW = "search-row relative border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-col " \
            "max-sm:gap-0.5 max-sm:px-3 max-sm:py-2"
      COLUMNS = [
        Column.new(key: "ref", label: "Ref", sort: false, width: "w-36"),
        Column.new(key: "title", label: "Found", sort: false),
        Column.new(key: "type", label: "Type", sort: false, width: "w-20 max-sm:hidden"),
        Column.new(key: "store", label: "Store", sort: false, width: "w-24 max-md:hidden")
      ].freeze

      def initialize(result:, filters:, query:, params: {})
        @result = result
        @query = query
        super(filters:, columns: COLUMNS, path: SearchSidebar::PATH, link: SearchPage::LINK, params:,
              fold: SearchSidebar::ID, name: "search", noun: "results")
      end

      def view_template
        return hint if @query.empty?
        return failure(@result) if @result && !@result.ok?

        @path = DsmUi.at(context[:app], @path) # an organisation's: /<org>/docs/search
        super
      end

      private

      def hint
        p(class: "search-hint text-sm text-muted-foreground") do
          plain "Type words to look for in this store's items, units, documents, questions, commits and "
          plain "events, and in the stores above it. A word ending in * is a prefix; OR and NOT, in capitals, "
          plain "are operators."
        end
      end

      def row(found)
        href = DsmUi.result_href(paths, found)
        tr(class: ROW, data: (href ? { keys_row: "", href: } : {})) do
          td(class: "#{CELL} ref font-mono text-xs text-muted-foreground") { found.ref.to_s }
          td(class: "#{CELL} min-w-0") do
            if href
              a(href:, class: "title block truncate font-medium hover:no-underline after:absolute after:inset-0") do
                found.title.to_s
              end
            else
              span(class: "title block truncate font-medium") { found.title.to_s }
            end
            snippet(found.snippet)
          end
          td(class: "#{CELL} type text-xs text-muted-foreground max-sm:hidden") { found.type.to_s }
          td(class: "#{CELL} store text-xs text-muted-foreground max-md:hidden") { found.store.to_s }
        end
      end

      def snippet(text)
        parts = DsmUi.snippet_parts(text)
        return if parts.empty?

        p(class: "snippet m-0 line-clamp-2 text-xs text-muted-foreground") do
          parts.each do |part, marked|
            marked ? mark(class: "rounded-sm bg-warning/30 px-0.5 text-foreground") { part } : plain(part)
          end
        end
      end
    end

    # Search or jump to's answer (the ui-kit's Views::Jump; elk Q12): its frame, what dsm found by
    # kind in KINDS' order, SHOWN of each, every row a link to its page (one without a page is left
    # out), then All results, the search page for the words; nothing found says so
    class Jump < Phlex::HTML
      include Parts

      register_element :turbo_frame

      KINDS = { "item" => "Items", "unit" => "Units", "doc" => "Documents", "qa" => "Questions" }.freeze
      SHOWN = 5

      def initialize(rows:, query:, result: nil, all: SearchSidebar::PATH)
        @rows = rows
        @query = query
        @result = result
        @all = all
      end

      def view_template
        turbo_frame(id: Views::Jump::FRAME) do
          next p(class: "jump-hint") { @result.error.to_s } if @result && !@result.ok?

          groups.each { |kind, rows| group(KINDS.fetch(kind), rows) }
          p(class: "jump-hint") { "Nothing matches “#{@query}”." } if groups.empty?
          all_results
        end
      end

      private

      def groups
        @groups ||= KINDS.keys.filter_map do |kind|
          rows = @rows.select { it.type.to_s == kind }
                      .filter_map { |row| (href = DsmUi.result_href(paths, row)) && [row, href] }
          [kind, rows.first(SHOWN)] if rows.any?
        end
      end

      def group(label, rows)
        div(class: "jump-group") do
          p(class: "caption") { label }
          ul do
            rows.each do |row, href|
              li do
                a(href:, class: "jump-row", data: { jump_row: "" }) do
                  span(class: "jump-ref") { row.ref.to_s.sub("#", " ") }
                  span(class: "jump-title") { row.title.to_s }
                end
              end
            end
          end
        end
      end

      def all_results
        return if @query.empty?

        div(class: "jump-group") do
          a(href: "#{@all}?q=#{ERB::Util.url_encode(@query)}", class: "jump-row jump-all", data: { jump_row: "" }) do
            "All results for “#{@query}”"
          end
        end
      end
    end

    # The search page's frame: the Documents pages' tabs, the store, the list beside its filters
    # (anfs/ui's Views::ListPage: the header, with the count and Clear after the tabs); one Turbo
    # frame, which the sidebar's form and links reload, so the URL is the view
    class SearchPage < Phlex::HTML
      include Parts

      register_element :turbo_frame

      LINK = { turbo_frame: SearchSidebar::FRAME, turbo_action: "advance" }.freeze
      HEAD = "items-head mb-3 flex flex-wrap items-center gap-x-4 gap-y-2"

      def initialize(project:, failed:, view:, sidebar:, may_act: true)
        @project = project
        @failed = failed
        @view = view
        @sidebar = sidebar
        @may_act = may_act
      end

      def view_template
        section(id: "search") do
          turbo_frame(id: SearchSidebar::FRAME, target: "_top") do
            next no_store unless @project

            render(Views::ListPage.new(filters: @sidebar.filters, sidebar: @sidebar, noun: "results", name: "search",
                                       head_class: HEAD, heading: -> { tabs }, summary: -> { project_setting },
                                       shown: @sidebar.filters.apply.size)) { render @view }
          end
        end
      end

      private

      def tabs
        h1(class: "sr-only") { "Search" }
        render Views::PageTabs.new(tabs: Page::TABS.map { |label, path| [label, paths.public_send(path)] },
                                   current: paths.search_path, label: "Documents")
      end

      def no_store
        header(class: HEAD) do
          tabs
          project_setting
        end
        no_project
      end
    end
  end
end
