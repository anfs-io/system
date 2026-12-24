# frozen_string_literal: true

module Views
  # A status: one colour language for every kind, from its tone (Anfs.tone: good, warn, bad, mute).
  # tone: gives one for a text that is no status (a plugin's). Only what needs attention (warn, bad)
  # and what is alive (running) is a badge (ruby_ui's); a normal state is plain quiet text, so
  # colour keeps its meaning (anfs-xhlj 16: when everything is coloured, colour says nothing).
  class Badge < Phlex::HTML
    VARIANTS = { good: :success, warn: :warning, bad: :destructive, mute: :outline }.freeze
    # Good, and worth the colour: alive
    NOTABLE = ["running", "running, shadowed"].freeze # a kind's, and a job's (Anfs::Jobs::RUNNING)

    def initialize(status, tone: nil, title: nil)
      @status = status.to_s
      @tone = (tone || Anfs.tone(@status)).to_sym
      @title = title
    end

    def view_template
      return quiet unless badge?

      render RubyUI::Badge.new(variant: VARIANTS.fetch(@tone, :outline), size: :sm, title: @title,
                               class: "badge tone-#{@tone} whitespace-nowrap font-normal") { @status }
    end

    private

    def badge? = %i[warn bad].include?(@tone) || NOTABLE.include?(@status)

    def quiet = span(class: "status-text whitespace-nowrap text-xs text-muted-foreground", title: @title) { @status }
  end

  # A search field's clear (anfs-2zvbq): the × inside it, at its end, shown while it has words
  # (hidden when the value given is blank; search_clear_controller.js shows and hides it as it is
  # typed in). A press empties the field, keeps the focus in it, and sends it an input event, so
  # whatever listens (a filter sidebar's search, a kind's filter) acts as on an emptied query. The
  # block is the field (an input type=search); give it room at its end (pr-8). The browser's own ×
  # is hidden in app.css, iOS Safari having none.
  #
  #   render Views::SearchClear.new(value: query) { Input(type: :search, name: "q", value: query, class: "pr-8") }
  class SearchClear < Phlex::HTML
    BUTTON = "search-clear absolute top-1/2 right-1 inline-flex size-6 -translate-y-1/2 cursor-pointer items-center " \
             "justify-center rounded-full border-0 bg-transparent p-0 text-muted-foreground hover:bg-accent " \
             "hover:text-foreground pointer-coarse:right-0.5 pointer-coarse:size-10"

    def initialize(value: nil, label: "Clear the search", **attrs)
      @value = value.to_s
      @label = label
      @attrs = attrs
    end

    def view_template(&)
      span(**@attrs, class: "relative block #{@attrs[:class]}".strip,
                     data: { controller: "search-clear", action: "input->search-clear#toggle" }) do
        yield
        button(type: "button", class: BUTTON, title: @label, aria_label: @label, hidden: @value.strip.empty?,
               data: { search_clear: "", search_clear_target: "button",
                       action: "mousedown->search-clear#hold search-clear#clear" }) do
          svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
              class: "size-3.5", aria_hidden: "true") { |s| s.path(d: "M18 6 6 18M6 6l12 12") }
        end
      end
    end
  end

  # Until a list first arrives: its shape (ruby_ui's Skeleton), not a word. lines: how many
  class Loading < Phlex::HTML
    WIDTHS = %w[w-full w-2/3 w-1/2 w-5/6 w-3/4].freeze

    def initialize(lines: 3, height: "h-3")
      @lines = lines
      @height = height
    end

    def view_template
      div(class: "loading space-y-2", aria_busy: "true", aria_label: "Loading") do
        @lines.times { render RubyUI::Skeleton.new(class: "#{@height} #{WIDTHS[it % WIDTHS.size]}") }
      end
    end
  end

  # A stacked bar of a tally, one segment per status. SVG rather than styled
  # divs: segment widths are attributes, so the CSP needs no inline styles.
  class Bar < Phlex::HTML
    WIDTH = 100
    GAP = 0.8

    def initialize(tally)
      @tally = tally
    end

    def view_template
      total = @tally.sum(&:last)
      svg(class: "bar", viewBox: "0 0 #{WIDTH} 4", preserveAspectRatio: "none", role: "img",
          aria_label: @tally.map { |status, count| "#{count} #{status}" }.join(", ")) do |s|
        x = 0.0
        @tally.each do |status, count|
          width = WIDTH * count.fdiv(total)
          s.rect(x: x.round(2), width: [width - GAP, GAP].max.round(2), height: 4, class: "tone-#{Anfs.tone(status)}")
          x += width
        end
      end
    end
  end

  # What each value a column can show means: a popover (the browser's own: click outside or Esc
  # closes it, the button it belongs to reopens it), placed under that button by
  # public/controllers/help_controller.js, centred without it. terms is value => meaning; a
  # status is shown as its badge. Outside the table, so a phone (where the headers are hidden)
  # opens it from the sort control's button, and the same popover serves both.
  class Help < Phlex::HTML
    def initialize(id:, title:, terms:, badges: false)
      @id = id
      @title = title
      @terms = terms
      @badges = badges
    end

    def view_template
      div(id: @id, popover: true, class: "help-pop", role: "dialog", aria_label: @title) do
        strong { @title }
        dl do
          @terms.each do |term, meaning|
            dt { @badges ? render(Badge.new(term)) : code { term } }
            dd { meaning }
          end
        end
      end
    end
  end

  # A table that sorts by the header clicked (public/controllers/sort_controller.js, public/sort.js).
  # The browser keeps the choice per key and applies it again whenever the table is re-rendered.
  module Sortable
    TYPES = %w[number version time text].freeze

    # The table's rows are written first, so its sort_headers name the columns of the control that
    # goes before them: a caption (inside the table, so it is re-rendered with it) with a select of
    # those columns and a direction button, shown only where the headers are not (app.css).
    def sortable_table(key, **, &)
      @sort_columns = []
      @sort_help = []
      rows = capture(&)
      table(**, data: { controller: "sort", sort_key_value: key }) do
        sort_control(@sort_columns, @sort_help)
        raw(safe(rows))
      end
    end

    # type is one of TYPES; nil leaves it to the column's values. help is the id of the column's
    # Help popover, opened by a ? beside the label.
    def sort_header(label, type: nil, help: nil)
      raise ArgumentError, "sort type #{type}" unless type.nil? || TYPES.include?(type)

      @sort_columns&.push(label)
      @sort_help&.push([label, help]) if help
      th(data: { sort_column: label, sort_type: type }.compact) do
        button(type: "button", class: "sort", data: { action: "sort#by" }) { label }
        help_button(help, label) if help
      end
    end

    # Nothing chosen until the browser says otherwise: the server's order, "—" selected, the button
    # off; the controller sets the select, the arrow and the label from the stored choice. The
    # columns' help follows, as the headers' ? are hidden with them.
    def sort_control(columns, help = [])
      caption(class: "sort-control") do
        div do
          label do
            span { "Sort" }
            select(data: { sort_target: "select", action: "sort#choose" }) do
              option(value: "", selected: true) { "—" }
              columns.each { |column| option(value: column) { column } }
            end
          end
          button(type: "button", disabled: true, aria_label: "Order", data: { sort_target: "direction",
                                                                              action: "sort#reverse" }) { "▲" }
        end
        unless help.empty?
          div(class: "sort-help") do
            help.each do |label, id|
              span do
                plain label
                help_button(id, label)
              end
            end
          end
        end
      end
    end

    # The ? in a circle that opens Help popover id; label is the column's.
    def help_button(id, label)
      button(type: "button", class: "help", popovertarget: id, aria_label: "What #{label} means",
             title: "What #{label} means", data: { controller: "help", action: "help#place" }) { "?" }
    end

    # What a cell sorts by, when it shows more or other than its value.
    def sort_value(value)
      case value
      when nil then ""
      when Array then value.join(", ")
      when Time then value.utc.iso8601(3)
      else value.to_s
      end
    end
  end

  # A time as <time datetime="<UTC ISO 8601>">. The server runs in UTC and the viewer is often on
  # another machine, so the browser shows it in its own zone (public/controllers/local_time_controller.js,
  # public/local_time.js): the text is the fallback, in UTC, said so.
  module Clock
    # style: :day says the day in words ("Today at 14:15", "Yesterday at 09:02", else the date;
    # the events, anfs-wcnh2), else the time alone today and the date and time before
    def clock(value, style: nil, now: Time.now)
      return span(class: "muted") { "–" } unless value

      utc = value.getutc
      time(datetime: utc.iso8601(3), title: utc.strftime("%Y-%m-%d %H:%M:%S UTC"),
           data: { controller: "local-time", style: }.compact) { Clock.text(utc, now.getutc, style) }
    end

    # The server's text (UTC), until the local-time controller writes the viewer's
    def self.text(utc, now, style)
      days = (Date.new(now.year, now.month, now.day) - Date.new(utc.year, utc.month, utc.day)).to_i
      return utc.strftime(days.zero? ? "%H:%M:%S UTC" : "%b %-d %H:%M UTC") unless style == :day

      day = { 0 => "Today", 1 => "Yesterday" }[days] || utc.strftime(utc.year == now.year ? "%b %-d" : "%b %-d %Y")
      "#{day} at #{utc.strftime("%H:%M")} UTC"
    end
  end

  # A page's views as tabs (ruby_ui's TabsList and TabsTrigger look, as links: each view is its
  # own page and URL, so it is a link, not a client-side tab): a plugin's pages. tabs: [[label,
  # href]]; current: the href of this page.
  class PageTabs < Phlex::HTML
    def initialize(tabs:, current:, label: "Views")
      @tabs = tabs
      @current = current
      @label = label
    end

    def view_template
      nav(aria_label: @label, class: "page-tabs inline-flex h-10 items-center rounded-lg bg-muted p-1 " \
                                     "text-muted-foreground") do
        @tabs.each do |text, href|
          a(href:, aria_current: ("page" if href == @current),
            class: "inline-flex h-8 items-center gap-1.5 rounded-md px-3 text-sm font-medium hover:text-foreground " \
                   "hover:no-underline aria-[current=page]:bg-background aria-[current=page]:text-foreground " \
                   "aria-[current=page]:shadow-sm pointer-coarse:h-9") { text }
        end
      end
    end
  end

  # One page update: a component in the Turbo Stream that swaps it into the page (PageUpdates).
  # The process serving the page (Anfs::UIKit.boot), for the reload controller (anfs-k8nhl): drawn in
  # the shell, and sent again by the page updates each time they connect (Anfs::PageUpdates), so a
  # page drawn by another process knows. Hidden; nothing to read.
  class Served < Phlex::HTML
    ID = "anfs-served"

    def initialize(served)
      @served = served
    end

    def view_template = span(id: ID, hidden: true, data: { reload_target: "served", served: @served })
  end

  class PageUpdate < Phlex::HTML
    register_element :turbo_stream

    def initialize(target:, content:)
      @target = target
      @content = content
    end

    def view_template
      turbo_stream(action: "replace", target: @target) do
        template { render @content }
      end
    end
  end
end
