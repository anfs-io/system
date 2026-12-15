# frozen_string_literal: true

module Views
  # Everything at a glance: a tile per kind, then sources against kinds.
  class Overview < Phlex::HTML
    include Sortable

    # plugin_failures: the plugins that did not load (Anfs::Plugins#failures), named with their error
    def initialize(store:, bus:, plugin_failures: [])
      @store = store
      @bus = bus
      @plugin_failures = plugin_failures
    end

    def view_template
      div(id: "overview") do
        a(href: "/events") { render BusLine.new(bus: @bus) }
        plugin_failures
        section(class: "tiles mb-7 grid grid-cols-2 gap-3 sm:grid-cols-[repeat(auto-fill,minmax(210px,1fr))]") do
          Anfs::KINDS.each_value { |kind| tile(kind, @store[kind.key]) }
        end
        matrix
      end
    end

    private

    def plugin_failures
      @plugin_failures.each do |failure|
        p(class: "plugin-failure tone-bad") do
          plain "Plugin not loaded: "
          code { failure.dir }
          plain " (#{failure.error})"
        end
      end
    end

    # A kind as a card (ruby_ui's): its count, a bar of its statuses, each status a link to them
    def tile(kind, snapshot)
      render RubyUI::Card.new(class: "tile rounded-lg p-4 shadow-xs transition-colors hover:border-ring") do
        a(href: "/#{kind.key}", class: "tile-head mb-3 flex items-baseline justify-between hover:no-underline") do
          span(class: "text-sm font-medium text-muted-foreground") { kind.label }
          strong(class: "text-2xl leading-none font-semibold tabular-nums") do
            snapshot&.result&.ok? ? snapshot.result.rows.size.to_s : "–"
          end
        end
        if snapshot.nil?
          render Loading.new
        elsif snapshot.result.ok?
          breakdown(kind, Anfs.tally(kind, snapshot.result.rows))
        else
          p(class: "tone-bad m-0 text-xs [overflow-wrap:anywhere]") { snapshot.result.error.lines.first }
        end
      end
    end

    def breakdown(kind, tally)
      render Bar.new(tally)
      ul(class: "legend m-0 mt-2.5 list-none space-y-0.5 p-0 text-xs") do
        tally.each do |status, count|
          li do
            a(href: filter_href(kind, "status", status), class: "tone-#{Anfs.tone(status)}") do
              span(class: "tabular-nums") { count.to_s }
              plain " #{status}"
            end
          end
        end
      end
    end

    # Kinds whose rows belong to a source, as columns; sources as rows.
    def matrix
      kinds = Anfs::KINDS.values.select { it.sourced == true }
      by_source = kinds.to_h { |kind| [kind.key, @store.rows(kind.key).group_by(&kind.source)] }
      sources = @store.rows("sources").to_h { [it["source"], it] }
      aliases = sources.keys | by_source.values.flat_map(&:keys).compact.sort

      div(class: "scroll") do
        sortable_table("overview", class: "matrix") do
          thead do
            tr do
              sort_header("Source")
              kinds.each { sort_header(it.label, type: "number") }
            end
          end
          tbody do
            aliases.each { |name| matrix_row(name, sources[name], kinds, by_source) }
          end
        end
      end
    end

    def matrix_row(name, source, kinds, by_source)
      tr do
        th(scope: "row", data: { sort_value: name }) do
          plain name
          whitespace
          source ? render(Badge.new(source["status"])) : span(class: "muted") { "not a source" }
        end
        kinds.each do |kind|
          rows = by_source.dig(kind.key, name)
          td(data: { sort_value: rows&.size.to_s }) { rows ? cell(kind, name, rows) : span(class: "muted") { "·" } }
        end
      end
    end

    def cell(kind, name, rows)
      a(href: filter_href(kind, "source", name)) do
        plain rows.size.to_s
        render Bar.new(Anfs.tally(kind, rows))
      end
    end

    def filter_href(kind, field, value)
      "/#{kind.key}?q=#{field}:#{value.tr(" ", "-")}"
    end
  end
end
