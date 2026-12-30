# frozen_string_literal: true

# Its model is Anfs::Facets, at load: development loads the views before lib/ (config.ru)
require_relative "../anfs/facets"
require_relative "filter_sidebar"
require_relative "sorting"
require_relative "pager"

module Views
  # A filtered list's page (anfs-8fdma): Events, the plugins' lists (anfs/dsm's Items list and
  # board), the kinds' pages to come. The page's header (the title, or a heading of the page's own;
  # the toolbar: Filters on a phone, the count, Clear; a summary), fixed above the panes on a
  # desktop, then Views::FilterLayout: the sidebar (a Views::FilterSidebar over the same
  # Anfs::Facets) beside the list, the block (a Views::ListTable, or a board). The page's Turbo
  # frame is the caller's: put the page inside it, so a filter's reload brings the new count.
  #
  #   filters = SkillFilters.parse(request.query_string, rows)
  #   sidebar = SkillSidebar.new(filters:)   # a FilterSidebar: id, path, frame
  #   render Views::ListPage.new(filters:, sidebar:, title: "Skills", noun: "skills") do
  #     render SkillTable.new(filters:, sidebar:, params: request.GET)
  #   end
  #
  # name: the classes' prefix (events: events-head, events-filter-toolbar, events-count,
  # events-clear, events-layout); heading: a proc in the title's place (Items' tabs); summary: a
  # proc after the toolbar, in the header; below: a proc under the header (a flash); shown: the
  # count's number (default the filters' shown); note: after the count (", 12 rows").
  class ListPage < Phlex::HTML
    def initialize(filters:, sidebar:, noun:, title: nil, name: "list", heading: nil, summary: nil, below: nil, # rubocop:disable Metrics/ParameterLists
                   shown: nil, note: nil, head_class: nil, **attrs)
      @filters = filters
      @sidebar = sidebar
      @noun = noun
      @title = title
      @name = name
      @heading = heading
      @summary = summary
      @below = below
      @shown = shown
      @note = note
      @head_class = head_class || "page-head #{name}-head"
      @attrs = attrs
    end

    def view_template(&)
      render FilterLayout.new(sidebar: @sidebar, head: -> { page_head }, **@attrs,
                              class: "#{@name}-layout #{@attrs[:class]}".strip, &)
    end

    private

    def page_head
      header(class: @head_class) do
        @heading ? render(@heading) : h1 { @title }
        render ListToolbar.new(filters: @filters, sidebar: @sidebar, noun: @noun, name: @name, shown: @shown,
                               note: @note)
        render @summary if @summary
      end
      render @below if @below
    end
  end

  # A filtered list's toolbar, in its page's header: the Filters button (a phone's: it opens the
  # sidebar as a sheet; on a desktop the table's arrow folds it), with how many filters are in use;
  # the count ("12 of 40 events"); Clear the filters, when any is in use
  class ListToolbar < Phlex::HTML
    def initialize(filters:, sidebar:, noun:, name: "list", shown: nil, note: nil) # rubocop:disable Metrics/ParameterLists
      @filters = filters
      @sidebar = sidebar
      @noun = noun
      @name = name
      @shown = shown
      @note = note
    end

    def view_template
      div(class: "#{@name}-filter-toolbar flex flex-wrap items-center gap-2") do
        render FilterOpen.new(target: @sidebar.id, count: @filters.in_use)
        span(class: "#{@name}-count text-xs text-muted-foreground tabular-nums") { count }
        if @filters.any?
          a(href: @filters.cleared(@sidebar.path), data: @sidebar.link, class: "#{@name}-clear text-xs") do
            "Clear the filters"
          end
        end
      end
    end

    private

    def count
      shown = @shown || @filters.shown.size
      total = @filters.records.size
      "#{shown == total ? total : "#{shown} of #{total}"} #{@noun}#{@note}"
    end
  end

  # A filtered list as a table (anfs-8fdma), a page of it: a header per declared column (a sortable
  # one Views::SortHead, sorting the whole filtered list on the server: Anfs::Sort), the rows (the
  # subclass's row), Views::Pager; on a phone a Sort select where the headers are hidden; the
  # sidebar's fold arrow at its top-left corner (fold: true, beside a sidebar); nothing matching,
  # a line and Clear.
  #
  #   class SkillTable < Views::ListTable
  #     COLUMNS = [Column.new(key: "skill", label: "Skill", width: "w-48"), Column.new(key: "how", label: "How")]
  #     def initialize(**) = super(name: "skills", noun: "skills", columns: COLUMNS, **)
  #     def row(skill) = tr { td { skill["skill"] }; td { skill["how"] } }
  #   end
  #
  # A column declared main: takes the width the others leave, and each other column is its content's
  # width, unwrapped (a width: class is then its least): the table's layout is auto, the main column's
  # cells cut or wrap their text within it (max-width: 0), as the row's own classes say (a long title's
  # link `block truncate`, its whole text in its title:). With no main column the layout is fixed: every
  # column its width: (none, an equal share of the rest). The phone's rows are the subclass's, either way.
  # The table's box is a container (Tailwind's @container): a column hides by the list's own width,
  # which a sidebar beside it narrows (`sm:@max-4xl:hidden` on its width: and its cells), not by the
  # viewport's.
  #
  # A subclass gives row(record); and may give records (what is paged: default the filters' shown,
  # in their order) or paged (the page: a server's), body(rows) (a page's rows: groups), shell (the table's box), nothing (no row
  # matches), before(pager) and after(pager) (what comes before the table and after the pager).
  class ListTable < Phlex::HTML
    # key: a Sort column's key (sort: false, a header that does not sort); width: its classes; main: the
    # one that takes the free width (one at most)
    Column = Data.define(:key, :label, :sort, :width, :main) do
      def initialize(key:, label:, sort: true, width: nil, main: false) = super
    end

    BOX = "overflow-hidden rounded-lg border border-border bg-background shadow-xs"
    PLAIN_HEAD = "px-3 py-2 text-left text-xs font-medium text-muted-foreground"

    # filters: an Anfs::Facets; path, link: the list's (a sidebar's: sidebar:); params: the page's
    # query (its page and per); fold: the sidebar's id when beside one, for its arrow; name: the
    # classes' prefix; noun, label: the pager's; sort_class: the phone's Sort select's own
    def initialize(filters:, columns:, sidebar: nil, path: sidebar&.path, link: sidebar&.link || {}, params: {}, # rubocop:disable Metrics/ParameterLists
                   fold: sidebar&.id, name: "list", noun: "rows", label: "#{name.capitalize} pages", sort_class: nil)
      @filters = filters
      @columns = columns
      @path = path
      @link = link
      @params = params
      @fold = fold
      @name = name
      @noun = noun
      @label = label
      @sort_class = sort_class
    end

    def view_template
      pager = paged
      return nothing if pager.count.zero?

      before(pager)
      phone_sort
      folding { shell(pager) }
      render Pager.new(pager:, noun: @noun, label: @label, link: @link)
      after(pager)
    end

    private

    # The subclass's: a row of the table
    def row(record) = raise(NotImplementedError, "#{self.class}#row")

    attr_reader :columns

    def records = @filters.shown

    # The page shown (an Anfs::Pager): of records, which the page has whole; a list its server pages
    # gives its source instead (Anfs::Pager.new(path:, params:) { |offset, limit| ... })
    def paged = Anfs::Pager.of(records, path: @path, params: @params)
    def before(_pager) = nil
    def after(_pager) = nil

    # The table in its box (ruby_ui's Table)
    def shell(pager)
      div(class: "#{@name}-list @container #{BOX}") do
        render RubyUI::Table.new(**table_attrs) do
          render RubyUI::TableHeader.new(class: "bg-muted/40 max-sm:hidden") do
            render RubyUI::TableRow.new(class: "hover:bg-transparent") { headers }
          end
          body(pager.rows)
        end
      end
    end

    def body(rows) = render(RubyUI::TableBody.new(class: "max-sm:block")) { rows.each { row(it) } }

    # The table's class and, with a main column, its place (data-main, 1-based: app.tailwind.css's
    # list-fit sizes the columns by it); classes: the subclass's own, added. A table of the same
    # columns elsewhere on the page (a folded part of the list) takes these too.
    def table_attrs(classes = nil)
      main = columns.index(&:main)
      layout = main ? "list-fit table-auto" : "table-fixed"
      { class: ["#{@name}-table", layout, "max-sm:block", classes].compact.join(" "),
        data: (main ? { main: main + 1 } : {}) }
    end

    def headers
      columns.each do |column|
        next th(class: "#{PLAIN_HEAD} #{column.width}".strip) { column.label } unless column.sort

        render SortHead.new(sort: @filters.sort, key: column.key, href: @filters.sorted(@path, column.key),
                            link: @link, class: "px-3 text-xs #{column.width}".strip)
      end
    end

    # The headers' choice where they are hidden (a phone)
    def phone_sort
      params = @filters.pairs.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      render SortSelect.new(sort: @filters.sort, path: @path, params:, link: @link,
                            class: "#{@name}-sort mb-2 block sm:hidden #{@sort_class}".strip)
    end

    # The arrow too, when beside a sidebar: a folded sidebar comes back from here. An Empty (what is
    # empty, what to do next, its action: Clear the filters when a filter is set)
    def nothing
      folding do
        filtered = @filters.any?
        render Empty.new(title: none_text.strip, compact: true, class: "#{@name}-none",
                         description: (filtered ? "A filter hides the rest." : none_hint)) do
          next unless filtered

          a(href: @filters.cleared(@path), data: @link, class: "text-sm font-medium underline underline-offset-4") do
            "Clear the filters"
          end
        end
      end
    end

    def none_text = "No #{@noun.delete_suffix("s")} matches. "

    # What to do when nothing is there and no filter is set (a subclass's: the command that adds one)
    def none_hint = nil

    # The sidebar's arrow (Views::FilterFold) at the top-left corner of what the block draws
    def folding(&)
      return yield unless @fold

      div(class: "relative") do
        render FilterFold.new(target: @fold)
        yield
      end
    end
  end
end
