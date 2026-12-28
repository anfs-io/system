# frozen_string_literal: true

module Views
  # Home (anfs-xhlj S2 B): what needs you, in order: what waits on you (the plugins' attention:
  # Items' Waiting on you), what is broken (a status in a bad tone, the bus down, a plugin that did
  # not load, a command that failed today), what is behind (a status in a warn tone: outdated,
  # unpushed, dirty); each a line linking to the filtered list. Then one compact row of counts per
  # kind. On a quiet day it is short, and says so. The machine's inventory is the fleet ui's (anfs-k61py).
  class Overview < Phlex::HTML
    # A line of Broken or Behind: how many, of what, the link
    Line = Data.define(:count, :text, :href)

    SHOWN = 3
    DAY = 86_400

    # plugin_failures: the plugins that did not load (Anfs::Plugins#failures); needs: the plugins'
    # attention ([[Anfs::Plugin::Attention, [Anfs::Plugin::Line]]]); jobs: the commands run from here
    # fleet: the fleet ui's address (_ANFS_UI_FLEET_URL), its link after the counts, or nil; hub:
    # Help's sections (a phone's Help, below); banners: the plugins' (Anfs::Plugin#banners), after
    # the ui's own; dismissed: the banner ids this browser dismissed (Views::Banner)
    def initialize(store:, bus:, plugin_failures: [], needs: [], jobs: [], fleet: nil, hub: [], banners: [], # rubocop:disable Metrics/ParameterLists
                   dismissed: [])
      @store = store
      @bus = bus
      @plugin_failures = plugin_failures
      @needs = needs
      @jobs = jobs
      @fleet = fleet
      @hub = hub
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
        # Help, a phone's way to it (the rail's foot on a desktop: anfs-nqwgb 6)
        div(class: "pt-4 md:hidden") { render HelpPages::Entry.new(hub: @hub) }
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

    # Every kind's count, one compact row, each a link; then the fleet ui's, when there is one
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
        a(href: @fleet, class: "inline-flex min-h-8 items-center font-medium text-primary") { "Fleet ›" } if @fleet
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
        lines << Line.new(count: 1, text: "Plugin not loaded: #{failure.dir} (#{failure.error})", href: Anfs::ADMIN)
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
end
