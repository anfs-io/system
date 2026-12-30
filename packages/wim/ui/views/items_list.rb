# frozen_string_literal: true

module Views
  module Items
    # The page's frame: the sidebar's form and links, the headers, the pager reload it and advance
    # the address bar, so the URL is the view
    FRAME = "items-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze

    # The filters beside the list (List and Board; anfs-oyg9s): anfs/ui's Views::FilterSidebar, the
    # one Activity has (its form, its fold, its phone sheet, its script: facets and filter-sidebar).
    # The search over id, name and title (/); every declared filter's choices as checkboxes, on the Board
    # each with how many items it would show given the others (the List counts none: counts: false,
    # anfs-c662z), a long list searchable in the page, its ticked left out or shown only by the link
    # beside its title; on the List, Group (none, the default, state, unit, area: anfs-6vcb). The order, the
    # grouping and the page size ride along as hidden fields; every link is the filters' (href), so
    # they carry them too.
    class Sidebar < Views::FilterSidebar
      ID = "item-filters"
      # A list longer than this has a search of its own
      FIND = 8

      def initialize(filters:, path:, counts: true) = super(filters:, id: ID, path:, frame: FRAME, counts:)

      private

      def list? = WimUi.bare(context[:app], path) == "/items"

      def hidden_fields
        not_fields
        hidden("group", @filters.group) if @filters.grouped?
        order_fields
      end

      def sections
        search(value: @filters.query, placeholder: "Search id, name or title…",
               label: "Search the id, name or title",
               max: WimUi::Filters::QUERY_MAX)
        @filters.facets.each do |facet|
          next if @filters.known(facet).empty?
          # the stores (its own and those above it, anfs-hw0r8): a choice only when there are two
          next if facet.key == "store" && @filters.known(facet).size < 2
          # what wim derives from blocked_by_ids: none said, no choice
          next if facet.key == "blocked" && (@filters.known(facet) - [Anfs::Facets::NONE]).empty?

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: FIND) { choice_label(facet, it) }
        end
        group_by if list?
      end

      def choice_label(facet, value)
        facet.key == "priority" && value != WimUi::Filters::NONE ? "P#{value}" : value
      end

      # Linear's Group: none, state, unit, area (when an item has one)
      def group_by
        bys = WimUi.areas?(@filters.items) ? WimUi::Filters::GROUPS : WimUi::Filters::GROUPS - ["area"]
        section("Group", role: "group", aria_label: "Group") do
          segmented(bys.map { [it, @filters.href(path, group: it), @filters.group == it, "Group: #{it}"] })
        end
      end
    end

    # The filtered items as a table (anfs-6vcb): one line each, a header per column that sorts the
    # whole filtered list on the server (Anfs::Sort over WimUi::SORT_COLUMNS: ?sort=, ?dir=; the
    # most urgent first by default, then the latest changed), then a page of it (Anfs::Pager). Not
    # grouped unless the bar's Group asks (?group=state|unit|area): then the groups in their order,
    # the sort within each, a group's header row counting all of it, "continued" when it began on the
    # page before. Done and dropped are history: left out (not rendered) unless a state filter asks;
    # what was closed this week is a folded table at the bottom, and all of it a link away.
    #
    # On a phone the headers are hidden and a row is two lines (its facts, then its title); a Sort
    # select (Views::SortSelect) makes the headers' choice. A row's title is its link (the whole row
    # opens it); every item link carries the list as it is (?back=), for the item's breadcrumb.
    class List < Views::ListTable
      include Parts

      CELL = "px-3 py-0 align-middle max-sm:border-0 max-sm:p-0"
      ROW = "items-row relative border-b border-border text-sm hover:bg-accent sm:h-9 max-sm:flex max-sm:flex-wrap " \
            "max-sm:items-center max-sm:gap-x-3 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
      # Each column is its content's width, the title the rest (the kit's main column, anfs-9oniv).
      # Where one hides: by the list's own width (the kit's box is a container, which the sidebar
      # beside it narrows), not the viewport's. As it narrows: the kind below 64rem, the age below
      # 56rem, the unit below 48rem, who it waits on (what the person acts on, the last) below 42rem,
      # with the state's word; the id, title, state and priority stay. On a phone the headers hide,
      # and the row's own rules.
      HIDES = { "kind" => "sm:@max-5xl:hidden", "updated" => "sm:@max-4xl:hidden", "unit" => "sm:@max-3xl:hidden",
                "waiting" => "sm:@max-2xl:hidden" }.freeze
      # The columns: WimUi::SORT_COLUMNS' (read when rendered: the views load before lib/)
      def self.columns
        @columns ||= WimUi::SORT_COLUMNS.map do |sort|
          Column.new(key: sort.key, label: sort.label, width: HIDES[sort.key], main: sort.key == "title")
        end
      end

      # params: the page's query (its page and per: Anfs::Pager; the filters, group and order are filters');
      # fold: the arrow that folds the sidebar, at the table's corner (the List's page: a unit's has none)
      def initialize(result:, filters:, path: "/items", column: nil, params: {}, fold: false) # rubocop:disable Lint/UnusedMethodArgument
        @result = result
        @group = filters.group
        super(filters:, columns: self.class.columns, path:, link: LINK, params:, fold: fold && Sidebar::ID,
              name: "items", noun: "items", sort_class: "[&>form]:border-0 [&>form]:p-0")
      end

      def view_template
        return failure(@result) unless @result&.ok?

        super
      end

      private

      # The items in the order asked, in their groups' order when grouped: [[group, item]]
      def records
        sorted = WimUi.ordered(@filters.shown, @filters.sort)
        groups = @filters.grouped? ? WimUi.group(sorted, @group) : [["", sorted]]
        @sizes = groups.to_h { |name, members| [name, members.size] }
        @ordered = groups.flat_map { |name, members| members.map { [name, it] } }
      end

      # This list as it is (its filters, group, order and page), for an item's way back
      def before(pager)
        href = @filters.href(@path)
        page = "#{href.include?("?") ? "&" : "?"}page=#{pager.page}"
        @back = pager.page == 1 ? href : "#{href}#{page}"
        @pager_from = pager.from
      end

      # A page past the last: no table
      def shell(pager) = (super unless pager.rows.empty?)

      def after(pager) = (history if pager.page >= pager.pages)

      def nothing
        super
        history
      end

      def none_text = @filters.closed.empty? ? "No item matches. " : "Nothing open matches. "

      def body(rows)
        return super(rows.map(&:last)) unless @filters.grouped?

        rows.chunk_while { |a, b| a.first == b.first }.each_with_index do |chunk, index|
          name = chunk.first.first
          continued = index.zero? && @pager_from > 1 && @ordered[@pager_from - 2].first == name
          group(name, chunk.map(&:last), size: @sizes[name], continued:)
        end
      end

      # size: the whole group's (the page may show part of it); continued: it began on the page before
      def group(name, items, size: items.size, continued: false)
        render RubyUI::TableBody.new(class: "items-group max-sm:block", data: { group: name }) do
          tr(class: "border-b border-border bg-muted max-sm:block") do
            th(colspan: WimUi::SORT_COLUMNS.size, scope: "rowgroup",
               class: "h-8 px-3 text-left text-xs font-semibold max-sm:block max-sm:py-1.5") do
              span(class: "inline-flex items-baseline gap-2") do
                plain label(name)
                span(class: "font-normal text-muted-foreground tabular-nums") { size.to_s }
                span(class: "items-continued font-normal text-muted-foreground") { "continued" } if continued
              end
              if @group == "unit" && !name.empty?
                a(href: paths.unit_path(name, repo: WimUi.field(items.first, :repo)),
                  class: "items-catalog-link float-right font-normal text-primary") { "unit" }
              end
            end
          end
          items.each { row(it) }
        end
      end

      def label(name)
        return "no #{@group}" if name.empty?

        @group == "state" ? WimUi::GROUP_LABELS.fetch(name, name) : name
      end
    end

    # A row of the list: the cells, in SORT_COLUMNS' order; on a phone line one is the state, the id
    # and its name, what waits on you, the priority, the unit and the age, line two the title
    class List
      private

      def row(item)
        tr(class: ROW, data: row_data(item)) do
          td(class: "#{CELL} id truncate text-xs text-muted-foreground") { id_alias(item) }
          td(class: "#{CELL} max-sm:order-last max-sm:block max-sm:w-full max-sm:min-w-0") do
            a(href: item_href(item.id, item.repo), title: item.title, data: peek(item),
              class: "title block truncate font-medium hover:no-underline after:absolute after:inset-0") do
              item.title
            end
          end
          td(class: "#{CELL} max-sm:-order-1") { state(item) }
          td(class: "#{CELL} text-xs text-muted-foreground max-sm:hidden #{HIDES["kind"]}") { item.kind.to_s }
          td(class: "#{CELL} #{"max-sm:hidden" if item.priority.nil?}") { priority(item) }
          td(class: "#{CELL} unit truncate text-xs text-muted-foreground #{HIDES["unit"]} " \
                    "max-sm:ml-auto max-sm:block") do
            item.unit_id.to_s
          end
          td(class: "#{CELL} #{HIDES["waiting"]} #{WimUi.waiting_on(item) ? "max-sm:block" : "max-sm:hidden"}") do
            waiting(item)
          end
          td(class: "#{CELL} age text-xs text-muted-foreground tabular-nums #{HIDES["updated"]}") do
            time(datetime: WimUi.updated(item), title: "Updated #{WimUi.updated(item)}") do
              WimUi.age(WimUi.updated(item)).to_s
            end
          end
        end
      end

      # Its id, then its name (the word it is said by, anfs-w6ker; a closed item may have none)
      def id_alias(item)
        span(class: "font-mono") { item.id }
        return unless item.name

        span(class: "items-alias ml-1.5 font-medium text-foreground", title: "Its name: said or typed for its id") do
          item.name
        end
      end

      # Its icon, and its word (on a phone, and in a narrow list, for a screen reader only); blocked, on
      # an open item that is not ready, beside it (what it waits on in the tooltips)
      def state(item)
        span(class: "flex items-center gap-1.5",
             title: (WimUi.waits_on(item, states) if WimUi.blocked?(item))) do
          state_icon(item)
          span(class: "text-xs text-muted-foreground max-sm:sr-only sm:@max-2xl:sr-only", aria_hidden: "true") do
            WimUi::GROUP_LABELS.fetch(WimUi.column(item), item.state.to_s)
          end
          blocked_mark(item)
        end
      end

      # P0 and P1 marked (anfs-xhlj 12), the others as a word, none a dash
      def priority(item)
        value = item.priority
        return priority_mark(item) if [0, 1].include?(value)
        return span(class: "text-xs text-muted-foreground", aria_label: "No priority") { "–" } if value.nil?

        span(class: "text-xs text-muted-foreground", title: "Priority #{value}") { "P#{value}" }
      end

      # You (its ask in a tooltip); nobody else
      def waiting(item)
        needs_mark(item) if item.needs == "person"
      end

      # Done this week, folded; then a link to all of the history
      def history
        closed = @filters.closed
        return if closed.empty?

        recent = closed.select { WimUi.recent?(it) }
        unless recent.empty?
          details(class: "items-recent @container mt-3 overflow-hidden rounded-lg border border-border " \
                         "bg-background") do
            summary(class: "flex min-h-9 cursor-pointer items-center gap-2 px-3 text-xs font-semibold") do
              plain "Done this week"
              span(class: "font-normal text-muted-foreground tabular-nums") { recent.size.to_s }
            end
            render RubyUI::Table.new(**table_attrs("border-t border-border")) do
              render RubyUI::TableHeader.new(class: "sr-only") { render(RubyUI::TableRow.new) { headers } }
              render(RubyUI::TableBody.new(class: "max-sm:block")) do
                WimUi.ordered(recent, @filters.sort).each { row(it) }
              end
            end
          end
        end
        p(class: "mt-3 text-sm") do
          a(href: @filters.href(@path, selected: @filters.selected.merge("state" => WimUi::Workflow.closed)),
            class: "text-primary", data: LINK) { "All done and dropped (#{closed.size}) ›" }
        end
      end
    end

    # Active (derived from git, read only), Ready, Draft, Done, of the filtered items: what is
    # moving first. S on a card sets its state. On a phone one column at a time (?column=, Ready by
    # default), chosen by a segmented control.
    class Board < Phlex::HTML
      include Parts

      DONE_SHOWN = 30
      TAGS_SHOWN = 3
      NO_UNIT = "No unit"
      SWITCH = "board-lanes-switch inline-flex h-7 items-center gap-1.5 rounded-md px-2 text-sm " \
               "text-muted-foreground hover:bg-accent hover:no-underline aria-pressed:bg-accent " \
               "aria-pressed:text-foreground"

      # params: ?lanes=unit, the board in a lane per unit (elk Q14: a view); it is not paged (its
      # columns, Done the latest DONE_SHOWN); fold: List's; questions: {item id => its open
      # questions} (dsm question list --state open), each card's ? count
      def initialize(result:, filters:, path: "/items/board", column: nil, params: {}, fold: false, questions: {})
        @fold = fold
        @result = result
        @filters = filters
        @path = path
        @column = WimUi::COLUMNS.key?(column.to_s) ? column.to_s : "ready"
        @lanes = params["lanes"] == "unit"
        @questions = questions || {}
      end

      def view_template
        return failure(@result) unless @result&.ok?

        board = WimUi.board(@filters.apply)
        # Blocked only when an item is (wim says which)
        board.delete("blocked") if board["blocked"].empty? && @column != "blocked"
        @back = column_href(@column) # an item's way back: this board as it is
        phone_columns(board)
        view_switch
        folding do
          next columns(board) unless @lanes

          lanes(board).each { |unit, lane| lane(unit, lane) }
        end
      end

      private

      def columns(board, lane: nil)
        wide = board.size > 4 ? "lg:grid-cols-3 xl:grid-cols-5" : "xl:grid-cols-4"
        div(class: "items-board grid items-start gap-3 sm:grid-cols-2 #{wide}") do
          board.each { |column, items| column(column, items, lane:) }
        end
      end

      # Columns or a lane per unit (?lanes=unit): a link that says which is on
      def view_switch
        div(class: "items-board-views mb-2 flex justify-end") do
          a(href: lanes_href, aria_pressed: @lanes.to_s, class: SWITCH) { "Lanes by unit" }
        end
      end

      def lanes_href
        href = @filters.href(@path)
        return href if @lanes

        "#{href}#{href.include?("?") ? "&" : "?"}lanes=unit"
      end

      # The board's columns split by unit, the units in name order, those with none last
      def lanes(board)
        units = board.values.flatten.map { it.unit_id.to_s }.uniq.sort_by { [it.empty? ? 1 : 0, it] }
        units.to_h do |unit|
          [unit, board.transform_values { |items| items.select { it.unit_id.to_s == unit } }]
        end
      end

      def lane(unit, board)
        count = board.values.sum(&:size)
        details(class: "items-lane mb-3 rounded-lg border border-border", open: true) do
          summary(class: "flex cursor-pointer items-center gap-2 px-3 py-2 text-sm font-semibold") do
            plain unit.empty? ? NO_UNIT : unit
            span(class: "count-chip") { count.to_s }
          end
          div(class: "px-2 pb-2") { columns(board, lane: unit) }
        end
      end

      # The phone's choice of column, with each one's count
      def phone_columns(board)
        nav(aria_label: "Columns", class: "mb-3 flex rounded-lg bg-muted p-1 sm:hidden") do
          board.each do |column, items|
            a(href: column_href(column), aria_current: ("page" if column == @column),
              class: "flex min-h-11 flex-1 items-center justify-center gap-1 rounded-md text-sm font-medium " \
                     "text-muted-foreground hover:no-underline aria-[current=page]:bg-background " \
                     "aria-[current=page]:text-foreground aria-[current=page]:shadow-sm") do
              plain WimUi::COLUMNS.fetch(column)
              span(class: "text-xs tabular-nums") { items.size.to_s }
            end
          end
        end
      end

      def column_href(column) = @filters.href(@path).then { "#{it}#{it.include?("?") ? "&" : "?"}column=#{column}" }

      def column(column, items, lane: nil)
        section(class: "items-column items-column-#{column} rounded-lg bg-muted p-2 " \
                       "#{"max-sm:hidden" unless column == @column}",
                aria_label: [lane, WimUi::COLUMNS.fetch(column)].compact.join(": ")) do
          h2(class: "m-0 mb-2 flex items-center gap-2 px-1 text-sm font-semibold") do
            state_icon({}, column)
            plain WimUi::COLUMNS.fetch(column)
            span(class: "count-chip") { items.size.to_s }
          end
          next if lane && items.empty?

          if column == "active"
            p(class: "m-0 mb-2 px-1 text-xs text-muted-foreground") { "Derived from git: read only." }
          elsif column == "blocked"
            p(class: "m-0 mb-2 px-1 text-xs text-muted-foreground") { "Ready, but waiting on an open item: read only." }
          end
          shown = column == "done" ? latest(items) : items
          shown.each { card(it, column) }
          if shown.size < items.size
            p(class: "m-0 px-1 text-xs text-muted-foreground") do
              "and #{items.size - shown.size} more in the list"
            end
          end
        end
      end

      # The sidebar's arrow (anfs/ui's Views::FilterFold) at the board's top-left corner
      def folding(&)
        return yield unless @fold

        div(class: "relative") do
          render Views::FilterFold.new(target: Sidebar::ID)
          yield
        end
      end

      # Done, the latest first (closed_at, else created_at), DONE_SHOWN of them
      def latest(items) = items.sort_by { "#{it.closed_at}#{it.created_at}" }.reverse.first(DONE_SHOWN)

      # Backlog.md's card (elk Q14): the id, its name and priority, its tasks at the right; the title
      # in two lines; the marks and tags as chips; the foot: its unit or date, its open questions
      # and progress
      def card(item, column)
        article(class: "items-card relative mb-2 flex flex-col gap-1.5 rounded-md border border-border bg-background " \
                       "px-3 py-2.5 shadow-xs hover:border-ring", data: row_data(item)) do
          div(class: "flex items-center gap-x-2 text-xs text-muted-foreground") do
            span(class: "whitespace-nowrap font-mono") { item.id }
            span(class: "items-alias truncate font-medium text-foreground") { item.name } if item.name
            priority_mark(item)
            span(class: "card-tasks ml-auto font-mono tabular-nums") { WimUi.tasks(item) } if WimUi.tasks(item)
          end
          a(href: item_href(item.id, item.repo), data: peek(item),
            class: "items-card-title line-clamp-2 text-sm font-medium leading-snug hover:no-underline " \
                   "after:absolute after:inset-0") do
            item.title
          end
          chips(item)
          waits_on(item) if WimUi.blocked?(item)
          card_foot(item, column)
        end
      end

      def chips(item)
        tags = Array(item.tags).first(TAGS_SHOWN)
        return unless tags.any? || item.needs == "person" || (WimUi.blocked?(item) && WimUi.column(item) != "blocked")

        div(class: "card-chips flex flex-wrap items-center gap-1") do
          needs_mark(item)
          blocked_mark(item)
          tags.each { span(class: "chip") { it } }
        end
      end

      def card_foot(item, column)
        div(class: "card-foot flex items-center gap-x-2 border-t border-border pt-1.5 text-xs text-muted-foreground") do
          span(class: "truncate") { @lanes ? WimUi.day(item.closed_at || item.created_at).to_s : item.unit_id.to_s }
          span(class: "ml-auto flex items-center gap-x-2") do
            if (asked = @questions[item.id].to_i).positive?
              span(class: "card-questions font-mono tabular-nums text-warning",
                   title: "#{asked} open question#{"s" unless asked == 1}") { "?#{asked}" }
            end
            progress_badge(item) unless column == "done"
          end
        end
      end

      # What a blocked card waits on: the entries of its blocked_by_ids still in its way
      def waits_on(item)
        p(class: "items-waits-on relative z-10 m-0 text-xs text-muted-foreground [overflow-wrap:anywhere]") do
          plain "Waits on "
          WimUi.in_the_way(item, states).each_with_index do |id, index|
            plain ", " if index.positive?
            id.to_s.include?(":") ? code { id } : item_link(id, repo: item.repo)
          end
        end
      end
    end
  end
end
