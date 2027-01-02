# frozen_string_literal: true

module Views
  # A space's reports (the documents of kind report: dsm document list --kind report; one: its row, its
  # text, dsm record show, and its items, dsm record list): the list newest first, filtered by
  # definition and window, a row read in the peek; a report whole, its figures as tiles and
  # charts, its text, its items (done, dropped, added: each its page and peek), its findings and
  # its child spaces' reports (beret, 1z8u88k7lm: a report is a document, its pages dsm's).
  module Reports
    FRAME = "reports-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze
    CELL = "px-3 py-0 align-middle max-sm:border-0 max-sm:p-0"
    ROW = "reports-row relative border-b border-border text-sm hover:bg-accent sm:h-9 max-sm:flex " \
          "max-sm:flex-wrap max-sm:items-center max-sm:gap-x-3 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
    TERM = "text-muted-foreground"
    NUM = "font-mono tabular-nums"

    # What every page of the plugin shares: its paths (the app's, placed), a failure, an empty
    # state, a figure's tile
    module Parts
      def paths = context.fetch(:app)

      def failure(result, what = "dsm")
        render RubyUI::Alert.new(variant: :destructive, class: "failure") do
          render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { "#{what} did not answer" }
          render(RubyUI::AlertDescription.new { pre(class: "m-0 whitespace-pre-wrap") { result&.error.to_s } })
        end
      end

      # A space that reads no store (or Admin's, which is no space's): nothing to list
      def no_store(space)
        description = if space then "#{space} reads no document store (dsm store show --space #{space})."
                      else "Reports are a space's: open a space's Reports."
                      end
        render Views::Empty.new(title: "No reports here", description:)
      end

      # The window, from its start to its end, each a day and a time
      def window(report, **attrs)
        return span(class: "#{TERM} #{attrs[:class]}") { "no window" } unless report.window?

        span(class: "#{NUM} text-xs #{attrs[:class]}", title: "#{report.window_from_at} to #{report.window_to_at}") do
          from, to = [report.window_from_at, report.window_to_at].map { DsmUi::Reports.day(it) || "…" }
          plain "#{from} → #{to}"
        end
      end
    end

    # The filters beside the list: the search, then each facet that has a choice
    class Sidebar < Views::FilterSidebar
      ID = "report-filters"

      def initialize(filters:, path:) = super(filters:, id: ID, path:, frame: FRAME)

      private

      def hidden_fields
        not_fields
        order_fields
      end

      def sections
        search(value: filters.query, placeholder: "Search reports…", label: "Search the id, name or definition")
        filters.facets.each do |facet|
          next if filters.known(facet).empty?

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: 8)
        end
      end
    end

    # The store's reports: one line each, newest first by default (Written); a row's name opens it
    # in the peek (?report=), the whole page a click with a modifier or Expand away. On a phone the
    # headers hide and a row is two lines (its name, then its facts).
    class Table < Views::ListTable
      include Parts

      COLUMNS = [
        Column.new(key: "name", label: "Report", main: true),
        Column.new(key: "definition", label: "Definition", width: "sm:@max-4xl:hidden"),
        Column.new(key: "window", label: "Window", width: "sm:@max-3xl:hidden"),
        Column.new(key: "generated", label: "Written"),
        Column.new(key: "done", label: "Done"),
        Column.new(key: "dropped", label: "Dropped", width: "sm:@max-2xl:hidden"),
        Column.new(key: "added", label: "Added", width: "sm:@max-2xl:hidden"),
        Column.new(key: "findings", label: "Findings", width: "sm:@max-xl:hidden")
      ].freeze

      def initialize(filters:, path:, params: {})
        super(filters:, columns: COLUMNS, path:, link: LINK, params:, fold: Sidebar::ID, name: "reports",
              noun: "reports", sort_class: "[&>form]:border-0 [&>form]:p-0")
      end

      private

      def records = @filters.sort.apply(@filters.shown)

      def none_text = @filters.any? ? "No report matches. " : "No report written yet. "

      def row(report)
        href = paths.report_path(report.id)
        tr(class: ROW, data: { id: report.id }) do
          td(class: "#{CELL} max-sm:w-full") do
            a(href:, class: "block truncate font-medium", title: report.name, data: { peek: report.id }) do
              report.name || report.id
            end
          end
          td(class: "#{CELL} #{TERM} sm:@max-4xl:hidden max-sm:text-xs") { report.definition || "by hand" }
          td(class: "#{CELL} sm:@max-3xl:hidden max-sm:hidden") { window(report) }
          td(class: "#{CELL} #{NUM} text-xs max-sm:text-muted-foreground") do
            span(class: "sm:hidden #{TERM}") { "written " } if report.generated_day
            plain report.generated_day || "-"
          end
          count_cell(report.done, "done")
          count_cell(report.dropped, "dropped", "sm:@max-2xl:hidden")
          count_cell(report.added, "added", "sm:@max-2xl:hidden")
          td(class: "#{CELL} #{NUM} text-right sm:@max-xl:hidden max-sm:text-xs") do
            next plain("-") if report.findings_count.nil?

            span(class: "sm:hidden #{TERM}") { "findings " }
            span(class: report.blocking_count.to_i.positive? ? "text-destructive" : nil,
                 title: "#{report.blocking_count.to_i} blocking, #{report.minor_count.to_i} minor") do
              report.findings_count.to_s
            end
          end
        end
      end

      def count_cell(value, what, hides = nil)
        td(class: "#{CELL} #{NUM} text-right #{hides} max-sm:text-xs") do
          span(class: "sm:hidden #{TERM}") { "#{what} " }
          plain value.to_s
        end
      end
    end

    # The list's page: its frame (a filter reloads it), a failure in its place, the peek outside it
    class List < Phlex::HTML
      include Parts

      register_element :turbo_frame

      def initialize(result:, filters:, space:, store:, params: {}, peek: nil)
        @result = result
        @filters = filters
        @params = params
        @space = space
        @store = store
        @peek = peek
      end

      def view_template
        section(class: "reports-page") do
          turbo_frame(id: FRAME, target: "_top") do
            next no_store(@space) unless @store
            next failure(@result) unless @result&.ok?

            path = paths.reports_path
            sidebar = Sidebar.new(filters: @filters, path:)
            render(Views::ListPage.new(filters: @filters, sidebar:, title: "Reports", noun: "reports",
                                       name: "reports")) do
              render Table.new(filters: @filters, path:, params: @params)
            end
          end
          render Views::Peek.new(href: paths.report_path(Views::Peek::PLACEHOLDER), param: "report", open: @peek,
                                 label: "Report")
        end
      end
    end

    # One report: its heading, its figures (tiles, then the charts where it has numbers), its text,
    # and beside it its properties, its items (done, dropped, added) and its child spaces' reports;
    # its findings under the text. In the peek: one column, no breadcrumb.
    class Show < Phlex::HTML
      include Parts

      # The fields of its front matter the page shows beside its row's (the schema anfs/report's)
      FIELDS = %w[entry audience space_id store_id commits_count trailered_count claims_count backed_count
                  blocking_count minor_count coverage claim_accuracy docs_accuracy misses_count findings
                  child_report_ids].freeze

      # result: the store's reports (DsmUi::Reports.list; nil: no store), report: the one of id
      # among them (nil: none), items: its items' titles and states by id (DsmUi::Reports.items);
      # text: dsm record show's (its body); peek: drawn in the peek (Views::Peek)
      def initialize(id:, result:, report: nil, items: {}, text: nil, space: nil, peek: false)
        @id = id
        @result = result
        @report = report
        @items = items
        @text = text
        @space = space
        @peek = peek
      end

      def peek? = @peek

      def view_template
        render Views::Crumbs.new(trail: [["Reports", paths.reports_path], [@report&.name || @id, nil]]) unless @peek
        return no_store(@space) if @result.nil?
        return failure(@result) unless @result.ok?
        return missing unless @report

        # its fields as written (its front matter), and its items' titles and states
        @fields = FIELDS.to_h { [it, @report.fields[it]] }
        @titles = @items.transform_values { [it.title, it.state] }
        article(class: "reports-report flex min-w-0 flex-col gap-5", data: { id: @id }) do
          heading
          figures
          charts
          div(class: "grid min-w-0 gap-x-8 gap-y-5 #{"lg:grid-cols-[minmax(0,1fr)_20rem]" unless @peek}") do
            div(class: "min-w-0 max-w-3xl") do
              text
              findings
            end
            aside(class: "reports-side flex min-w-0 flex-col gap-5", aria_label: "Properties") do
              properties
              item_lists
              children
            end
          end
        end
        render Views::Peek.new(href: paths.item_path(Views::Peek::PLACEHOLDER), label: "Item") unless @peek
      end

      private

      def missing
        render Views::Empty.new(title: "No report #{@id}",
                                description: "dsm document list --kind report says which there are.") do
          a(href: paths.reports_path) { "The reports" }
        end
      end

      def heading
        header(class: "flex min-w-0 flex-col gap-1") do
          h1(class: "m-0 text-lg font-semibold") { @report.name || @id }
          p(class: "m-0 flex flex-wrap items-center gap-x-3 gap-y-1 text-sm #{TERM}") do
            code(class: "font-mono text-xs") { @id }
            span { @report.definition || "written by hand" }
            window(@report)
          end
        end
      end

      # The report's counts as tiles: what moved in its window, what it read, what it found
      def figures
        tiles = [["Done", @report.done, "items done"], ["Dropped", @report.dropped, "items dropped"],
                 ["Added", @report.added, "items added"]]
        tiles << ["Commits", @fields["commits_count"], trailered] unless @fields["commits_count"].nil?
        unless @report.findings_count.nil? && @fields["findings"].to_a.empty?
          tiles << ["Findings", findings_total, "#{@fields["blocking_count"].to_i} blocking"]
        end
        tiles << ["Coverage", DsmUi::Reports.percent(@fields["coverage"]), claims] unless @fields["coverage"].nil?
        return if tiles.all? { it[1].to_i.zero? && !it[1].is_a?(String) }

        columns = @peek ? "grid-cols-2" : "grid-cols-2 sm:grid-cols-3 lg:grid-cols-6"
        section(class: "reports-figures grid gap-3 #{columns}", aria_label: "Figures") do
          tiles.each { |label, value, note| tile(label, value, note) }
        end
      end

      def findings_total = @report.findings_count || Array(@fields["findings"]).size

      def trailered
        return "" if @fields["trailered_count"].nil?

        "#{@fields["trailered_count"]} with Dsm-Item:"
      end

      def claims
        backed = @fields["backed_count"]
        backed.nil? ? "" : "#{backed} of #{@fields["claims_count"].to_i} claims backed"
      end

      def tile(label, value, note)
        div(class: "reports-tile flex min-w-0 flex-col gap-1 rounded-lg border border-border bg-card px-4 py-3",
            data: { figure: label.downcase }) do
          span(class: "text-sm text-foreground") { label }
          span(class: "#{NUM} text-2xl font-semibold text-foreground") { value.to_s }
          span(class: "truncate font-mono text-xs #{TERM}", title: note) { note }
        end
      end

      # The charts, where the report has the numbers: its items by what happened, its commits with
      # and without an item, its findings by severity
      def charts
        panels = [items_chart, commits_chart, findings_chart].compact
        return if panels.empty?

        section(class: "reports-charts grid gap-4 #{"md:grid-cols-3" unless @peek}", aria_label: "Charts") do
          panels.each { |panel| div(class: "items-stats-panel min-w-0") { panel.call } }
        end
      end

      def items_chart
        buckets = [["Done", @report.done], ["Dropped", @report.dropped], ["Added", @report.added]]
        return if buckets.sum(&:last).zero?

        lambda do
          render Views::ChartFrame.new(caption: "Items", note: "in its window", legend: [%w[series-1 Items]],
                                       head: %w[What Items], rows: buckets) do
            render Views::Charts::Histogram.new(buckets:, label: "Items")
          end
        end
      end

      def commits_chart
        all = @fields["commits_count"].to_i
        with = @fields["trailered_count"].to_i
        return if all.zero?

        parts = [part("With an item", with, "series-3"), part("Without", all - with, "series-5")]
        stacked("Commits", "#{all} read", parts)
      end

      def findings_chart
        blocking = @fields["blocking_count"].to_i
        minor = @fields["minor_count"].to_i
        return if (blocking + minor).zero?

        stacked("Findings", "#{blocking + minor} found",
                [part("Blocking", blocking, "state-blocked"), part("Minor", minor, "series-4")])
      end

      def part(label, value, swatch) = Views::Charts::StackedBar::Part.new(label:, value:, swatch:)

      def stacked(caption, note, parts)
        lambda do
          render Views::ChartFrame.new(caption:, note:, legend: parts.map { [it.swatch, it.label] },
                                       head: ["Part", caption], rows: parts.map { [it.label, it.value] }) do
            render Views::Charts::StackedBar.new(parts:, label: caption)
          end
        end
      end

      # Its text, as the store keeps it (the markdown its skill wrote)
      def text
        return failure(@text, "dsm") if @text && !@text.ok?

        body = DsmUi::Reports.detail(@text)["body"].to_s
        return if body.strip.empty?

        section(class: "reports-text min-w-0", aria_label: "Report") { render Views::Markdown.new(body) }
      end

      def findings
        rows = Array(@fields["findings"]).map { DsmUi::Reports.hash(it) }
        return if rows.empty?

        section(class: "reports-findings mt-6 min-w-0") do
          h2(class: "mb-2 text-sm font-semibold") { "Findings (#{rows.size})" }
          div(class: "overflow-x-auto") do
            table(class: "w-full text-sm") do
              rows.each do |finding|
                tr(class: "border-b border-border align-top", data: { check: finding["check"] }) do
                  td(class: "py-1.5 pr-3") do
                    render Views::Badge.new(finding["severity"].to_s,
                                            tone: finding["severity"] == "blocking" ? :bad : :mute)
                  end
                  td(class: "py-1.5 pr-3 font-mono text-xs") { subject(finding["subject"].to_s) }
                  td(class: "py-1.5 pr-3 #{TERM} max-sm:hidden") { finding["check"].to_s }
                  td(class: "min-w-0 py-1.5") { finding["detail"].to_s }
                end
              end
            end
          end
        end
      end

      # A finding's subject: an item's id is its page and peek; a repo's name is as it is
      def subject(value)
        return plain(value) unless @titles.key?(value)

        item_link(value)
      end

      def properties
        dl(class: "reports-facts m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-1.5 text-sm") do
          fact("Definition", @report.definition)
          fact("Entry", @fields["entry"])
          fact("Written", DsmUi::Reports.at(@report.generated_at))
          fact("From", DsmUi::Reports.at(@report.window_from_at))
          fact("To", DsmUi::Reports.at(@report.window_to_at))
          fact("Audience", @fields["audience"])
          fact("Space", @fields["space_id"])
          fact("Claims", claims) unless claims.empty?
          fact("Claim accuracy", DsmUi::Reports.percent(@fields["claim_accuracy"]))
          fact("Docs accuracy", DsmUi::Reports.percent(@fields["docs_accuracy"]))
          fact("Missed", @fields["misses_count"]&.to_s)
        end
      end

      def fact(term, value)
        return if value.nil? || value.to_s.empty?

        dt(class: TERM) { term }
        dd(class: "m-0 min-w-0 break-words") { value.to_s }
      end

      # Its items, each its page and peek: done, dropped and added in its window, else every one it names
      def item_lists
        lists = [["Done", @report.done_item_ids], ["Dropped", @report.dropped_item_ids],
                 ["Added", @report.added_item_ids]].reject { Array(it[1]).empty? }
        lists = [["Items", @report.item_ids]] if lists.empty? && Array(@report.item_ids).any?
        lists.each do |label, ids|
          details(class: "reports-items group", open: label == "Done" || lists.size == 1,
                  data: { list: label.downcase }) do
            summary(class: "cursor-pointer text-sm font-semibold") do
              plain label
              span(class: "ml-1 #{NUM} text-xs #{TERM}") { Array(ids).size.to_s }
            end
            ul(class: "m-0 mt-1 flex list-none flex-col gap-0.5 p-0") do
              Array(ids).each { |id| li(class: "min-w-0 truncate text-sm") { item_link(id, title: true) } }
            end
          end
        end
      end

      def item_link(id, title: false)
        name, state = @titles[id]
        # in a report's peek, an item's link is its page (the peek holds the report)
        a(href: paths.item_path(id), class: "font-mono text-xs", title: name && "#{name} (#{state})",
          data: (@peek ? {} : { peek: id })) { id }
        plain " #{name}" if title && name
      end

      # The child spaces' reports a rollup names (child_report_ids), each its page where its store
      # is this one or none is named (its space's page otherwise: the id said)
      def children
        ids = Array(@fields["child_report_ids"])
        return if ids.empty?

        section(class: "reports-children") do
          h2(class: "mb-1 text-sm font-semibold") { "Child spaces' reports" }
          ul(class: "m-0 flex list-none flex-col gap-0.5 p-0") do
            ids.each do |value|
              store, id = DsmUi::Reports.child(value)
              li(class: "text-sm") do
                if [nil, @fields["store_id"]].include?(store)
                  next a(href: paths.report_path(id), class: "font-mono text-xs") { id }
                end

                span(class: "font-mono text-xs", title: "In store #{store}") { id.to_s }
              end
            end
          end
        end
      end
    end

    # The peek's frame: the report alone (Views::Peek), no layout
    class Peeked < Phlex::HTML
      register_element :turbo_frame

      def initialize(view) = @view = view
      def view_template = turbo_frame(id: Views::Peek::FRAME) { render @view }
    end
  end
end
