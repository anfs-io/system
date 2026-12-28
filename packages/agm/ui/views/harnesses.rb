# frozen_string_literal: true

require_relative "../lib/agm_ui"

module Views
  # This host's harnesses (agm harness list, one: agm harness show) and what is declared against
  # what each harness has (agm installation validate): Admin's, as tabs. Its parts (Parts, Sidebar,
  # Table, ListFrame) are every page's of the plugin, a space's Hooks section's too.
  module Harnesses
    CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"
    ROW = "border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-col max-sm:gap-0.5 " \
          "max-sm:px-3 max-sm:py-2"
    TERM = "text-muted-foreground"

    # What every page of the plugin shares: its paths (the app's, placed), the one status language,
    # a failure, a property list, a command to run at a terminal (agm skip)
    module Parts
      def paths = context.fetch(:app)

      def badge(status) = render(Views::Badge.new(status.to_s, tone: AgmUi.tone(status)))

      def failure(result, what = "agm")
        render RubyUI::Alert.new(variant: :destructive, class: "failure") do
          render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { "#{what} did not answer" }
          render RubyUI::AlertDescription.new do
            pre(class: "m-0 whitespace-pre-wrap") { result&.error.to_s }
            if result&.needs_terminal?
              pre(class: "m-0 whitespace-pre-wrap") { "Run this in a terminal: #{Array(result.command).join(" ")}" }
            end
          end
        end
      end

      # term => value pairs, those with nothing left out
      def properties(pairs, **attrs)
        dl(class: "m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-1.5 text-sm #{attrs[:class]}".strip) do
          pairs.each do |term, value|
            next if value.nil? || value.to_s.empty?

            dt(class: TERM) { term }
            dd(class: "m-0 min-w-0 break-words") { value.is_a?(Proc) ? value.call : plain(value.to_s) }
          end
        end
      end

      # A command a person runs at a terminal (agm skip is --grant terminal), selectable whole
      def command(text, label)
        div(class: "agm-command flex min-w-0 flex-col gap-1") do
          span(class: "text-xs #{TERM}") { label }
          code(class: "block select-all overflow-x-auto rounded-md border border-border bg-muted px-2 py-1 " \
                      "font-mono text-xs") { text }
        end
      end

      def tabs(current)
        Views::PageTabs.new(tabs: [["Harnesses", paths.harnesses_path], ["Drift", paths.harness_drift_path]], current:)
      end
    end

    # A list's filters (each of its model's facets, and the search), for every list of the plugin
    class Sidebar < Views::FilterSidebar
      def initialize(filters:, id:, path:, frame:, placeholder:)
        super(filters:, id:, path:, frame:)
        @placeholder = placeholder
      end

      private

      def hidden_fields
        not_fields
        order_fields
      end

      def sections
        search(value: filters.query, placeholder: @placeholder)
        filters.facets.each do |facet|
          next if filters.known(facet).empty?

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: 8)
        end
      end
    end

    # A list's table, in the order its header asks
    class Table < Views::ListTable
      include Parts

      private

      def records = @filters.sort.apply(@filters.shown)
    end

    # The page of a list: its frame, a failure in its place, else the list page whole
    class ListFrame < Phlex::HTML
      include Parts

      register_element :turbo_frame

      # table: ->(filters, sidebar) { a Table }; heading: what the head says
      def initialize(result:, filters:, frame:, sidebar:, title:, noun:, table:, name: noun, tabs: nil, summary: nil)
        @name = name
        @result = result
        @filters = filters
        @frame = frame
        @sidebar = sidebar
        @title = title
        @noun = noun
        @table = table
        @tabs = tabs
        @summary = summary
      end

      def view_template
        render @tabs if @tabs
        section(class: "#{@name}-page") do
          turbo_frame(id: @frame, target: "_top") do
            next failed unless @result&.ok?

            render(Views::ListPage.new(filters: @filters, sidebar: @sidebar, title: @title, noun: @noun, name: @name,
                                       summary: @summary)) do
              render @table.call(@filters, @sidebar)
            end
          end
        end
      end

      private

      def failed
        header(class: "page-head mb-3") { h1 { @title } }
        failure(@result)
      end
    end

    # The harnesses: whether agm can run each
    class List < Phlex::HTML
      include Parts

      FRAME = "harnesses-page"

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        path = paths.harnesses_path
        sidebar = Sidebar.new(filters: @filters, id: "harness-filters", path:, frame: FRAME,
                              placeholder: "Search harnesses…")
        render ListFrame.new(
          result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "harnesses", title: "Harnesses",
          tabs: tabs(path), table: ->(filters, side) { HarnessTable.new(filters:, sidebar: side, params: @params) }
        )
      end
    end

    class HarnessTable < Table
      COLUMNS = [
        Column.new(key: "harness", label: "Harness", width: "w-48"),
        Column.new(key: "status", label: "Status", width: "w-28"),
        Column.new(key: "package", label: "Package", sort: false, width: "max-md:hidden"),
        Column.new(key: "version", label: "Version", width: "w-28 max-sm:hidden"),
        Column.new(key: "command", label: "Command", sort: false, width: "w-36 max-lg:hidden")
      ].freeze

      def initialize(**) = super(columns: COLUMNS, name: "harnesses", noun: "harnesses", **)

      private

      def none_text = @filters.any? ? "No harness matches. " : "No harness is installed (a package with meta.harness). "

      def row(harness)
        href = paths.harness_path(harness.harness)
        tr(class: "harnesses-row #{ROW}", data: { id: harness.harness, keys_row: "", href: }) do
          td(class: CELL) do
            a(href:, class: "font-medium") { harness.harness }
            span(class: "ml-2 text-xs #{TERM}") { harness.title } if harness.title
          end
          td(class: CELL) { badge(harness.status) }
          td(class: "#{CELL} #{TERM} max-md:hidden") { harness.package }
          td(class: "#{CELL} tabular-nums max-sm:hidden") { harness.version }
          td(class: "#{CELL} font-mono text-xs max-lg:hidden") { harness.command }
        end
      end
    end

    # One harness: its package and adapter, what it reads where
    class Show < Phlex::HTML
      include Parts

      LABELS = { "instructions" => "Instructions", "skills" => "Skills", "mcp" => "MCP servers",
                 "hooks" => "Hooks" }.freeze

      def initialize(result:, name:)
        @result = result
        @name = name
      end

      def view_template
        render Views::Crumbs.new(trail: [["Harnesses", paths.harnesses_path], [@name, nil]])
        return failure(@result) unless @result&.ok?

        detail = AgmUi.detail(@result)
        article(class: "harnesses-harness", data: { id: detail["harness"] }) do
          header(class: "flex flex-wrap items-center gap-x-3 gap-y-1") do
            h1(class: "m-0 text-lg font-semibold") { detail["harness"].to_s }
            span(class: "text-sm #{TERM}") { detail["title"].to_s }
            badge(detail["status"])
          end
          div(class: "mt-4 grid gap-6 lg:grid-cols-2") do
            properties([["Package", detail["package"]], ["Version", detail["version"]],
                        ["Command", detail["command"]], ["Adapter", detail["adapter"]]])
            div(class: "flex min-w-0 flex-col gap-4") do
              %w[instructions skills mcp hooks].each { reads(it, detail[it]) }
            end
          end
        end
      end

      private

      # Where it reads a part, by scope (user, project)
      def reads(part, where)
        where = where.respond_to?(:to_h) ? where.to_h : {}
        return if where.empty?

        section(class: "harnesses-#{part}") do
          h2(class: "mb-1 text-sm font-semibold") { LABELS.fetch(part) }
          properties(where.map { |scope, path| [scope.to_s, path] })
        end
      end
    end

    # agm installation validate's rows: what is declared against what each harness has (agm apply puts
    # it there)
    class Drift < Phlex::HTML
      include Parts

      FRAME = "drift-page"
      # What agm apply puts in place: a fail row whose fix it is (missing or partial; a replaced file
      # of yours is a warn, what a harness cannot say a skip)
      APPLY = "agm apply"

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        path = paths.harness_drift_path
        sidebar = Sidebar.new(filters: @filters, id: "drift-filters", path:, frame: FRAME,
                              placeholder: "Search drift…")
        render ListFrame.new(
          result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "rows", name: "drift", title: "Drift",
          tabs: tabs(path), summary: -> { summary },
          table: ->(filters, side) { DriftTable.new(filters:, sidebar: side, params: @params) }
        )
      end

      private

      def summary
        bad = @filters.records.count { it.status == "fail" && it.fix == APPLY }
        p(class: "drift-summary m-0 text-xs #{TERM}") do
          next plain("Nothing missing: every harness has what is declared.") if bad.zero?

          plain "#{bad} missing or partial: "
          code { "agm apply" }
          plain " puts what is missing in place ("
          code { "agm apply -n" }
          plain " says what it would do)."
        end
      end
    end

    class DriftTable < Table
      COLUMNS = [
        Column.new(key: "harness", label: "Harness", width: "w-28"),
        Column.new(key: "part", label: "Part", width: "w-28"),
        Column.new(key: "scope", label: "Scope", width: "w-36 max-sm:hidden"),
        Column.new(key: "status", label: "Status", width: "w-28"),
        Column.new(key: "detail", label: "Detail", sort: false)
      ].freeze

      def initialize(**) = super(columns: COLUMNS, name: "drift", noun: "rows", **)

      private

      def none_text = @filters.any? ? "No row matches. " : "No harness is installed: nothing to check. "

      def row(drift)
        tr(class: "drift-row #{ROW}", data: { harness: drift.harness, part: drift.part, status: drift.status }) do
          td(class: "#{CELL} font-medium") { drift.harness }
          td(class: CELL) { drift.part }
          td(class: "#{CELL} #{TERM} max-sm:hidden") { drift.scope }
          td(class: CELL) { badge(drift.status) }
          td(class: "#{CELL} #{TERM}") { drift.detail }
        end
      end
    end
  end
end
