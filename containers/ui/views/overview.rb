# frozen_string_literal: true

# Anfs::ADMIN (System's path), at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/kinds"

module Views
  # Home (anfs-xhlj S2 B): what needs you, in order: what waits on you (the plugins' attention:
  # Items' Waiting on you), what is broken (a status in a bad tone, the bus down, a plugin that did
  # not load, a command that failed today), what is behind (a status in a warn tone: outdated,
  # unpushed, dirty); each a line linking to the filtered list. Then one compact row of counts per
  # kind. On a quiet day it is short, and says so. The inventory itself is System's.
  class Overview < Phlex::HTML
    # A line of Broken or Behind: how many, of what, the link
    Line = Data.define(:count, :text, :href)

    SHOWN = 3
    DAY = 86_400

    # plugin_failures: the plugins that did not load (Anfs::Plugins#failures); needs: the plugins'
    # attention ([[Anfs::Plugin::Attention, [Anfs::Plugin::Line]]]); jobs: the commands run from here
    # tailnet: where the ui is on the tailnet (Anfs::Tailnet::Snapshot), for the phone's line;
    # banners: the plugins' (Anfs::Plugin#banners), after the ui's own; dismissed: the banner ids this
    # browser dismissed (Views::Banner)
    def initialize(store:, bus:, plugin_failures: [], needs: [], jobs: [], tailnet: nil, banners: [], # rubocop:disable Metrics/ParameterLists
                   dismissed: [])
      @store = store
      @bus = bus
      @plugin_failures = plugin_failures
      @needs = needs
      @jobs = jobs
      @tailnet = tailnet
      @banners = Anfs::Banners.ordered(Anfs::Banners.core(store:, bus:, plugin_failures:, jobs:) + banners)
      @dismissed = dismissed
    end

    def view_template
      div(id: "overview", class: "mx-auto max-w-3xl space-y-4") do
        h1(class: "sr-only") { "Home" }
        render Banner.new(banners: @banners, dismissed: @dismissed)
        waiting = @needs.reject { |_, lines| lines.empty? }
        waiting.each { |attention, lines| attention_card(attention, lines) }
        shown = [["Broken", broken_lines, "text-destructive"], ["Behind", lines(:warn), "text-warning"]]
                .reject { |_, lines, _| lines.empty? }
        shown.each { |title, lines, tone| card(title, lines, tone:) }
        quiet if waiting.empty? && shown.empty?
        counts
        render PhoneHint.new(tailnet: @tailnet)
      end
    end

    private

    def attention_card(attention, lines)
      section_card(attention.label, lines.size, attention.path, tone: "text-warning") do
        ul(class: "m-0 list-none divide-y divide-border p-0") do
          lines.first(SHOWN).each do |line|
            li { row_link(line.href, line.text, note: line.note) }
          end
          li { row_link(attention.path, "#{lines.size - SHOWN} more", muted: true) } if lines.size > SHOWN
        end
      end
    end

    def card(title, lines, tone:)
      section_card(title, lines.sum(&:count), nil, tone:) do
        ul(class: "m-0 list-none divide-y divide-border p-0") do
          lines.each { |line| li { row_link(line.href, line.text, count: line.count) } }
        end
      end
    end

    # A section of Home: its heading with how many, and its lines (ruby_ui's Card)
    def section_card(title, total, href, tone:, &)
      render RubyUI::Card.new(class: "overflow-hidden rounded-lg shadow-xs") do
        header(class: "flex items-baseline gap-2 px-4 pt-3 pb-1") do
          h2(class: "m-0 text-sm font-semibold") { href ? a(href:) { title } : plain(title) }
          span(class: "text-sm font-semibold tabular-nums #{tone}") { total.to_s }
        end
        yield
      end
    end

    # One line: 44px tall on a phone, the whole of it a link
    def row_link(href, text, count: nil, note: nil, muted: false)
      a(href:, class: "flex min-h-11 items-center gap-3 px-4 py-2 text-sm hover:bg-accent hover:no-underline " \
                      "#{"text-muted-foreground" if muted}") do
        span(class: "w-8 shrink-0 text-right font-semibold tabular-nums") { count.to_s } if count
        span(class: "min-w-0 flex-1 truncate") { text }
        span(class: "shrink-0 text-xs text-muted-foreground") { note } if note
        span(class: "shrink-0 text-muted-foreground", aria_hidden: "true") { "›" }
      end
    end

    def quiet
      render RubyUI::Card.new(class: "rounded-lg p-5 shadow-xs") do
        p(class: "m-0 font-medium") { "Nothing needs you." }
        p(class: "m-0 mt-1 text-sm text-muted-foreground") do
          "Nothing waits on you, nothing is broken, nothing is behind."
        end
      end
    end

    # Every kind's count, one compact row, each a link (System has the rest)
    def counts
      nav(aria_label: "Counts", class: "flex flex-wrap gap-x-4 gap-y-1 px-1 pt-2 text-sm text-muted-foreground") do
        Anfs::KINDS.each_value do |kind|
          snapshot = @store[kind.key]
          a(href: kind.path, class: "inline-flex min-h-8 items-center gap-1 hover:text-foreground") do
            plain kind.label
            strong(class: "font-semibold text-foreground tabular-nums") do
              snapshot&.result&.ok? ? snapshot.result.rows.size.to_s : "–"
            end
          end
        end
        a(href: System::PATH, class: "inline-flex min-h-8 items-center font-medium text-primary") { "System ›" }
      end
    end
  end

  # Home's Broken and Behind
  class Overview
    private

    # Broken: the bus down, a plugin that did not load, a failed command today, then each kind's
    # statuses in a bad tone (a missing repository)
    def broken_lines
      lines = []
      lines << Line.new(count: 1, text: "Bus #{@bus.state}: #{@bus.detail}", href: Events::PATH) if bus_down?
      @plugin_failures.each do |failure|
        lines << Line.new(count: 1, text: "Plugin not loaded: #{failure.dir} (#{failure.error})", href: System::PATH)
      end
      failed = @jobs.select { it.status == Anfs::Jobs::FAILED && it.started_at > Time.now - DAY }
      if failed.any? # the latest's output (the list of them is gone: anfs-pl69r)
        lines << Line.new(count: failed.size, text: "commands failed today", href: "/commands/#{failed.first.id}")
      end
      lines + lines(:bad)
    end

    def bus_down? = @bus && %i[unreachable broken].include?(@bus.state)

    # Each kind's statuses in a tone, as lines: "30 packages outdated"
    def lines(tone)
      Anfs::KINDS.each_value.flat_map do |kind|
        rows = @store.rows(kind.key)
        Anfs.tally(kind, rows).filter_map do |status, count|
          next unless Anfs.tone(status) == tone

          Line.new(count:, text: "#{kind.label.downcase} #{status}",
                   href: "#{kind.path}?q=status:#{status.tr(" ", "-")}")
        end
      end
    end
  end

  # System: every kind at a glance (a card each: its count, a bar of its statuses, each status a
  # link to them), then organisations against kinds. On a phone it is the menu of kinds the tab bar opens.
  # System's page (Admin's)
  class System < Phlex::HTML
    PATH = "#{Anfs::ADMIN}/system".freeze
  end

  class System < Phlex::HTML
    include Sortable

    TONE_TEXT = { warn: "text-warning", bad: "text-destructive" }.freeze

    # tailnet, hosts: the phone section's (Views::Phone); hub: Help's sections; tiles: the ui's
    # performance's (Anfs::TelemetryStatus#tiles)
    def initialize(store:, plugin_failures: [], tailnet: nil, hosts: [], hub: [], tiles: []) # rubocop:disable Metrics/ParameterLists
      @store = store
      @plugin_failures = plugin_failures
      @entries = [TelemetryTiles.new(tiles:), Phone.new(tailnet:, hosts:), HelpPages::Entry.new(hub:)]
    end

    def view_template
      div(id: "system") do
        header(class: "page-head") { h1 { "System" } }
        plugin_failures
        section(class: "tiles mb-7 grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3") do
          Anfs::KINDS.each_value { |kind| tile(kind, @store[kind.key]) }
        end
        # the ui's performance, the phone's QR code, and Help (a phone's way to it: anfs-nqwgb 6)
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
