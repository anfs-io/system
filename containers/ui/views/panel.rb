# frozen_string_literal: true

require "uri"

module Views
  # One kind as a table. This is the unit the event stream replaces.
  class Panel < Phlex::HTML
    include Sortable # sort_value
    include Clock

    HOME = Dir.home
    # The actions that ask first: a removal, and a push (it leaves the machine).
    CONFIRM = %w[remove push].freeze
    # Rows that need attention first, healthy ones after, the absent last (anfs-xhlj 8)
    RANK = { bad: 0, warn: 1, good: 2, mute: 3 }.freeze
    # What is not there (not created, not installed, available): hidden until "Show all"
    # (anfs-xhlj 9; public/controllers/filter_controller.js), unless a filter asks for its status
    ABSENT = ["not created", "not installed", "available"].freeze

    # jobs is the latest job per subject, or nil for a viewer who may not act. params: the page's
    # query: q (the filter's words), all=1 (the absent too), page and per (Anfs::Pager), sort and dir
    # (Anfs::Sort).
    def initialize(kind:, snapshot:, jobs: nil, params: {})
      @kind = kind
      @snapshot = snapshot
      @jobs = jobs if kind.action
      @params = params.to_h
      @words = @params["q"].to_s.downcase.split
      @all = @params["all"] == "1"
    end

    def view_template
      section(id: "panel-#{@kind.key}", class: "panel", data: counts) do
        if @snapshot.nil?
          div(class: "scroll p-4") { render Loading.new(lines: 6, height: "h-4") }
        elsif @snapshot.result.ok?
          listing
        else
          failure(@snapshot.result)
        end
      end
    end

    private

    # The rows the filter keeps (the server's, as the filter controller's: anfs-i1rk), in the order
    # chosen by a header (Anfs::Sort, anfs-6vcb: the whole list, then paged), else the page's (attention
    # first); then this page of them. A grouped kind sorts within its groups, each saying its whole size.
    def listing
      pager = Anfs::Pager.new(sorted, path: "/#{@kind.key}", params: @params)
      div(class: "scroll") do
        render SortSelect.new(sort:, path: "/#{@kind.key}", params: @params, help: column_help)
        table(data: { sort_key: @kind.key }) do
          thead do
            tr do
              @kind.columns.each do |header, key|
                render SortHead.new(sort:, key:, href: sort_href(key), class: "px-3",
                                    help: (help_id(header) if @kind.help[header]))
              end
              render SortHead.new(sort:, key: "status", href: sort_href("status"), class: "px-3",
                                  help: help_id("Status"))
              th if @jobs
            end
          end
          @kind.grouped ? groups(pager.rows) : tbody { pager.rows.each { |row| table_row(row) } }
        end
      end
      render Pager.new(pager:, noun: "#{@kind.id}s", label: "#{@kind.label} pages")
      help
    end

    def attention_first(rows)
      rows.each_with_index.sort_by { |row, i| [RANK.fetch(Anfs.tone(@kind.status[row].to_s)), i] }.map(&:first)
    end

    # data-tokens gives the filter exact terms (source:stack status:running category:pde)
    # alongside the row's visible text.
    def table_row(row)
      status = @kind.status[row].to_s
      tr(data: { filter_target: "row", tokens: tokens(row, status), absent: ("true" if ABSENT.include?(status)) }) do
        @kind.columns.each_value.with_index do |key, index|
          td { column_cell(row, key, index) }
        end
        td(class: "status") { render Badge.new(status) }
        td(class: "action") { action(*@kind.action[row]) } if @jobs
      end
    end

    # The one thing that can be done to this row, or how it is going.
    def action(verb = nil, subject = nil)
      return if verb.nil?

      job = @jobs[subject]
      return a(href: "/commands/#{job.id}", class: "busy") { "#{job.verb}…" } if job&.running?

      if failed?(job)
        a(href: "/commands/#{job.id}", class: "tone-bad", title: job.output.last) { "#{job.verb} #{job.status}" }
      end
      # The verb on the row (Kind#action_request): Turbo sends it with the page's CSRF token
      method, path = @kind.action_request(verb, subject)
      form(method:, action: path, data: confirmation(verb, subject)) do
        input(type: "hidden", name: "back", value: back) unless back.empty?
        render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm,
                                  class: "h-7 min-w-17 px-2.5 #{"text-destructive" if verb == "remove"}") do
          verb.capitalize
        end
      end
    end

    # This page's query, sent with an action so its answer renders the same page
    def back = @back ||= URI.encode_www_form(@params.slice("q", "all", "page", "per", "sort", "dir"))

    # A command that needs a terminal did not fail, but did not happen either: say what to run.
    def failed?(job) = ["failed", Anfs::Jobs::NEEDS_TERMINAL_STATUS].include?(job&.status)

    # Why the last attempt on this row failed, under the row's own cells.
    def reason(subject)
      job = @jobs&.[](subject)
      a(href: "/commands/#{job.id}", class: "reason") { job.output.last } if failed?(job) && job.output.any?
    end

    def confirmation(verb, subject) = CONFIRM.include?(verb) ? { turbo_confirm: "#{verb.capitalize} #{subject}?" } : {}

    def cell(value)
      case value
      when nil, "" then span(class: "muted") { "–" }
      when Array then plain value.join(", ")
      else breakable(home(value.to_s))
      end
    end

    def home(text) = text.sub(/\A#{Regexp.escape(HOME)}/o, "~")

    def failure(result)
      return terminal(result) if result.needs_terminal?

      alert(:destructive, "#{@kind.command} failed#{" (exit #{result.exit_code})" if result.exit_code}") do
        pre(class: "m-0 whitespace-pre-wrap") { result.error }
      end
    end
  end

  # A panel's order (anfs-6vcb): a header's choice, on the server, over the whole list
  class Panel
    private

    # The columns, as Anfs::Sort reads them: each by its value as the cell shows it (a path under the
    # home as ~), versions as versions; the status by its word
    def sort
      @sort ||= begin
        columns = @kind.columns.map do |header, key|
          Anfs::Sort::Column.new(key:, label: header, type: ("version" if key == "version"),
                                 value: ->(row) { home(sort_value(row[key])) })
        end
        status = Anfs::Sort::Column.new(key: "status", label: "Status", value: ->(row) { @kind.status[row].to_s })
        Anfs::Sort.new([*columns, status], params: @params)
      end
    end

    def sort_href(key) = sort.href("/#{@kind.key}", @params, key)

    # The whole list in the order chosen: within each group for a grouped kind
    def sorted
      return shown unless sort.chosen?

      @kind.grouped ? shown.group_by(&@kind.source).values.flat_map { sort.apply(it) } : sort.apply(shown)
    end

    # The columns' ? for the phone, where the headers are hidden
    def column_help
      [["Status", help_id("Status")], *@kind.help.keys.map { [it, help_id(it)] }]
    end
  end

  # What a panel shows of its rows (anfs-i1rk): the filter's, on the server, then a page of them
  class Panel
    private

    # Every row in the page's order: a grouped kind's by group (its sources' order), attention first
    # within each; else attention first
    def ordered
      @ordered ||= begin
        rows = @snapshot.result.rows
        @kind.grouped ? rows.group_by(&@kind.source).values.flat_map { attention_first(it) } : attention_first(rows)
      end
    end

    # What the words match (each in the row's text or its tokens)
    def matched = @matched ||= ordered.select { |row| @words.all? { text(row).include?(it) } }

    def absent?(row) = ABSENT.include?(@kind.status[row].to_s)

    # The absent are hidden unless Show all, a status: word, or every row is absent
    def hides_absent?
      !@all && @words.none? { it.start_with?("status:") } && matched.count { absent?(it) } < matched.size
    end

    def shown = @shown ||= hides_absent? ? matched.reject { absent?(it) } : matched

    # What the filter controller says and offers: shown of total, and Show all while some are absent
    def counts
      return {} unless @snapshot&.result&.ok?

      { total: ordered.size, shown: shown.size, absent: matched.count { absent?(it) }, matched: matched.size,
        query: @params["q"].to_s, all: (@all ? "1" : nil) }.compact
    end

    # A row's words, as the filter controller reads them: its cells' text, its status and action, its
    # tokens
    def text(row)
      @texts ||= {}.compare_by_identity
      @texts[row] ||= begin
        status = @kind.status[row].to_s
        cells = @kind.columns.each_value.map { Array(row[it]).map { home(it.to_s) }.join(", ") }
        [*cells, status, @kind.action[row]&.first, tokens(row, status)].compact.join(" ").downcase
      end
    end

    def column_cell(row, key, index)
      if @kind.tags[key] then tags(row[key])
      elsif index.zero? then first_cell(row, row[key])
      else cell(row[key])
      end
      reason(@kind.action[row]&.last) if index.zero? && @jobs
    end
  end

  # A panel's cells beyond the plain ones, its help popovers and a grouped kind's groups.
  class Panel
    private

    def tokens(row, status)
      words = ["source:#{@kind.source[row]}", "status:#{status.tr(" ", "-")}"]
      @kind.tags.each { |key, word| Array(row[key]).each { words << "#{word}:#{it}" } }
      words.join(" ")
    end

    # The resource, with its description (tip) as a tooltip: the title without JS, the tip
    # controller's own (public/controllers/tip_controller.js) with it.
    def first_cell(row, value)
      tip = row[@kind.tip].to_s if @kind.tip
      return cell(value) if tip.nil? || tip.empty?

      span(class: "tip", title: tip, tabindex: 0, data: { controller: "tip" }) { cell(value) }
    end

    def tags(values)
      values = Array(values)
      return span(class: "muted") { "–" } if values.empty?

      values.each { |tag| span(class: "tag") { tag } }
    end

    def help_id(header) = "help-#{@kind.key}-#{header.downcase}"

    # The ? beside the page's title (KindPage): what the list is read with, and when it last changed
    def about
      div(id: "about-#{@kind.key}", popover: true, class: "help-pop", role: "dialog", aria_label: @kind.label) do
        strong { @kind.label }
        dl do
          dt { "Read with" }
          dd { code { @kind.command } }
          dt { "Last changed" }
          dd { clock(@snapshot.changed_at) }
        end
      end
    end

    def help
      about
      render Help.new(id: help_id("Status"), title: "#{@kind.label}: Status", terms: @kind.meanings, badges: true)
      @kind.help.each do |header, terms|
        render Help.new(id: help_id(header), title: "#{@kind.label}: #{header}", terms:)
      end
    end

    # One accordion group per source (public/controllers/accordion_controller.js): a header row
    # that opens and closes it, with the source's count and statuses, then its rows. Closed
    # unless the browser remembers it open, or the filter matches in it; open without JS.
    def groups(rows)
      span = @kind.columns.size + (@jobs ? 2 : 1)
      whole = shown.group_by(&@kind.source)
      # the groups in the list's order (its sources'), each one's rows attention first (ordered);
      # the header counts the whole group, the page shows its part
      rows.group_by(&@kind.source).each do |source, members|
        name = source || "no source"
        all = whole.fetch(source, members)
        tbody(data: { controller: "accordion", accordion_key_value: @kind.key, accordion_name_value: name,
                      accordion_attention_value: attention?(all).to_s, filter_target: "group" }) do
          tr(class: "group", data: { sort_fixed: true }) do
            th(colspan: span, scope: "rowgroup") { group_toggle(name, all) }
          end
          members.each { |row| table_row(row) }
        end
      end
    end

    # A group with something to do opens unless the person closed it (anfs-xhlj 8)
    def attention?(members) = members.any? { %i[bad warn].include?(Anfs.tone(@kind.status[it].to_s)) }

    def group_toggle(name, members)
      button(type: "button", class: "group-toggle", aria_expanded: "true",
             data: { accordion_target: "trigger", action: "accordion#toggle" }) do
        chevron
        strong { name }
        span(class: "muted") { "#{members.size} #{members.size == 1 ? @kind.id : "#{@kind.id}s"}" }
        span(class: "group-tally") do
          Anfs.tally(@kind, members).each do |status, count|
            span(class: "tone-#{Anfs.tone(status)}") { "#{count} #{status}" }
          end
        end
      end
    end

    # ruby_ui's AccordionIcon: a chevron, turned by CSS with the group's state.
    def chevron
      svg(class: "chevron", viewBox: "0 0 20 20", fill: "currentColor", aria_hidden: "true") do |s|
        s.path(fill_rule: "evenodd", clip_rule: "evenodd",
               d: "M5.23 7.21a.75.75 0 011.06.02L10 11.168l3.71-3.938a.75.75 0 111.08 1.04l-4.25 4.5a.75.75 " \
                  "0 01-1.08 0l-4.25-4.5a.75.75 0 01.02-1.06z")
      end
    end
  end

  class Panel
    private

    # Paths and URLs wrap after a slash on a narrow screen, not mid-word.
    def breakable(text)
      text.split(%r{(?<=/)}).each_with_index do |part, index|
        raw safe("<wbr>") if index.positive? # Phlex closes wbr as if it had content
        plain part
      end
    end

    def terminal(result)
      alert(:warning, "Run this in a terminal:") do
        pre(class: "m-0 whitespace-pre-wrap text-foreground") { Array(result.command).join(" ") }
        p(class: "muted m-0 mt-1") { result.error }
      end
    end

    # ruby_ui's Alert: why a list could not be read, and what to do
    def alert(variant, title, &)
      render RubyUI::Alert.new(variant:, class: "failure") do
        render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { title }
        render(RubyUI::AlertDescription.new(class: "text-sm"), &)
      end
    end
  end

  # A kind's page: heading, filter box, and its panel.
  class KindPage < Phlex::HTML
    def initialize(kind:, panel:, query:)
      @kind = kind
      @panel = panel
      @query = query
    end

    def view_template
      div(data: { controller: "filter" }) do
        header(class: "page-head") do
          h1(class: "flex items-center") do
            plain @kind.label
            button(type: "button", class: "help", popovertarget: "about-#{@kind.key}", aria_label: "About this list",
                   title: "About this list", data: { controller: "help", action: "help#place" }) do
              "?"
            end
          end
          div(class: "relative ml-auto w-full max-w-md basis-64 grow sm:w-auto") do
            render RubyUI::Input.new(type: "search", name: "q", value: @query, placeholder:, autocomplete: "off",
                                     aria_label: "Filter #{@kind.label}", class: "pr-8",
                                     data: { filter_target: "input", action: "input->filter#apply" })
            kbd(class: "pointer-events-none absolute top-1/2 right-2 -translate-y-1/2 text-muted-foreground",
                aria_hidden: "true") { "/" }
          end
          span(class: "muted tabular-nums", data: { filter_target: "count" })
          render RubyUI::Button.new(variant: :ghost, size: :sm, class: "show-all hidden h-8 pointer-coarse:h-11",
                                    aria_pressed: "false",
                                    data: { filter_target: "all", action: "filter#toggleAll" }) do
            "Show all"
          end
        end
        render @panel
      end
    end

    private

    def placeholder = "Filter, e.g. source:stack status:dirty#{" category:pde" if @kind.tags.any?}…"
  end
end
