# frozen_string_literal: true

module Views
  module Fleet
    # The fleet's nodes (anfs-0ha10: the fleet ui's Home and Nodes, in one page): this machine's fleet
    # (fleet show), its nodes (fleet node list: a row each, this node marked, each a link to its
    # entry), then how to open this ui on a phone (tsm serve list)
    class NodesPage < Phlex::HTML
      include Sortable

      COLUMNS = { "Node" => "node", "OS" => "os", "Arch" => "arch", "Host" => "host", "Since" => "joined",
                  "Repository" => "source" }.freeze

      def self.path(node = nil) = Anfs.place(nil, node ? "/nodes/#{node}" : "/nodes")

      # fleet, nodes: fleet show's and fleet node list's Results; tailnet: FleetUi::Tailnet's Snapshot;
      # hosts: the names the ui answers to
      def initialize(fleet:, nodes:, tailnet:, hosts: [])
        @fleet = fleet
        @nodes = nodes
        @tailnet = tailnet
        @hosts = hosts
      end

      def view_template
        div(id: "nodes", class: "max-w-5xl") do
          render PageHead.new(eyebrow: "Fleet", title: "Nodes",
                              description: "This machine's fleet and its nodes, from fleet show and fleet node list.")
          render FleetCard.new(result: @fleet)
          section(aria_labelledby: "nodes-title", class: "mb-7") do
            h2(id: "nodes-title", class: "mb-2 text-sm font-semibold") { "Nodes" }
            listing
          end
          render Phone.new(tailnet: @tailnet, hosts: @hosts)
        end
      end

      private

      def listing
        return p(class: "text-sm text-muted-foreground") { "None while this machine is in no fleet." } unless @nodes.ok?
        return p(class: "text-sm text-muted-foreground") { "The fleet has no nodes yet." } if @nodes.rows.empty?

        render RubyUI::Card.new(class: "overflow-hidden") do
          div(class: "scroll") do
            sortable_table("nodes") do
              thead { tr { COLUMNS.each_key { sort_header(it) } } }
              tbody { @nodes.rows.each { row(it) } }
            end
          end
        end
      end

      def row(node)
        tr do
          COLUMNS.each_value do |field|
            value = node.public_send(field).to_s
            td(data: { sort_value: value }) { field == "node" ? name(node) : plain(value) }
          end
        end
      end

      def name(node)
        a(href: self.class.path(node.node)) { node.node.to_s }
        whitespace
        render Badge.new("this node", tone: :good) if node.this == true
      end
    end

    # This machine's fleet (fleet show): its organisation, the node it is, how many nodes, the
    # repository holding this node's entry (one that holds instances); when it is in none, fleet's
    # message and how to join one
    class FleetCard < Phlex::HTML
      FIELDS = { "fleet" => "Fleet", "node" => "This node", "nodes" => "Nodes", "source" => "Repository",
                 "origin" => "Origin", "path" => "Clone" }.freeze

      def initialize(result:) = @result = result

      def view_template
        section(id: "fleet", aria_labelledby: "fleet-title", class: "mb-7") do
          h2(id: "fleet-title", class: "mb-2 text-sm font-semibold") { "This machine's fleet" }
          render RubyUI::Card.new(class: "p-4 sm:p-5") { @result.ok? ? facts(@result.rows) : none }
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
        return span(class: "text-muted-foreground") { "–" } if value.to_s.empty?
        return a(href: NodesPage.path(value)) { value.to_s } if key == "node"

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

    # One node's entry (fleet node show): its facts, its organisations, where the entry is
    class Node < Phlex::HTML
      FIELDS = { "host" => "Host", "os" => "OS", "arch" => "Arch", "joined" => "Joined",
                 "source" => "Repository", "path" => "Entry" }.freeze

      def initialize(name:, result:)
        @name = name
        @result = result
      end

      def view_template
        div(id: "node", class: "max-w-3xl") do
          render PageHead.new(eyebrow: "Node", title: @name, trail: [["Nodes", NodesPage.path], [@name, nil]])
          unless @result.ok?
            next p(class: "text-destructive [overflow-wrap:anywhere]") do
              @result.error.to_s.lines.first
            end
          end

          facts(@result.rows)
        end
      end

      private

      def facts(node)
        render RubyUI::Card.new(class: "p-4 sm:p-5") do
          dl(class: "m-0 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm") do
            FIELDS.each do |key, label|
              dt(class: "text-muted-foreground") { label }
              dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") do
                if key == "path"
                  code do
                    node.public_send(key).to_s
                  end
                else
                  node.public_send(key).to_s
                end
              end
            end
            dt(class: "text-muted-foreground") { "Organisations" }
            dd(class: "m-0") { organizations(Array(node.organizations)) }
          end
          p(class: "m-0 mt-3 text-xs text-muted-foreground") { "This node" } if node.this == true
        end
      end

      def organizations(names)
        return span(class: "text-muted-foreground") { "none" } if names.empty?

        names.each { render Badge.new(it, tone: :mute) }
      end
    end
  end
end
