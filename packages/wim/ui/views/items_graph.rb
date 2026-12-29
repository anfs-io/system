# frozen_string_literal: true

module Views
  module Items
    # The dependency graph of blocked_by_ids (anfs-rbv2c; wim graph show --json), on an item's page (its graph
    # both ways) and a unit's (its open items and what they wait on): the Mermaid flowchart
    # (anfs/ui's diagram), then the same as layers, each item a link (the diagram's nodes are not:
    # mermaid's strict security), with its depth and how many it unblocks. Nothing when there is no
    # graph, or wim could not read it.
    class Graph < Phlex::HTML
      include Parts

      # result: wim graph show's; id: the page's item (nil on a unit's); back: the way back its links carry
      def initialize(result:, id: nil, back: nil, title: "Dependencies")
        @result = result
        @id = id
        @back = back
        @title = title
      end

      def view_template
        return unless @result&.ok?

        @rows = Array(@result.rows)
        return unless WimUi::Graph.any?(@rows)

        section(class: "items-section items-graph", data: { graph: @id || "unit" }) do
          h2(class: "items-section-title") { @title }
          summary
          render Views::Markdown.new("```mermaid\n#{WimUi::Graph.mermaid(@rows)}\n```")
          layers
        end
      end

      private

      # The item's own place: what is in its way, its depth, what it unblocks
      def summary
        own = @rows.find(&:root)
        return p(class: "muted text-sm") { "#{@rows.count(&:depth)} open items; layer 0 can start." } unless own

        p(class: "items-graph-summary m-0 mb-2 text-sm text-muted-foreground") do
          if own.depth.nil?
            plain "Closed."
          elsif (way = WimUi::Graph.in_the_way(own, @rows)).any?
            plain "Waits on #{way.size}; depth #{own.depth}"
          else
            plain "Nothing open in its way: it can start"
          end
          plain "; unblocks #{own.unblocks_count}." if own.unblocks_count.to_i.positive?
        end
      end

      def layers
        ol(class: "items-graph-layers m-0 mt-2 list-none space-y-2 p-0 text-sm") do
          WimUi::Graph.layers(@rows).each do |depth, rows|
            li(data: { layer: depth.nil? ? "closed" : depth }) do
              h3(class: "m-0 mb-1 text-xs font-semibold text-muted-foreground") do
                plain depth.nil? ? "Closed" : "Layer #{depth}"
                plain ": can start" if depth&.zero?
              end
              ul(class: "m-0 list-none space-y-1 p-0") { rows.each { node(it) } }
            end
          end
        end
      end

      def node(row)
        li(class: "flex min-w-0 items-baseline gap-2", data: { id: row.id }) do
          state_icon(row)
          a(href: item_href(row.id), class: "shrink-0 font-mono text-xs") { row.id }
          span(class: "min-w-0 truncate #{"font-semibold" if row.root}", title: row.title) { row.title.to_s }
          if row.unblocks_count.to_i.positive?
            span(class: "shrink-0 text-xs text-muted-foreground tabular-nums") { "unblocks #{row.unblocks_count}" }
          end
          badge("cycle", "warn", title: "In a loop of blocked_by_ids: wim validate") if row.cycle
        end
      end
    end
  end
end
