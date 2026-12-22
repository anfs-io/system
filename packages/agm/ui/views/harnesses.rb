# frozen_string_literal: true

require_relative "../lib/agm_ui"
require_relative "agents"

module Views
  # This host's harnesses (agm harness list, one: agm harness show), its session hosts (agm host
  # list) and what is declared against what each harness has (agm check): Admin's, as tabs
  module Harnesses
    CELL = Views::Agents::CELL
    ROW = Views::Agents::ROW
    TERM = Views::Agents::TERM

    module Parts
      include Views::Agents::Parts

      def tabs(current)
        Views::PageTabs.new(tabs: [["Harnesses", paths.harnesses_path], ["Session hosts", paths.session_hosts_path],
                                   ["Drift", paths.harness_drift_path]], current:)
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
        sidebar = Views::Agents::Sidebar.new(filters: @filters, id: "harness-filters", path:, frame: FRAME,
                                             placeholder: "Search harnesses…")
        render Views::Agents::ListFrame.new(
          result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "harnesses", title: "Harnesses",
          tabs: tabs(path), table: ->(filters, side) { HarnessTable.new(filters:, sidebar: side, params: @params) }
        )
      end
    end

    class HarnessTable < Views::Agents::Table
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

    # One harness: its package and adapter, what it reads where, the agents that name it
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
              agents(Array(detail["agents"]))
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

      def agents(refs)
        return if refs.empty?

        section(class: "harnesses-agents") do
          h2(class: "mb-1 text-sm font-semibold") { "Agents that name it" }
          ul(class: "m-0 list-none p-0 text-sm") do
            refs.each { |ref| li { a(href: paths.agent_definition_path(ref)) { ref } } }
          end
        end
      end
    end

    # The session hosts: where interactive agents' sessions live, the one agm uses
    class Hosts < Phlex::HTML
      include Parts

      FRAME = "hosts-page"

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        path = paths.session_hosts_path
        sidebar = Views::Agents::Sidebar.new(filters: @filters, id: "host-filters", path:, frame: FRAME,
                                             placeholder: "Search session hosts…")
        render Views::Agents::ListFrame.new(
          result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "hosts", title: "Session hosts",
          tabs: tabs(path), table: ->(filters, side) { HostTable.new(filters:, sidebar: side, params: @params) }
        )
      end
    end

    class HostTable < Views::Agents::Table
      COLUMNS = [
        Column.new(key: "host", label: "Host", width: "w-40"),
        Column.new(key: "status", label: "Status", width: "w-28"),
        Column.new(key: "current", label: "Used", sort: false, width: "w-20"),
        Column.new(key: "package", label: "Package", sort: false, width: "max-md:hidden"),
        Column.new(key: "priority", label: "Priority", sort: false, width: "w-20 max-sm:hidden")
      ].freeze

      def initialize(**) = super(columns: COLUMNS, name: "hosts", noun: "hosts", **)

      private

      def none_text = @filters.any? ? "No session host matches. " : "No session host is installed (meta.session_host). "

      def row(host)
        tr(class: "hosts-row #{ROW}", data: { id: host.host }) do
          td(class: "#{CELL} font-medium") { host.host }
          td(class: CELL) { badge(host.status) }
          td(class: CELL) { host.current ? "used" : muted("-") }
          td(class: "#{CELL} #{TERM} max-md:hidden") { host.package }
          td(class: "#{CELL} tabular-nums max-sm:hidden") { host.priority.to_s }
        end
      end
    end

    # agm check's rows: what is declared against what each harness has (agm sync puts it there)
    class Drift < Phlex::HTML
      include Parts

      FRAME = "drift-page"
      # What agm sync puts in place (replaced is something of yours there, skipped what a harness cannot say)
      SYNCED = %w[missing partial].freeze

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        path = paths.harness_drift_path
        sidebar = Views::Agents::Sidebar.new(filters: @filters, id: "drift-filters", path:, frame: FRAME,
                                             placeholder: "Search drift…")
        return drifted if drift_lost?

        render Views::Agents::ListFrame.new(
          result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "rows", name: "drift", title: "Drift",
          tabs: tabs(path), summary: -> { summary },
          table: ->(filters, side) { DriftTable.new(filters:, sidebar: side, params: @params) }
        )
      end

      private

      # agm check exits 1 when anything is not ok, and the toolkit API answers a tool's exit N > 0 as
      # error N without its output: the rows are a terminal's
      def drift_lost? = !@result&.ok? && @result&.exit_code == 1

      def drifted
        render tabs(paths.harness_drift_path)
        header(class: "page-head mb-3 mt-3") { h1 { "Drift" } }
        render RubyUI::Alert.new(variant: :warning, class: "drift-found") do
          render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { "agm check found drift" }
          render RubyUI::AlertDescription.new do
            plain "Something declared is not in place. Its rows are agm check's at a terminal: "
            code { "agm check --status=^ok" }
            plain "; "
            code { "agm sync" }
            plain " puts what is missing in place."
          end
        end
      end

      def summary
        bad = @filters.records.count { SYNCED.include?(it.status) }
        p(class: "drift-summary m-0 text-xs #{TERM}") do
          next plain("Nothing missing: every harness has what is declared.") if bad.zero?

          plain "#{bad} missing or partial: "
          code { "agm sync" }
          plain " puts what is missing in place ("
          code { "agm sync -n" }
          plain " says what it would do)."
        end
      end
    end

    class DriftTable < Views::Agents::Table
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
