# frozen_string_literal: true

# Its columns are Anfs::Sort's, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/sort"

module Views
  # One line on the bus: connected, connecting, unreachable (down) with why and the next try, or
  # broken (core/nats's credentials missing: reinstall it).
  class BusLine < Phlex::HTML
    include Clock

    # The state at a glance: a dot in its tone, pulsing while it connects
    TONES = { connected: "bg-success", broken: "bg-destructive", unreachable: "bg-destructive" }.freeze

    def initialize(bus:)
      @bus = bus
    end

    def view_template
      p(class: "bus flex flex-wrap items-center gap-x-1") do
        dot
        case @bus.state
        when :connected
          span(class: "tone-good") { "Bus connected" }
          plain " since "
          clock(@bus.since)
          plain " (#{@bus.detail}): lists change as events come."
        when :broken
          strong(class: "tone-bad") { "Bus broken" }
          plain " since "
          clock(@bus.since)
          plain ": #{@bus.detail}. "
          plain "Lists are re-read every #{Anfs::RECONCILE / 60} minutes meanwhile."
        when :unreachable
          strong(class: "tone-bad") { "Bus unreachable" }
          plain " since "
          clock(@bus.since)
          plain ": #{@bus.detail}. "
          plain "Lists are re-read every #{Anfs::RECONCILE / 60} minutes meanwhile."
        else
          span(class: "muted") { "Bus: connecting…" }
        end
      end
    end

    private

    def dot
      span(class: "mr-1 inline-block size-2 shrink-0 rounded-full #{TONES.fetch(@bus.state, "bg-ring animate-pulse")}",
           aria_hidden: "true")
    end
  end

  # The latest events from the bus, newest first: the bus made visible.
  class Events < Phlex::HTML
    include Clock
    include ActivityTabs

    # The columns a header sorts by (Anfs::Sort, anfs-6vcb: the whole log, then paged); none chosen,
    # the newest first
    COLUMNS = [
      Anfs::Sort::Column.new(key: "time", label: "Time", type: "time", value: :time.to_proc),
      Anfs::Sort::Column.new(key: "type", label: "Type", value: :type.to_proc),
      Anfs::Sort::Column.new(key: "subject", label: "Subject", value: :subject.to_proc),
      Anfs::Sort::Column.new(key: "space", label: "Space", value: :space.to_proc),
      Anfs::Sort::Column.new(key: "by", label: "By", value: :by.to_proc)
    ].freeze

    # params: the page's query (?page=, ?per=: Anfs::Pager; ?sort=, ?dir=: Anfs::Sort)
    def initialize(events:, bus:, params: {})
      @events = events
      @bus = bus
      @params = params
    end

    def view_template
      section(id: "events", class: "panel") do
        activity_head("/events")
        render BusLine.new(bus: @bus)
        if @events.empty?
          next render RubyUI::Card.new(class: "empty max-w-2xl rounded-lg p-5 text-muted-foreground shadow-xs") do
            "No events since the dashboard started."
          end
        end

        sort = Anfs::Sort.new(COLUMNS, params: @params)
        pager = Anfs::Pager.new(sort.apply(@events), path: "/events", params: @params)
        div(class: "scroll") do
          render SortSelect.new(sort:, path: "/events", params: @params)
          table(data: { sort_key: "events" }) do
            thead do
              tr do
                COLUMNS.each do |column|
                  render SortHead.new(sort:, key: column.key, href: sort.href("/events", @params, column.key),
                                      class: "px-3")
                end
              end
            end
            tbody { pager.rows.each { |entry| event_row(entry) } }
          end
        end
        render Pager.new(pager:, noun: "events", label: "Events pages")
        p(class: "muted") { "The latest #{Anfs::EventLog::KEEP}. Every one: anfs events ls --all" }
      end
    end

    private

    def event_row(entry)
      tr do
        td { clock(entry.time) }
        td { code(class: "rounded bg-muted px-1.5 py-0.5") { entry.type } }
        td { entry.subject || span(class: "muted") { "–" } }
        td { entry.space }
        td { entry.by }
      end
    end
  end
end
