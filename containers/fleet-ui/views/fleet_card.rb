# frozen_string_literal: true

module Views
  # This machine's fleet (fleet show): its organisation, the node it is, how many nodes, the source
  # holding this node's entry; when it is in none, fleet's message and how to join one
  class FleetCard < Phlex::HTML
    FIELDS = { "fleet" => "Fleet", "node" => "This node", "nodes" => "Nodes", "source" => "Source",
               "origin" => "Repository", "path" => "Clone" }.freeze

    def initialize(result:) = @result = result

    def view_template
      section(id: "fleet", aria_labelledby: "fleet-title", class: "mb-7") do
        h2(id: "fleet-title", class: "mb-2 text-sm font-semibold") { "Fleet" }
        render RubyUI::Card.new(class: "rounded-lg p-4 shadow-xs sm:p-5") do
          @result.ok? ? facts(@result.rows) : none
        end
      end
    end

    private

    def facts(fleet)
      dl(class: "m-0 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm") do
        FIELDS.each do |key, label|
          dt(class: "text-muted-foreground") { label }
          dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { value(key, fleet.public_send(key)) }
        end
      end
    end

    def value(key, value)
      return span(class: "muted") { "–" } if value.to_s.empty?
      return a(href: Nodes.path(value)) { value.to_s } if key == "node"
      return a(href: Nodes::PATH) { value.to_s } if key == "nodes"

      %w[path origin].include?(key) ? code { value.to_s } : plain(value.to_s)
    end

    def none
      p(class: "m-0 font-medium") { "This machine is in no fleet" }
      p(class: "m-0 mt-1 text-sm text-muted-foreground [overflow-wrap:anywhere]") { @result.error.to_s.lines.first }
      p(class: "m-0 mt-2 text-sm") do
        plain "Join its organisation's fleet in a terminal: "
        code { "fleet join <organization>" }
      end
    end
  end
end
