# frozen_string_literal: true

# Its columns are Anfs::EventFilters', at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/sort"
require_relative "../lib/anfs/pager"
require_relative "../lib/anfs/event_log"
require_relative "../lib/anfs/event_filters"
require_relative "../lib/anfs/event_description"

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

  # A severity as a dot in its tone and its word (debug, info, warn, error): only warn and error
  # are coloured. word: false shows the word to a screen reader only.
  class Severity < Phlex::HTML
    DOTS = { "error" => "bg-destructive", "warn" => "bg-warning", "info" => "bg-ring/50",
             "debug" => "border border-ring/60" }.freeze
    WORDS = { "error" => "tone-bad font-medium", "warn" => "tone-warn font-medium" }.freeze

    def initialize(severity, word: true)
      @severity = severity.to_s
      @word = word
    end

    def view_template
      span(class: "severity inline-flex items-center gap-1.5 whitespace-nowrap", data: { severity: @severity }) do
        span(class: "inline-block size-2 shrink-0 rounded-full #{DOTS.fetch(@severity, "bg-ring/50")}",
             aria_hidden: "true")
        span(class: "text-xs #{WORDS.fetch(@severity, "text-muted-foreground")} #{"sr-only" unless @word}") do
          @severity
        end
      end
    end
  end

  # Activity's first view (anfs-krb5q, anfs-wcnh2): the event log, every event (nothing hidden by
  # default), as a table the person filters from the sidebar beside it (Anfs::EventFilters: the
  # words, the time, the severity, the domains, the event types; a cell's link for subject, host,
  # space, actor; all in the URL), folds (group similar) and sorts, paged. Above the table, what
  # went wrong in the last day by domain, each a link to that list. A row opens the event's page.
  # The sidebar, the summary and the table are one Turbo frame: a filter, a sort or a page reloads
  # it and advances the address; the event stream refreshes the page (a morph) as events come. On a
  # phone the sidebar is a sheet the Filters button opens (event_filters_controller.js).
  class Events < Phlex::HTML
    include ActivityTabs

    register_element :turbo_frame

    PATH = "/events"
    FRAME = "events-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze

    # log: Anfs::EventLog (its entries and state); params: the page's query
    def initialize(log:, bus:, params: {}, now: Time.now)
      @log = log
      @bus = bus
      @params = params
      @now = now
    end

    def view_template
      section(id: "events", class: "panel") do
        activity_head(PATH)
        render BusLine.new(bus: @bus)
        turbo_frame(id: FRAME, target: "_top") do
          events = @log.all
          state_line(events)
          next empty if events.empty?

          filters = Anfs::EventFilters.new(events, @params, now: @now)
          div(class: "events-layout md:flex md:items-start md:gap-5",
              data: { controller: "event-filters", action: "keydown->event-filters#escape" }) do
            render EventSidebar.new(filters:)
            div(class: "events-main min-w-0 flex-1") do
              toolbar(filters)
              render EventSummary.new(events:, filters:, now: @now)
              render EventTable.new(filters:, params: @params, now: @now)
            end
          end
        end
      end
    end

    private

    # The Filters button (on a phone always, on a desktop when the sidebar is folded away), the
    # count and Clear
    def toolbar(filters)
      div(class: "events-toolbar mb-3 flex flex-wrap items-center gap-2") do
        a(href: "#event-filters", aria_controls: "event-filters", data: { action: "event-filters#open" },
          class: "events-open inline-flex h-8 items-center gap-1.5 rounded-md border border-border bg-background " \
                 "px-2.5 text-sm hover:bg-accent hover:no-underline md:filters-open:hidden pointer-coarse:h-11") do
          svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
              class: "size-4", aria_hidden: "true") { |s| s.path(d: "M3 5h18M6 12h12M10 19h4") }
          plain "Filters"
          n = filters.active.size + (filters.since || filters.custom? ? 1 : 0) + (filters.query.empty? ? 0 : 1)
          span(class: "rounded-full bg-selected px-1.5 text-xs text-primary") { n.to_s } if n.positive?
        end
        span(class: "events-count text-xs text-muted-foreground tabular-nums") { count(filters) }
        if filters.any?
          a(href: filters.cleared(PATH), data: LINK, class: "events-clear text-xs") { "Clear the filters" }
        end
      end
    end

    def count(filters)
      shown = filters.apply.size
      total = filters.events.size
      text = shown == total ? "#{total} events" : "#{shown} of #{total} events"
      filters.group? ? "#{text}, #{filters.rows.size} rows" : text
    end

    # What the log holds: read from the files (since when), still reading them, or only the bus's
    def state_line(events)
      case @log.state
      when :loading
        p(class: "muted events-state") { "Reading the event log…" }
      when :unmounted
        p(class: "muted events-state") do
          "Only the events since the ui started: the event log is not mounted (ANFS_UI_EVENTS_DIR). " \
            "Every one: anfs events ls --all"
        end
      else
        return if events.size < Anfs::EventLog::KEEP

        p(class: "muted events-state") { "The latest #{Anfs::EventLog::KEEP}. Every one: anfs events ls --all" }
      end
    end

    def empty
      render RubyUI::Card.new(class: "empty max-w-2xl rounded-lg p-5 text-muted-foreground shadow-xs") do
        @log.state == :loading ? "Reading the event log…" : "No events yet."
      end
    end
  end

  # What went wrong in the last day: errors, then warnings and errors, each a link to that list, and
  # per domain the errors and warnings, each a link to that domain's (anfs-krb5q: on the phone one
  # tap shows today's errors, another narrows them to a domain)
  class EventSummary < Phlex::HTML
    DAY = 86_400
    CHIP = "inline-flex min-h-8 items-center gap-1.5 rounded-md border border-border bg-background px-2.5 text-sm " \
           "hover:bg-accent hover:no-underline pointer-coarse:min-h-11"

    def initialize(events:, filters:, now: Time.now)
      @events = events
      @filters = filters
      @now = now
    end

    def view_template
      day = @events.select { it.time && it.time >= @now - DAY && it.rank >= 2 }
      nav(aria_label: "The last day", class: "events-summary mb-3 flex flex-wrap items-center gap-2") do
        span(class: "text-sm text-muted-foreground") { "Last day:" }
        next span(class: "text-sm tone-good") { "no errors or warnings" } if day.empty?

        errors = day.count { it.severity == "error" }
        chip("#{errors} #{errors == 1 ? "error" : "errors"}", { "severity" => "error" }, "error") if errors.positive?
        chip("#{day.size} warnings and errors", { "severity" => "warn+" }, "warn") if day.size > errors
        by_domain(day)
      end
    end

    private

    def by_domain(day)
      day.group_by(&:domain).sort_by { |domain, list| [-list.count { it.severity == "error" }, -list.size, domain] }
         .first(12).each do |domain, list|
        worst = list.any? { it.severity == "error" } ? "error" : "warn"
        chip("#{domain} #{list.size}", { "severity" => "warn+", "domain" => domain }, worst)
      end
    end

    def chip(text, query, severity)
      href = "#{Events::PATH}?#{URI.encode_www_form(query.merge("since" => "1d"))}"
      a(href:, class: CHIP, data: Events::LINK) do
        render Severity.new(severity, word: false)
        span { text }
      end
    end
  end

  # A severity as a short bar in its colour (anfs-wcnh2): the table's glyph and the sidebar's toggles
  class SeverityBar < Phlex::HTML
    BARS = { "error" => "bg-destructive", "warn" => "bg-warning", "info" => "bg-sky-500/70",
             "debug" => "bg-muted-foreground/35" }.freeze

    def initialize(severity, word: false)
      @severity = severity.to_s
      @word = word
    end

    def view_template
      span(class: "severity inline-flex items-center gap-1.5 whitespace-nowrap", data: { severity: @severity },
           title: @severity) do
        span(class: "inline-block h-1.5 w-5 shrink-0 rounded-full #{BARS.fetch(@severity, BARS["info"])}",
             aria_hidden: "true")
        span(class: @word ? "text-xs text-muted-foreground" : "sr-only") { @severity }
      end
    end
  end

  # Activity's filters, beside the table (anfs-wcnh2; the pattern of a network controller's event
  # log): the search; the time as presets (1D 3D 1W 2W 1M) and a custom range; the severity as four
  # toggles, each a bar in its colour; the domains and the event types (searchable) as checkboxes,
  # each with how many it would show; group similar; the optional columns. One GET form into the
  # page's frame: without JS its Apply button sends it; with JS (facets_controller.js) a change
  # sends it, the search after a pause. Folded away on a desktop by its « (kept per browser), a
  # sheet on a phone (event_filters_controller.js).
  class EventSidebar < Phlex::HTML
    include RubyUI

    SIDEBAR = "events-sidebar md:sticky md:top-16 md:w-64 md:shrink-0 md:filters-closed:hidden " \
              "max-md:sheet-shut:hidden max-md:fixed max-md:inset-0 max-md:z-40 max-md:overflow-y-auto " \
              "max-md:bg-background max-md:p-4 max-md:pb-[calc(1rem+env(safe-area-inset-bottom))]"
    HEADING = "mb-1.5 text-xs font-semibold tracking-wide text-muted-foreground uppercase"
    SEGMENT = "inline-flex h-7 flex-1 items-center justify-center rounded px-1.5 text-xs text-muted-foreground " \
              "hover:text-foreground hover:no-underline aria-[current=true]:bg-background " \
              "aria-[current=true]:text-foreground aria-[current=true]:shadow-sm pointer-coarse:h-10"
    TOGGLE = "flex h-8 items-center justify-center rounded-md border border-border bg-background " \
             "hover:bg-accent aria-[current=true]:border-ring aria-[current=true]:bg-selected pointer-coarse:h-11"
    CHECK = "flex min-h-7 cursor-pointer items-center gap-2 rounded px-1 text-sm hover:bg-accent " \
            "pointer-coarse:min-h-10"
    # The filters a cell's link sets (no control of their own here): shown as chips, kept as fields
    ELSEWHERE = %w[subject host source space actor].freeze

    def initialize(filters:)
      @filters = filters
    end

    def view_template
      aside(id: "event-filters", aria_label: "Filters", class: SIDEBAR) do
        form(method: "get", action: Events::PATH, class: "events-filters flex flex-col gap-4", **form_data) do
          head
          hidden_fields
          search
          times
          levels
          elsewhere
          checklist("domain", "Domains")
          types
          view
          Button(type: :submit, variant: :secondary, size: :sm, data: { facets_target: "apply" }) { "Apply" }
        end
      end
    end

    private

    def path = Events::PATH

    def form_data
      { data: { turbo_frame: Events::FRAME, turbo_action: "advance", controller: "facets",
                action: "formdata->facets#prune change->facets#changed input->facets#typed" } }
    end

    # Its title, and « (a desktop: fold it away) or × (a phone: close the sheet)
    def head
      div(class: "flex items-center justify-between") do
        h2(class: "m-0 text-sm font-semibold") { "Filters" }
        button(type: "button", class: "inline-flex size-8 cursor-pointer items-center justify-center rounded-md " \
                                      "border-0 bg-transparent text-muted-foreground hover:bg-accent " \
                                      "pointer-coarse:size-11",
               title: "Hide the filters", aria_label: "Hide the filters", aria_controls: "event-filters",
               data: { action: "event-filters#close" }) do
          span(class: "max-md:hidden", aria_hidden: "true") { "«" }
          span(class: "md:hidden", aria_hidden: "true") { "×" }
        end
      end
    end

    # What rides along: the negations, the preset time, the severity (its toggles are links), the
    # filters a cell set, the order, the page size
    def hidden_fields
      (@filters.negated & @filters.selected.keys).each { hidden("not", it) }
      hidden("since", @filters.since) if @filters.since
      %w[severity].concat(ELSEWHERE).each { |key| Array(@filters.selected[key]).each { hidden(key, it) } }
      @filters.sort.pairs.each { |name, value| hidden(name, value) }
      per = Array(@filters.params[Anfs::Pager::PER_KEY]).last
      hidden(Anfs::Pager::PER_KEY, per) if per && per != Anfs::Pager::PER.to_s
    end

    def hidden(name, value) = input(type: "hidden", name:, value:)

    def search
      Input(type: :search, name: "q", value: @filters.query, autocomplete: "off",
            placeholder: "Search events…", aria_label: "Search the events (type, subject, data)",
            maxlength: Anfs::EventFilters::QUERY_MAX, class: "h-8 w-full pointer-coarse:h-11",
            data: { keys_filter: "" })
    end

    def section(title, **, &)
      div(class: "events-section", **) do
        h3(class: HEADING) { title }
        yield
      end
    end
  end

  # The sidebar's time and severity
  class EventSidebar
    private

    # 1D 3D 1W 2W 1M (all time: none chosen), then a custom range, its dates in the viewer's zone
    def times
      section("Time", role: "group", aria_label: "Time") do
        div(class: "flex h-8 items-center gap-0.5 rounded-md bg-muted p-0.5 pointer-coarse:h-11") do
          a(href: @filters.within(path, nil), data: Events::LINK, class: SEGMENT,
            aria_current: ("true" unless @filters.since || @filters.custom?), aria_label: "All time") { "All" }
          Anfs::EventFilters::SINCE.each do |key, (label, _, offered)|
            next unless offered

            a(href: @filters.within(path, key), data: Events::LINK, class: SEGMENT,
              aria_current: ("true" if @filters.since == key), aria_label: "The last #{label}") { label }
          end
        end
        custom
      end
    end

    def custom
      details(class: "events-custom mt-1.5", open: @filters.custom?) do
        summary(class: "cursor-pointer text-xs text-muted-foreground") { "Custom range" }
        div(class: "mt-1.5 grid grid-cols-2 gap-1.5") do
          %w[from to].each_with_index do |name, i|
            label(class: "flex flex-col gap-0.5 text-xs text-muted-foreground") do
              plain name == "from" ? "From" : "To"
              Input(type: :date, name:, value: @filters.range[i].to_s[0, 10],
                    class: "h-8 w-full px-1.5 text-xs pointer-coarse:h-11")
            end
          end
        end
      end
    end

    # Four toggles, each a bar in its level's colour; several at once; none chosen is every level
    def levels
      counts = @filters.counts(Anfs::EventFilters::BY_KEY.fetch("severity"))
      chosen = @filters.negated?("severity") ? [] : Array(@filters.selected["severity"])
      section("Severity", role: "group", aria_label: "Severity") do
        div(class: "grid grid-cols-4 gap-1.5") do
          Anfs::EventFilters::SEVERITIES_DESC.each { level(it, counts.fetch(it, 0), chosen) }
        end
        if @filters.negated?("severity")
          p(class: "mt-1 text-xs text-muted-foreground") { "Not #{@filters.selected["severity"].join(", ")}" }
        end
      end
    end

    # A level's toggle: its bar, dimmed when others are chosen and it is not
    def level(level, count, chosen)
      on = chosen.include?(level)
      a(href: @filters.toggled_level(path, level), data: { **Events::LINK, level: },
        class: "#{TOGGLE} #{"opacity-45" if chosen.any? && !on}",
        aria_current: ("true" if on), title: "#{level.capitalize}: #{count}",
        aria_label: "#{level.capitalize} (#{count})#{", shown" if on}") do
        render SeverityBar.new(level)
      end
    end

    # The filters a cell's link set: each a chip, removed by its ×
    def elsewhere
      chosen = @filters.active.select { |filter, _| ELSEWHERE.include?(filter.key) }
      return if chosen.empty?

      section("Also") do
        div(class: "flex flex-wrap gap-1.5") do
          chosen.each do |filter, values|
            Badge(variant: :outline, size: :sm, class: "events-chip max-w-full gap-1 font-normal",
                  data: { filter: filter.key }) do
              span(class: "text-muted-foreground") { "#{filter.label}#{" not" if @filters.negated?(filter.key)}" }
              span(class: "truncate font-medium") { values.join(", ") }
              a(href: @filters.without(path, filter.key), data: Events::LINK, class: "hover:no-underline",
                title: "Remove the #{filter.label.downcase} filter",
                aria_label: "Remove the #{filter.label.downcase} filter") { "×" }
            end
          end
        end
      end
    end
  end

  # The sidebar's checklists, grouping and columns
  class EventSidebar
    private

    # A filter's choices as checkboxes with how many each would show (the other filters held)
    def checklist(key, title, list_id: nil)
      filter = Anfs::EventFilters::BY_KEY.fetch(key)
      choices = @filters.choices(filter, max: nil)
      section(title) do
        yield if block_given?
        excluded(key)
        ul(id: list_id, class: "events-#{key}s m-0 flex max-h-72 list-none flex-col overflow-y-auto p-0") do
          choices.each { |value, n| check(key, value, n) }
        end
      end
    end

    def check(key, value, count)
      li(data: { text: value }) do
        label(class: "#{CHECK} #{"text-muted-foreground" if count.zero?}") do
          input(type: "checkbox", name: key, value:, checked: @filters.selected?(key, value),
                class: "size-3.5 shrink-0 accent-[var(--accent)]")
          span(class: "min-w-0 flex-1 truncate", title: value) { key == "type" ? type_words(value) : value }
          span(class: "text-xs tabular-nums text-muted-foreground") { count.to_s }
        end
      end
    end

    def type_words(type) = "#{Anfs::EventDescription.words(type)} · #{Anfs::EventLog.domain(type)}"

    # Negated (not=<key>): the ticked are the ones left out; a link back to showing them
    def excluded(key)
      return unless @filters.negated?(key)

      p(class: "mb-1 text-xs text-muted-foreground") do
        plain "Leaving out the ticked. "
        a(href: @filters.toggled(path, key), data: Events::LINK) { "Show only them" }
      end
    end

    # The event types, searchable (in the page: nothing is sent)
    def types
      checklist("type", "Events", list_id: "event-types") do
        input(type: "search", autocomplete: "off", placeholder: "Find an event type…",
              aria_label: "Find an event type", data: { list: "#event-types", action: "input->facets#narrow" },
              class: "mb-1.5 h-7 w-full rounded-md border border-input bg-background px-2 text-xs " \
                     "placeholder:text-muted-foreground pointer-coarse:h-10")
      end
    end

    # Group similar, and the optional columns
    def view
      section("View") do
        label(class: CHECK) do
          input(type: "checkbox", name: "group", value: "1", checked: @filters.group?,
                class: "size-3.5 shrink-0 accent-[var(--accent)]")
          span(class: "flex-1") { "Group similar" }
          span(class: "text-xs text-muted-foreground") { "type and subject" }
        end
        Anfs::EventFilters::OPTIONAL.each do |column|
          label(class: CHECK) do
            input(type: "checkbox", name: "col", value: column, checked: @filters.columns.include?(column),
                  class: "size-3.5 shrink-0 accent-[var(--accent)]")
            span { "#{column.capitalize} column" }
          end
        end
      end
    end
  end

  # The filtered events, a page of them: domain, event (the type in words), description (the type
  # and data in a line, Anfs::EventDescription), severity (a bar) and time ("Today at 14:15"); host,
  # space and actor when asked for (col=). Each header but the description sorts the whole filtered
  # log (Anfs::Sort); the domain, the event and the optional values are links to only that value (a
  # filter); the row opens the event's page. Folded (group=1), a row is the events of one type and
  # subject: how many (a link to them), from the first time to the last. On a phone the headers are
  # hidden (a Sort select instead) and a row is two lines: the severity, the time and the domain;
  # then the event and the description; a tap anywhere opens it.
  class EventTable < Phlex::HTML
    include Clock

    CELL = "px-3 py-1.5 align-middle max-sm:p-0"
    ROW = "relative border-b border-border hover:bg-muted/40 max-sm:flex max-sm:flex-wrap max-sm:items-center " \
          "max-sm:gap-x-2 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
    VALUE = "rounded-sm hover:underline sm:relative sm:z-10"
    # The columns, in order: [key, label, sort key or nil, width]
    MAIN = [%w[domain Domain domain w-28], %w[type Event type w-40],
            ["description", "Description", nil, nil], %w[severity Severity severity w-20],
            %w[time Time time w-40]].freeze
    OPTIONAL = { "host" => "w-28", "space" => "w-32", "actor" => "w-32" }.freeze

    def initialize(filters:, params:, now: Time.now)
      @filters = filters
      @params = params
      @now = now
    end

    def view_template
      rows = @filters.rows
      return nothing if rows.empty?

      pager = Anfs::Pager.new(rows, path: Events::PATH, params: @params)
      render SortSelect.new(sort: @filters.sort, path: Events::PATH, params: @params, link: Events::LINK,
                            class: "events-sort mb-2 block sm:hidden")
      div(class: "events-log overflow-hidden rounded-lg border border-border bg-background shadow-xs") do
        table(class: "events-table w-full table-fixed text-sm max-sm:block") do
          thead(class: "bg-muted/40 max-sm:hidden") { tr { headers } }
          tbody(class: "max-sm:block") { pager.rows.each { row(it) } }
        end
      end
      render Pager.new(pager:, noun: @filters.group? ? "rows" : "events", label: "Events pages", link: Events::LINK)
    end

    private

    def nothing
      p(class: "muted events-none") do
        plain "No event matches. "
        a(href: @filters.cleared(Events::PATH), data: Events::LINK) { "Clear the filters" }
      end
    end

    def columns = MAIN + @filters.columns.map { [it, it.capitalize, it, OPTIONAL[it]] }

    def headers
      columns.each do |_key, label, sort, width|
        next th(class: "px-3 py-2 text-left text-xs font-medium text-muted-foreground #{width}") { label } unless sort

        render SortHead.new(sort: @filters.sort, key: sort, link: Events::LINK,
                            href: @filters.href(Events::PATH, order: [sort, @filters.sort.next_dir(sort)]),
                            class: "px-3 text-xs #{width}")
      end
    end
  end

  # A row of the table
  class EventTable
    private

    def row(fold)
      entry = fold.entry
      tr(class: ROW, data: { severity: entry.severity, event: entry.id, count: (fold.count if fold.count > 1) }) do
        td(class: "#{CELL} truncate text-xs max-sm:order-3") { filter_link("domain", entry.domain) }
        td(class: "#{CELL} truncate max-sm:order-4") do
          filter_link("type", entry.type, text: Anfs::EventDescription.words(entry.type))
        end
        td(class: "#{CELL} max-sm:order-5 max-sm:basis-full") { description(fold) }
        td(class: "#{CELL} max-sm:order-1") do
          filter_link("severity", entry.severity) do
            render SeverityBar.new(entry.severity)
          end
        end
        td(class: "#{CELL} whitespace-nowrap text-xs text-muted-foreground tabular-nums max-sm:order-2") { times(fold) }
        @filters.columns.each do |key|
          value = key == "actor" ? entry.actor : entry.public_send(key)
          td(class: "#{CELL} truncate text-xs max-sm:hidden") do
            filter_link(key, value, text: key == "actor" ? entry.by : value)
          end
        end
      end
    end

    # The line, the row's link to the event's page (the whole row, through after:); folded, how
    # many, a link to them all
    def description(fold)
      entry = fold.entry
      href = context[:app]&.event_path(entry.id, back: back) || "#{Events::PATH}/#{entry.id}"
      div(class: "flex min-w-0 items-center gap-2") do
        a(href:, data: { turbo_frame: "_top" }, title: entry.type,
          class: "block min-w-0 flex-1 truncate hover:no-underline after:absolute after:inset-0") do
          Anfs::EventDescription.line(entry)
        end
        folded(fold) if fold.count > 1
      end
    end

    def folded(fold)
      entry = fold.entry
      selected = @filters.selected.merge("type" => [entry.type], "subject" => [entry.subject || Anfs::EventFilters::NONE])
      a(href: @filters.href(Events::PATH, selected:, negated: @filters.negated - %w[type subject], group: false),
        data: Events::LINK, class: "events-fold #{VALUE} shrink-0 rounded-full bg-muted px-1.5 text-xs tabular-nums",
        title: "Every one of these #{fold.count}", aria_label: "#{fold.count} of these: show them") { "×#{fold.count}" }
    end

    # Its time; folded, the first to the last
    def times(fold)
      return clock(fold.entry.time, style: :day, now: @now) if fold.count == 1 || fold.first == fold.last # rubocop:disable Style/CollectionQuerying

      span(class: "inline-flex flex-col leading-tight") do
        clock(fold.last, style: :day, now: @now)
        span(class: "text-[11px]") do
          plain "from "
          clock(fold.first, style: :day, now: @now)
        end
      end
    end

    # A value as a link to only it (the other filters kept); none: a dash
    def filter_link(key, value, text: value)
      return span(class: "muted") { "–" } if value.to_s.empty?

      a(href: @filters.only(Events::PATH, key, value.to_s), data: Events::LINK, class: VALUE,
        title: "Only #{key} #{value}") do
        block_given? ? yield : plain(text.to_s)
      end
    end

    # This list as it is, for the event page's way back (Anfs::Back)
    def back
      @back ||= begin
        query = URI.encode_www_form(@params.to_h.slice(*Anfs::EventFilters::KEYS, "page", "per", "sort", "dir"))
        query.empty? ? nil : "#{Events::PATH}?#{query}"
      end
    end
  end

  # One event (/events/<id>, anfs-krb5q): its type, severity and time; every attribute, each a link
  # to the log filtered by it where Activity filters by it; its data; the pages of what it names
  # where the ui has one (the package, the container, the source, the space, an item); and the event
  # as stored.
  class EventPage < Phlex::HTML
    include Clock

    # What Activity filters by, by attribute
    FILTERED = { "subject" => "subject", "source" => "source", "host" => "host", "actor" => "actor",
                 "spacepath" => "space", "severity" => "severity" }.freeze
    # An item id, as chorus names them (anfs-7k3q, anfs-krb5q): a link when the ui has Items
    ITEM = /\A[a-z][a-z0-9]*-[0-9a-z]{4,8}\z/

    def initialize(entry:, back: Events::PATH)
      @entry = entry
      @event = entry.event
      @back = back
    end

    def view_template
      section(id: "event", class: "panel") do
        render Crumbs.new(trail: [["Activity", @back], [@entry.type, nil]])
        header(class: "page-head flex flex-wrap items-center gap-3") do
          h1(class: "m-0 font-mono text-lg") { @entry.type }
          render Severity.new(@entry.severity)
          clock(@entry.time)
        end
        related
        attributes
        data
        stored
      end
    end

    # The kind page a domain's subject is a row of
    KINDS = { "package" => "packages", "container" => "containers", "pod" => "containers",
              "source" => "sources" }.freeze

    # [[label, href]]: a package's, a container's or pod's, a source's, a space's row on its kind's
    # page; an item's page when the ui has Items (item: its path method)
    def self.related(entry, item: nil)
      subject = entry.subject.to_s
      space = entry.event["spacepath"]
      links = []
      if (kind = KINDS[entry.domain]) && !subject.empty?
        links << ["#{kind.capitalize}: #{subject}", "/#{kind}?#{URI.encode_www_form(q: subject)}"]
      end
      links << ["Space: #{space}", "/spaces?#{URI.encode_www_form(q: space)}"] if space
      links + items(entry, item)
    end

    # The item ids it names, as links, when the ui has Items
    def self.items(entry, item)
      return [] unless item

      data = entry.event["data"].is_a?(Hash) ? entry.event["data"] : {}
      [entry.subject.to_s, *data.values.grep(String)].grep(ITEM).uniq.map { ["Item #{it}", item.call(it)] }
    end

    private

    def app = context[:app]

    def attributes
      h2(class: "mt-4 text-sm font-semibold") { "Attributes" }
      dl(class: "event-attributes grid grid-cols-[max-content_1fr] gap-x-4 gap-y-1 text-sm") do
        derived = !@event.key?("severity")
        @event.except("data").each do |key, value|
          dt(class: "text-muted-foreground") { key }
          dd(class: "m-0 min-w-0 break-all") { value(key, value.to_s) }
        end
        attribute("domain", @entry.domain, "domain")
        attribute("severity", "#{@entry.severity} (from the verb)", "severity", @entry.severity) if derived
      end
    end

    def attribute(label, text, key, value = text)
      dt(class: "text-muted-foreground") { label }
      dd(class: "m-0 min-w-0 break-all") { filter(key, value, text) }
    end

    def value(key, text)
      return filter("type", @entry.type, text) if key == "type"
      return plain(text) unless (filter = FILTERED[key])

      filter(filter, text, text)
    end

    def filter(key, value, text)
      a(href: "#{Events::PATH}?#{URI.encode_www_form(key => value)}", title: "Every event with this #{key}") { text }
    end

    def data
      data = @event["data"]
      return unless data.is_a?(Hash) && !data.empty?

      h2(class: "mt-4 text-sm font-semibold") { "Data" }
      dl(class: "event-data grid grid-cols-[max-content_1fr] gap-x-4 gap-y-1 text-sm") do
        data.each do |key, value|
          dt(class: "text-muted-foreground") { key }
          dd(class: "m-0 min-w-0 whitespace-pre-wrap break-all font-mono text-xs") do
            value.is_a?(String) ? item_or_text(value) : JSON.generate(value)
          end
        end
      end
    end

    def item_or_text(value)
      return plain(value) unless value.match?(ITEM) && app.respond_to?(:item_path)

      a(href: app.item_path(value)) { value }
    end

    def stored
      details(class: "mt-4") do
        summary(class: "cursor-pointer text-sm text-muted-foreground") { "As stored" }
        pre(class: "event-json mt-2 overflow-x-auto rounded-md bg-muted p-3 text-xs") { JSON.pretty_generate(@event) }
      end
    end

    # The pages of what it names
    def related
      links = self.class.related(@entry, item: app.respond_to?(:item_path) ? app.method(:item_path) : nil)
      return if links.empty?

      nav(aria_label: "What it names", class: "event-related mt-3 flex flex-wrap gap-2") do
        links.each do |label, href|
          a(href:, class: "inline-flex min-h-8 items-center rounded-md border border-border px-2.5 text-sm " \
                          "hover:bg-accent hover:no-underline pointer-coarse:min-h-11") { label }
        end
      end
    end
  end
end
