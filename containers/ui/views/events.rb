# frozen_string_literal: true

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
    include Sortable
    include Clock
    include ActivityTabs

    # params: the page's query (?page=, ?per=: Anfs::Pager)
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

        pager = Anfs::Pager.new(@events, path: "/events", params: @params)
        div(class: "scroll") do
          sortable_table("events") do
            thead do
              tr do
                sort_header("Time", type: "time")
                %w[Type Subject Space By].each { sort_header(it) }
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
        td(data: { sort_value: sort_value(entry.time) }) { clock(entry.time) }
        td { code(class: "rounded bg-muted px-1.5 py-0.5") { entry.type } }
        td { entry.subject || span(class: "muted") { "–" } }
        td { entry.space }
        td { entry.by }
      end
    end
  end
end
