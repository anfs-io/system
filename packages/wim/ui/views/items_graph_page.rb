# frozen_string_literal: true

module Views
  module Items
    # The item graph (/<org>/<space>/items/graph; elk, anfs-m8uj0, Q1-Q6; dill's phase 2a): the
    # ui-kit's map (Views::GraphMap, Anfs::GraphLayout's columns of distance) of the store's open
    # items (wim graph show --all), filtered as the list is (the same sidebar, lib/filters.rb: ?unit=
    # is its Unit facet), each shown item's open prerequisites pulled in and said to be outside the
    # filter, so a chain is never cut; Ready is the state=ready filter. The selection (?at=, else
    # the recommended item, wim's) is lit with its path; its bar's link, and each independent
    # item's, opens the peek. Admin's is no store's.
    class GraphPage < Phlex::HTML
      include Parts

      LEGEND = [%w[ready Ready], %w[active Active], %w[blocked Blocked], ["waiting", "Draft or waiting"]].freeze

      # The map, its marks the items' (a state's shape, P0 and P1, what waits on you)
      class Map < Views::GraphMap
        include Parts

        private

        # (blocked as the card says it, the graph's own)
        def mark(card) = card.item ? state_icon(card.item, *("blocked" if card.status == "blocked")) : super

        def badges(card)
          return unless card.item

          priority_mark(card.item)
          needs_mark(card.item)
        end
      end

      # result: wim graph show --all's; filters: the list's (lib/filters.rb), over the models' items;
      # path: the page's; at: the selection asked (?at=); admin: no store's page (Admin's)
      def initialize(result: nil, filters: nil, path: nil, at: nil, admin: false)
        @result = result
        @filters = filters
        @path = path
        @at = at
        @admin = admin
      end

      def view_template
        section(class: "items-graph-page flex min-h-0 flex-col gap-3") do
          next one_store if @admin
          next failed unless @result&.ok?

          ready_toggle
          render Map.new(cards:, at: @at, recommended: @recommended, legend: LEGEND, empty:,
                         label: "The item graph") { clear_link if @filters.any? }
        end
      end

      private

      def one_store
        render Views::Empty.new(title: "The graph is one store's",
                                description: "Open a space's Items: its graph is its store's open items.")
      end

      def failed
        render Views::Empty.new(title: "wim could not read the graph", description: @result&.error.to_s)
      end

      def empty
        return { title: "No open item matches", description: "A filter hides the rest." } if @filters.any?

        { title: "No open item", description: "Every item here is done or dropped." }
      end

      def clear_link = a(href: @filters.cleared(@path), class: "text-sm font-medium") { "Clear the filters" }

      # Every open item, or the ready ones (the state filter: state=ready)
      def ready_toggle
        all = @filters.without(@path, "state")
        ready = @filters.only(@path, "state", "ready")
        states = Array(@filters.active.find { |facet, _| facet.key == "state" }&.last)
        current = if states.empty? then all
                  elsif states == ["ready"] then ready
                  end
        div(class: "flex flex-wrap items-center gap-3") do
          render Views::Segmented.new(segments: [["All open", all], ["Ready", ready]], current:, label: "Show")
          p(class: "m-0 text-sm text-muted-foreground") { summary }
        end
      end

      def summary
        size = cards.size
        outside = cards.count(&:outside)
        "#{size} open item#{"s" unless size == 1}#{", #{outside} outside the filter" if outside.positive?}"
      end

      # The open items the filters show (the graph's rows: wim's order, the recommended first), and
      # each one's open prerequisites, transitively (outside the filter)
      def cards
        @cards ||= begin
          rows = Array(@result.rows).select { it.depth || it.cycle }
          by_id = rows.to_h { [it.id, it] }
          shown = @filters.apply.map(&:id).select { by_id.key?(it) }
          ids = prerequisites(shown, by_id)
          items = @filters.items.to_h { [it.id, it] }
          # wim's recommendation, when the filters show it (not a prerequisite pulled in)
          @recommended = rows.find { it.recommended && shown.include?(it.id) }&.id
          rows.select { ids.include?(it.id) }.map { card(it, items[it.id], ids, outside: !shown.include?(it.id)) }
        end
      end

      def prerequisites(shown, by_id)
        ids = shown.dup
        ids.each do |id| # grows as it walks
          Array(by_id.fetch(id).blocked_by_ids).each { ids << it if by_id.key?(it) && !ids.include?(it) }
        end
        ids.to_set
      end

      def card(row, item, ids, outside:)
        blockers = Array(row.blocked_by_ids).select { ids.include?(it) }
        Views::GraphMap::Card.new(id: row.id, step: (row.depth unless row.cycle), blockers:, title: row.title,
                                  href: item_href(row.id), status: status(row, item), outside:, item:,
                                  reasons: reasons(row, blockers, outside))
      end

      # ready: can start (nothing open in its way); active: work on it; blocked: an open item in its
      # way; waiting: anything else (a draft, waiting)
      # (blocked is the graph's own: its row says what is open in an item's way)
      def status(row, item)
        column = item ? WimUi.column(item) : row.state
        column = "blocked" if row.blocked && column.to_s == "ready"
        { "ready" => "ready", "active" => "active", "blocked" => "blocked" }.fetch(column.to_s, "waiting")
      end

      # Why it is where it is, in words: the bar's
      def reasons(row, blockers, outside)
        ready_next = Array(row.ready_next_ids).size
        [(row.reason if row.id == @recommended),
         ("Waits on #{blockers.join(", ")}" if row.blocked && blockers.any?),
         ("Unblocks #{row.unblocks_count}" if row.unblocks_count.to_i.positive?),
         ("#{ready_next} ready next" if ready_next.positive?),
         ("In a loop of blocked_by_ids: wim validate" if row.cycle),
         ("Outside the filter: a prerequisite of what it shows" if outside)].compact
      end
    end
  end
end
