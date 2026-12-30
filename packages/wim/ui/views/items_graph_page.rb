# frozen_string_literal: true

module Views
  module Items
    # The item graph (/<org>/<space>/items/graph; elk, anfs-m8uj0, Q1-Q3; dill's phase 1, the plain
    # page): wim graph show --all --json's rows, every open item of the store (?unit=: the unit's,
    # and what they wait on), the recommended one first with its reason in words (wim's: the head of
    # wim list --unblocked among the rows in scope), then the layers: each row its state, id, title,
    # how many it unblocks and how many would be ready next, and "outside the unit" for a
    # prerequisite of another. No chart: phase 2a draws the map (Anfs::GraphLayout).
    class GraphPage < Phlex::HTML
      include Parts

      # result: wim graph show --all's; unit: the ?unit= asked (nil: every open item); admin: no
      # store's page (Admin's: every store's), which has no graph
      def initialize(result:, unit: nil, admin: false)
        @result = result
        @unit = unit
        @admin = admin
      end

      def view_template
        section(class: "items-graph-page", data: { graph: @unit || "all" }) do
          h2(class: "items-section-title") { @unit ? "Graph of #{@unit}" : "Graph" }
          next p(class: "muted text-sm") { "The graph is one store's: open a space's Items." } if @admin
          next failed unless @result&.ok?

          @rows = Array(@result.rows)
          next p(class: "muted text-sm") { "No open item#{" in #{@unit}" if @unit}." } if @rows.empty?

          recommended
          p(class: "muted m-0 mb-2 text-sm") { summary }
          layers
        end
      end

      private

      def failed = p(class: "muted text-sm") { "wim could not read the graph: #{@result&.error}" }

      def summary
        open = @rows.count(&:depth)
        "#{open} open item#{"s" unless open == 1}#{" with what they wait on" if @unit}; layer 0 can start."
      end

      # The recommended item and why, in wim's words; none when nothing in scope can start
      def recommended
        row = @rows.find(&:recommended)
        div(class: "items-graph-next mb-3 rounded-lg border border-border px-3 py-2 text-sm",
            data: { recommended: row&.id }) do
          next plain("Nothing in scope can start now.") unless row

          span(class: "font-semibold") { "Next: " }
          a(href: item_href(row.id), class: "font-mono text-xs") { row.id }
          plain " "
          span { row.title.to_s }
          p(class: "m-0 mt-1 text-muted-foreground") { row.reason.to_s }
        end
      end

      def layers
        ol(class: "items-graph-layers m-0 list-none space-y-3 p-0 text-sm") do
          WimUi::Graph.layers(@rows).each do |depth, rows|
            li(data: { layer: depth.nil? ? "closed" : depth }) do
              h3(class: "m-0 mb-1 text-xs font-semibold text-muted-foreground") { layer_title(depth, rows) }
              ul(class: "m-0 list-none space-y-1 p-0") { rows.each { node(it) } }
            end
          end
        end
      end

      def layer_title(depth, rows)
        return "Closed (#{rows.size})" if depth.nil?

        "Layer #{depth}#{": can start" if depth.zero?} (#{rows.size})"
      end

      def node(row)
        li(class: "flex min-w-0 flex-wrap items-baseline gap-x-2 gap-y-0.5", data: { id: row.id }) do
          state_icon(row)
          a(href: item_href(row.id), class: "shrink-0 font-mono text-xs") { row.id }
          span(class: "min-w-0 truncate #{"font-semibold" if row.recommended}", title: row.title) { row.title.to_s }
          facts(row)
        end
      end

      def facts(row)
        fact("unblocks #{row.unblocks_count}") if row.unblocks_count.to_i.positive?
        ready = Array(row.ready_next_ids).size
        fact("#{ready} ready next", title: Array(row.ready_next_ids).join(", ")) if ready.positive?
        fact("outside the unit") if row.in_scope == false
        badge("cycle", "warn", title: "In a loop of blocked_by_ids: wim validate") if row.cycle
      end

      def fact(text, title: nil)
        span(class: "shrink-0 text-xs text-muted-foreground tabular-nums", title:) { text }
      end
    end
  end
end
