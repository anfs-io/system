# frozen_string_literal: true

module Views
  # The fleet's nodes (fleet node list): a row each, this node marked, each a link to its entry
  class Nodes < Phlex::HTML
    include Sortable

    PATH = "/nodes"
    COLUMNS = { "Node" => "node", "OS" => "os", "Arch" => "arch", "Host" => "host", "Since" => "joined",
                "Source" => "source" }.freeze

    def self.path(node) = "#{PATH}/#{node}"

    def initialize(result:) = @result = result

    def view_template
      div(id: "nodes") do
        header(class: "page-head") { h1 { "Nodes" } }
        next failed unless @result.ok?
        next p(class: "muted") { "The fleet has no nodes yet." } if @result.rows.empty?

        div(class: "scroll") { nodes_table }
      end
    end

    private

    def nodes_table
      sortable_table("nodes") do
        thead { tr { COLUMNS.each_key { sort_header(it) } } }
        tbody { @result.rows.each { row(it) } }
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

    def failed
      p(class: "tone-bad [overflow-wrap:anywhere]") { @result.error.to_s.lines.first }
      p(class: "text-sm") do
        plain "This machine joins its organisation's fleet with "
        code { "fleet join <organization>" }
      end
    end
  end

  # One node's entry (fleet node show): its facts, its organisations, where the entry is
  class Node < Phlex::HTML
    FIELDS = { "host" => "Host", "os" => "OS", "arch" => "Arch", "joined" => "Joined", "source" => "Source",
               "path" => "Entry" }.freeze

    def initialize(name:, result:)
      @name = name
      @result = result
    end

    def view_template
      div(id: "node") do
        render Crumbs.new(trail: [["Nodes", Nodes::PATH], [@name, nil]])
        header(class: "page-head") { h1 { @name } }
        next p(class: "tone-bad [overflow-wrap:anywhere]") { @result.error.to_s.lines.first } unless @result.ok?

        facts(@result.rows)
      end
    end

    private

    def facts(node)
      render RubyUI::Card.new(class: "rounded-lg p-4 shadow-xs sm:p-5") do
        dl(class: "m-0 grid grid-cols-[auto_1fr] gap-x-4 gap-y-1 text-sm") do
          FIELDS.each do |key, label|
            dt(class: "text-muted-foreground") { label }
            dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { fact(key, node.public_send(key)) }
          end
          dt(class: "text-muted-foreground") { "Organisations" }
          dd(class: "m-0") { organizations(Array(node.organizations)) }
        end
        p(class: "m-0 mt-3 text-xs text-muted-foreground") { "This node" } if node.this == true
      end
    end

    def fact(key, value) = key == "path" ? code { value.to_s } : plain(value.to_s)

    def organizations(names)
      return span(class: "muted") { "none" } if names.empty?

      names.each { render Badge.new(it, tone: :mute) }
    end
  end
end
