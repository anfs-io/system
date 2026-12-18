# frozen_string_literal: true

# Its columns are Anfs::EventFilters', at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/sort"
require_relative "../lib/anfs/pager"
require_relative "../lib/anfs/event_log"
require_relative "../lib/anfs/event_filters"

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

  # Activity's first view (anfs-krb5q): the event log, every event (nothing hidden by default), as
  # a table the person filters (Anfs::EventFilters: severity, domain, type, subject, host, source,
  # space, actor, the time and words, in the URL) and sorts (every column), paged. Above it, what
  # went wrong in the last day by domain, each a link to that list. A row opens the event's page.
  # The bar, the summary and the table are one Turbo frame: a filter, a sort or a page reloads it
  # and advances the address; the event stream refreshes the page (a morph) as events come.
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
          render EventSummary.new(events:, filters:, now: @now)
          render EventFilterBar.new(filters:)
          render EventTable.new(filters:, params: @params)
        end
      end
    end

    private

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

  # The bar, as the Items list's (stack/chorus's FilterBar, on ruby_ui's components): the time
  # (hour, day, week, all) and the severity (all, warn and above, errors) one tap each; chips for
  # the filters in use, each removed by its ×, is / is not toggled by its word; Add filter (F), a
  # Combobox of every filter's choices with how many each would show; the search (/); the count and
  # Clear. A GET form into the page's frame: without JS its Apply button sends it; with JS
  # (facets_controller.js) a change sends it, the search after a pause.
  class EventFilterBar < Phlex::HTML
    include RubyUI

    CHIP_PART = "px-2 py-0.5 border-l border-border text-muted-foreground hover:bg-accent hover:text-foreground " \
                "hover:no-underline"
    SEGMENT = "inline-flex h-7 items-center rounded px-2.5 text-muted-foreground hover:text-foreground " \
              "hover:no-underline aria-[current=true]:bg-background aria-[current=true]:text-foreground " \
              "aria-[current=true]:shadow-sm pointer-coarse:h-10"
    LEVELS = [["All", nil], ["Warn+", %w[error warn]], ["Errors", %w[error]]].freeze

    attr_reader :filters

    def initialize(filters:)
      @filters = filters
    end

    def view_template
      form(method: "get", action: path, class: "events-filters mb-3 flex flex-col gap-2", **form_data) do
        hidden_fields
        div(class: "flex flex-wrap items-center gap-2") do
          times
          levels
        end
        div(class: "flex flex-wrap items-center gap-2") do
          @filters.active.each { |filter, values| chip(filter, values) }
          add_filter
          search
          span(class: "events-count text-xs text-muted-foreground tabular-nums") { count }
          clear if @filters.any?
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

    # What rides along: the negations, the time, the order, the page size
    def hidden_fields
      (@filters.negated & @filters.selected.keys).each { input(type: "hidden", name: "not", value: it) }
      input(type: "hidden", name: "since", value: @filters.since) if @filters.since
      @filters.sort.pairs.each { |name, value| input(type: "hidden", name:, value:) }
      per = Array(@filters.params[Anfs::Pager::PER_KEY]).last
      input(type: "hidden", name: Anfs::Pager::PER_KEY, value: per) if per && per != Anfs::Pager::PER.to_s
    end

    # Hour, day, week, all: a segmented control (Activity's tabs' look)
    def times
      choices = [["All", nil], *Anfs::EventFilters::SINCE.map { |key, (label, _)| [label.delete_prefix("Last "), key] }]
      segmented("Time", choices) { [@filters.within(path, it), @filters.since == it] }
    end

    # All, warn and above, errors
    def levels
      selected = @filters.selected["severity"]
      segmented("Severity", LEVELS) do |levels|
        chosen = levels ? @filters.selected.merge("severity" => levels) : @filters.selected.except("severity")
        [@filters.href(path, selected: chosen, negated: @filters.negated - ["severity"]),
         selected == levels && !@filters.negated?("severity")]
      end
    end
  end

  # The bar's chips, its menu, its search
  class EventFilterBar
    private

    def segmented(label, choices)
      span(class: "inline-flex items-center gap-2 text-sm", role: "group", aria_label: label) do
        span(class: "text-muted-foreground max-sm:sr-only", aria_hidden: "true") { label }
        span(class: "inline-flex h-8 items-center rounded-md bg-muted p-0.5 pointer-coarse:h-11") do
          choices.each do |text, value|
            href, current = yield(value)
            a(href:, data: Events::LINK, aria_current: ("true" if current), aria_label: "#{label}: #{text}",
              class: SEGMENT) { text }
          end
        end
      end
    end

    def chip(filter, values)
      negated = @filters.negated?(filter.key)
      name = filter.label.downcase
      Badge(variant: :outline, size: :sm, class: "events-chip max-w-full p-0 overflow-hidden font-normal",
            data: { filter: filter.key }) do
        span(class: "px-2 py-0.5 text-muted-foreground") { filter.label }
        a(href: @filters.toggled(path, filter.key), class: CHIP_PART, data: Events::LINK,
          title: negated ? "Show what matches" : "Show what does not match") { operator(values, negated) }
        button(type: "button", class: "#{CHIP_PART} truncate font-medium text-foreground cursor-pointer",
               title: "Change the #{name}", data: { filter: filter.label, action: "facets#reveal" }) do
          values.join(", ")
        end
        a(href: @filters.without(path, filter.key), class: CHIP_PART, data: Events::LINK,
          title: "Remove the #{name} filter", aria_label: "Remove the #{name} filter") { "×" }
      end
    end

    def operator(values, negated)
      return negated ? "is not" : "is" if values.size == 1

      negated ? "is none of" : "is any of"
    end

    # F: every filter's choices in one Combobox, grouped by filter, searched as typed
    def add_filter
      Combobox(class: "events-add-filter") do
        Button(variant: :outline, size: :sm, class: "gap-1.5 pointer-coarse:h-11", aria_haspopup: "listbox",
               aria_expanded: "false",
               data: { key: "f", key_label: "Add a filter", placeholder: "Add filter",
                       ruby_ui__combobox_target: "trigger", facets_target: "add",
                       action: "ruby-ui--combobox#togglePopover" }) do
          kbd(class: "max-sm:hidden") { "F" }
          plain "Add filter"
          span(class: "sr-only", data: { ruby_ui__combobox_target: "triggerContent" })
        end
        ComboboxPopover(data: { facets_target: "menu", action: "toggle->facets#opened" }) do
          ComboboxSearchInput(placeholder: "Filter by severity, domain, host…", data: { facets_target: "find" })
          ComboboxList(class: "max-h-96") do
            Anfs::EventFilters::DECLARED.each { dimension(it) }
            ComboboxEmptyState { "No filter matches" }
          end
        end
      end
    end

    def dimension(filter)
      choices = @filters.choices(filter)
      return if choices.empty?

      ComboboxListGroup(label: filter.label, data: { filter: filter.key }) do
        choices.each do |value, n|
          ComboboxItem(class: n.zero? ? "text-muted-foreground" : nil) do
            ComboboxCheckbox(name: filter.key, value:, checked: @filters.selected?(filter.key, value),
                             data: { text: "#{filter.label}: #{value}" })
            span(class: "truncate") { value }
            span(class: "ml-auto text-xs tabular-nums text-muted-foreground") { n.to_s }
          end
        end
      end
    end

    def search
      Input(type: :search, name: "q", value: @filters.query, autocomplete: "off",
            placeholder: "Search type, subject, actor…", aria_label: "Search the events",
            maxlength: Anfs::EventFilters::QUERY_MAX,
            class: "h-8 w-56 max-sm:w-full max-sm:flex-1 pointer-coarse:h-11", data: { keys_filter: "" })
    end

    def clear
      Link(href: @filters.cleared(path), variant: :ghost, size: :sm, class: "events-clear", data: Events::LINK) do
        "Clear"
      end
    end

    def count
      shown = @filters.apply.size
      total = @filters.events.size
      shown == total ? "#{total} events" : "#{shown} of #{total} events"
    end
  end

  # The filtered events, a page of them: time, severity, domain, type, subject, host, space, actor,
  # each header sorting the whole filtered log (Anfs::Sort), each value a link to only that value (a
  # filter), the row opening the event's page. On a phone the headers are hidden (a Sort select
  # instead) and a row is two lines: the severity, the time and the domain; then the type and the
  # subject; a tap anywhere opens it.
  class EventTable < Phlex::HTML
    include Clock

    CELL = "px-3 py-1.5 align-middle max-sm:p-0"
    ROW = "relative border-b border-border hover:bg-muted/40 max-sm:flex max-sm:flex-wrap max-sm:items-center " \
          "max-sm:gap-x-2 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
    VALUE = "rounded-sm hover:underline sm:relative sm:z-10"
    WIDTHS = { "time" => "w-32", "severity" => "w-24", "domain" => "w-28", "host" => "w-28", "space" => "w-32" }.freeze

    def initialize(filters:, params:)
      @filters = filters
      @params = params
    end

    def view_template
      rows = @filters.apply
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
      render Pager.new(pager:, noun: "events", label: "Events pages", link: Events::LINK)
    end

    private

    def nothing
      p(class: "muted events-none") do
        plain "No event matches. "
        a(href: @filters.cleared(Events::PATH), data: Events::LINK) { "Clear the filters" }
      end
    end

    def headers
      Anfs::EventFilters::COLUMNS.each do |column|
        render SortHead.new(sort: @filters.sort, key: column.key, link: Events::LINK,
                            href: @filters.href(Events::PATH, order: [column.key, @filters.sort.next_dir(column.key)]),
                            class: "px-3 text-xs #{WIDTHS[column.key]} #{hidden(column.key)}")
      end
    end

    # Narrower screens drop the columns that say least first
    def hidden(key) = { "host" => "max-lg:hidden", "space" => "max-md:hidden", "actor" => "max-xl:hidden" }[key]
  end

  # A row of the table
  class EventTable
    private

    def row(entry)
      tr(class: ROW, data: { severity: entry.severity, event: entry.id }) do
        td(class: "#{CELL} whitespace-nowrap text-xs text-muted-foreground tabular-nums max-sm:order-2") do
          clock(entry.time)
        end
        td(class: "#{CELL} max-sm:order-1") do
          filter_link("severity", entry.severity) do
            render Severity.new(entry.severity)
          end
        end
        td(class: "#{CELL} truncate text-xs max-sm:order-3") { filter_link("domain", entry.domain) }
        td(class: "#{CELL} truncate max-sm:order-4 max-sm:basis-full") { opener(entry) }
        td(class: "#{CELL} truncate max-sm:order-5 max-sm:basis-full max-sm:text-xs max-sm:text-muted-foreground") do
          entry.subject ? filter_link("subject", entry.subject) : span(class: "muted") { "–" }
        end
        td(class: "#{CELL} truncate text-xs max-lg:hidden") { filter_link("host", entry.host) }
        td(class: "#{CELL} truncate text-xs max-md:hidden") { filter_link("space", entry.space) }
        td(class: "#{CELL} truncate text-xs max-xl:hidden") { filter_link("actor", entry.actor, text: entry.by) }
      end
    end

    # The type, the row's link to the event's page (the whole row, through after:)
    def opener(entry)
      href = context[:app]&.event_path(entry.id, back: back) || "#{Events::PATH}/#{entry.id}"
      a(href:, data: { turbo_frame: "_top" }, title: entry.type,
        class: "block truncate font-mono text-xs hover:no-underline after:absolute after:inset-0") { entry.type }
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
