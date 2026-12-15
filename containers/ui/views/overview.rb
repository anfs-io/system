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
        section(class: "tiles") do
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

    def tile(kind, snapshot)
      article(class: "tile") do
        a(href: "/#{kind.key}", class: "tile-head") do
          span { kind.label }
          strong { snapshot&.result&.ok? ? snapshot.result.rows.size.to_s : "–" }
        end
        if snapshot.nil?
          p(class: "muted") { "Loading…" }
        elsif snapshot.result.ok?
          breakdown(kind, Anfs.tally(kind, snapshot.result.rows))
        else
          p(class: "tone-bad") { snapshot.result.error.lines.first }
        end
      end
    end

    def breakdown(kind, tally)
      render Bar.new(tally)
      ul(class: "legend") do
        tally.each do |status, count|
          li do
            a(href: filter_href(kind, "status", status), class: "tone-#{Anfs.tone(status)}") { "#{count} #{status}" }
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
