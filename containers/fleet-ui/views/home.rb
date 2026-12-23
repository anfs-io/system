# frozen_string_literal: true

module Views
  # The fleet ui's Home (anfs-k61py: anfs's ui's System before): this node in its fleet (fleet
  # show), every kind at a glance (a card each: its count, a bar of its statuses, each status a
  # link to them), the ui's performance, Open on your phone, then the sources against the kinds.
  class Home < Phlex::HTML
    include Sortable

    TONE_TEXT = { warn: "text-warning", bad: "text-destructive" }.freeze

    # fleet: fleet show's Result (this machine's fleet; its error when it is in none); tailnet, hosts:
    # the phone section's (Views::Phone); tiles: the ui's performance's (Anfs::TelemetryStatus#tiles)
    def initialize(store:, fleet:, plugin_failures: [], tailnet: nil, hosts: [], tiles: []) # rubocop:disable Metrics/ParameterLists
      @store = store
      @fleet = fleet
      @plugin_failures = plugin_failures
      @entries = [TelemetryTiles.new(tiles:), Phone.new(tailnet:, hosts:)]
    end

    def view_template
      div(id: "home") do
        header(class: "page-head") { h1 { "This node" } }
        plugin_failures
        render FleetCard.new(result: @fleet)
        section(class: "tiles mb-7 grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3") do
          Anfs::KINDS.each_value { |kind| tile(kind, @store[kind.key]) }
        end
        # the ui's performance, the phone's QR code
        @entries.each { render it }
        h2(class: "mb-2 text-sm font-semibold") { "Sources and what they provide" }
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
      render RubyUI::Card.new(class: "tile rounded-lg px-4 py-3 shadow-xs transition-colors hover:border-ring") do
        a(href: kind.path, class: "tile-head flex min-h-8 items-baseline justify-between hover:no-underline") do
          span(class: "font-medium") { kind.label }
          strong(class: "text-xl leading-none font-semibold tabular-nums") do
            snapshot&.result&.ok? ? snapshot.result.rows.size.to_s : "–"
          end
        end
        if snapshot.nil?
          render Loading.new(lines: 2)
        elsif snapshot.result.ok?
          breakdown(kind, Anfs.tally(kind, snapshot.result.rows))
        else
          p(class: "tone-bad m-0 text-xs [overflow-wrap:anywhere]") { snapshot.result.error.lines.first }
        end
      end
    end

    def breakdown(kind, tally)
      render Bar.new(tally) unless tally.empty?
      ul(class: "legend m-0 mt-2 flex list-none flex-wrap gap-x-3 gap-y-1 p-0 text-xs") do
        tally.each do |status, count|
          tone = Anfs.tone(status)
          li do
            a(href: filter_href(kind, "status", status),
              class: "inline-flex min-h-6 items-center #{TONE_TEXT.fetch(tone, "text-muted-foreground")}") do
              span(class: "mr-1 font-semibold tabular-nums") { count.to_s }
              plain status
            end
          end
        end
      end
    end

    # Kinds whose rows belong to a source, as columns; organisations as rows (a resource's
    # address names its organisation, never one of its sources: anfs/pcm), each with its sources.
    def matrix
      kinds = Anfs::KINDS.values.select { it.sourced == true }
      by_source = kinds.to_h { |kind| [kind.key, @store.rows(kind.key).group_by(&kind.source)] }
      sources = @store.rows("sources").group_by { Anfs.org_of(it) }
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

    # <sources>: the organisation's rows of Sources (nil: none, "not a source"); a badge each, its
    # title the source's id
    def matrix_row(name, sources, kinds, by_source)
      tr do
        th(scope: "row", data: { sort_value: name }) do
          plain name
          whitespace
          sources&.each { render Badge.new(it.status, title: it.source) } || span(class: "muted") { "not a source" }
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

    def filter_href(kind, field, value) = "#{kind.path}?q=#{field}:#{value.tr(" ", "-")}"
  end
end
