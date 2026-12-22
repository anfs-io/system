# frozen_string_literal: true

require_relative "../lib/agm_ui"

module Views
  # agm's pages (anfs-1msga; plugin.rb says the paths): a space's long-running agents (agm status, a
  # list page of anfs/ui's parts), one of them (its state, session, spend, runs, up and down, and the
  # commands a terminal runs), the agents the sources define (agm list) and one (agm show), and the
  # section of a space's page.
  module Agents
    CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"
    ROW = "border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-col max-sm:gap-0.5 " \
          "max-sm:px-3 max-sm:py-2"
    TERM = "text-muted-foreground"

    # What every page of the plugin shares: its paths (the app's, placed), the one status language,
    # a failure, a property list, a command to run at a terminal
    module Parts
      def paths = context.fetch(:app)

      # title: the whole status, when the badge says only its state (crashed, its reason in the title)
      def badge(status, title: nil) = render(Views::Badge.new(status.to_s, tone: AgmUi.tone(status), title:))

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

      # A command a person runs (a terminal's: agm attach is --grant terminal), selectable whole
      def command(text, label)
        div(class: "agents-command flex min-w-0 flex-col gap-1") do
          span(class: "text-xs #{TERM}") { label }
          code(class: "block select-all overflow-x-auto rounded-md border border-border bg-muted px-2 py-1 " \
                      "font-mono text-xs") { text }
        end
      end

      def muted(text) = span(class: TERM) { text }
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

    # The long-running agents (agm status) of the page's place: every space's, an organisation's,
    # one space's (?space=; anfs-r569a: the page's space)
    class List < Phlex::HTML
      include Parts

      FRAME = "agents-page"

      def initialize(result:, filters:, params: {}, space: nil)
        @result = result
        @filters = filters
        @params = params
        @space = space
      end

      def view_template
        path = paths.agents_path
        sidebar = Sidebar.new(filters: @filters, id: "agent-filters", path:, frame: FRAME,
                              placeholder: "Search agents…")
        render ListFrame.new(result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "agents",
                             title: @space ? "Agents of #{@space}" : "Agents",
                             tabs: Views::PageTabs.new(tabs: [["Agents", path],
                                                              ["Definitions", paths.agent_definitions_path]],
                                                       current: path),
                             table: ->(filters, side) { AgentTable.new(filters:, sidebar: side, params: @params) })
      end
    end

    class AgentTable < Table
      COLUMNS = [
        Column.new(key: "agent", label: "Agent"),
        Column.new(key: "state", label: "State", width: "w-36"),
        Column.new(key: "session", label: "Session", sort: false, width: "w-28 max-md:hidden"),
        Column.new(key: "harness", label: "Harness", sort: false, width: "w-28 max-lg:hidden"),
        Column.new(key: "spent", label: "Spent (24 h)", width: "w-32"),
        Column.new(key: "since", label: "Since", width: "w-52 max-sm:hidden")
      ].freeze

      def initialize(**) = super(columns: COLUMNS, name: "agents", noun: "agents", **)

      private

      def none_text = @filters.any? ? "No agent matches. " : "No space runs a long-running agent (run: always). "

      def row(agent)
        tr(class: "agents-row #{ROW}", data: { id: agent.agent, state: agent.state, keys_row: "",
                                               href: paths.agent_path(agent.agent) }) do
          td(class: CELL) do
            a(href: paths.agent_path(agent.agent), class: "font-medium") { agent.role }
            span(class: "ml-2 text-xs #{TERM}") { agent.space }
          end
          td(class: CELL) { badge(agent.state, title: agent.status) }
          td(class: "#{CELL} #{TERM} max-md:hidden") { agent.session }
          td(class: "#{CELL} #{TERM} max-lg:hidden") { agent.harness }
          td(class: "#{CELL} tabular-nums") { agent.spent }
          td(class: "#{CELL} #{TERM} tabular-nums max-sm:hidden") { agent.since }
        end
      end
    end

    # One long-running agent: its state and session, its spend of its budget, up and down (a job:
    # agm up, agm down), the commands a terminal runs (attach, the session's output), its runs
    class Show < Phlex::HTML
      include Parts

      def initialize(result:, agent:, id:, runs:, may_act:)
        @result = result
        @agent = agent
        @id = id
        @runs = runs
        @may_act = may_act
      end

      def view_template
        render Views::Crumbs.new(trail: [["Agents", paths.agents_path], [@id, nil]])
        render Views::PluginFlash.new
        return failure(@result) unless @result&.ok?

        article(class: "agents-agent", data: { id: @agent.agent, state: @agent.state }) do
          heading
          div(class: "mt-4 grid gap-6 lg:grid-cols-[minmax(0,1fr)_20rem]") do
            div(class: "min-w-0") { runs }
            aside(class: "agents-side flex min-w-0 flex-col gap-4 max-lg:order-first", aria_label: "Properties") do
              properties(facts)
              actions
              terminal
            end
          end
        end
      end

      private

      def heading
        header(class: "flex flex-wrap items-center gap-x-3 gap-y-1") do
          h1(class: "m-0 text-lg font-semibold") { @agent.role }
          span(class: "text-sm #{TERM}") { "in #{@agent.space}" }
          badge(@agent.status)
          render RubyUI::Badge.new(variant: :outline, size: :sm, class: "agents-session font-normal") do
            @agent.session.to_s
          end
        end
      end

      def facts
        [["State", -> { badge(@agent.status) }], ["Session", @agent.session], ["Harness", @agent.harness],
         ["Definition", definition], ["Spent (24 h)", @agent.spent], ["Since", (unless @agent.since == "-"
                                                                                  @agent.since
                                                                                end)],
         ["Restarts", @agent.restarts], ["Process", @agent.pid], ["Reason", @agent.reason], ["Updated", @agent.updated]]
      end

      def definition
        ref = @agent.definition
        return unless ref

        -> { a(href: paths.agent_definition_path(ref)) { ref } } if AgmUi::Paths::AGENT.match?(ref)
      end

      # Up and down: a PATCH of the agent with state=, a job (the page refreshed when it ends);
      # shown only to a viewer who may act
      def actions
        unless @may_act
          return p(class: "agents-readonly m-0 text-xs #{TERM}") { "Read only here: up and down are this machine's." }
        end

        div(class: "agents-actions flex gap-2") do
          action("up", "Up", :primary, "Start it (anfsd keeps it running)")
          action("down", "Down", :outline, "Stop it, and keep it stopped")
        end
      end

      def action(state, label, variant, title)
        form(method: "patch", action: paths.agent_path(@agent.agent), class: "agents-#{state}") do
          input(type: "hidden", name: "state", value: state)
          render RubyUI::Button.new(type: :submit, variant:, size: :sm, title:) { label }
        end
      end

      # What a person runs at a terminal: an interactive session is joined there (agm attach:
      # --grant terminal); either one's output followed
      def terminal
        div(class: "agents-terminal flex flex-col gap-3") do
          if @agent.headless?
            p(class: "m-0 text-xs #{TERM}") { "Headless: each batch of events is one turn; no session to join." }
          else
            command(AgmUi.attach_command(@agent), "Join its session at a terminal")
          end
          command(AgmUi.logs_command(@agent), "Follow its output")
        end
      end

      def runs
        section(class: "agents-runs") do
          h2(class: "mb-2 text-sm font-semibold") { "Runs" }
          next failure(@runs) unless @runs&.ok?

          rows = AgmUi.runs_of(@agent, AgmUi.rows(@runs, AgmUi::Run))
          next p(class: "muted m-0 text-sm") { "No run of #{@agent.agent} in the last day." } if rows.empty?

          render RunTable.new(runs: rows)
        end
      end
    end

    # An agent's runs (agm run list, its space and role), the newest first as agm lists them
    class RunTable < Phlex::HTML
      include Parts

      def initialize(runs:)
        @runs = runs
      end

      def view_template
        div(class: Views::ListTable::BOX) do
          render RubyUI::Table.new(class: "agents-run-table table-fixed") do
            render RubyUI::TableHeader.new(class: "bg-muted/40") do
              render RubyUI::TableRow.new(class: "hover:bg-transparent") do
                %w[Run Status Rule Job Spent Age].each { |label| th(class: Views::ListTable::PLAIN_HEAD) { label } }
              end
            end
            render RubyUI::TableBody.new do
              @runs.each do |run|
                tr(class: "agents-run border-b border-border text-sm", data: { id: run.id }) do
                  td(class: "#{CELL} font-mono text-xs") { run.run }
                  td(class: CELL) { badge(run.status) }
                  td(class: "#{CELL} #{TERM}") { run.rule }
                  td(class: "#{CELL} #{TERM}") { run.job }
                  td(class: "#{CELL} tabular-nums") { run.spent }
                  td(class: "#{CELL} #{TERM} tabular-nums") { run.age }
                end
              end
            end
          end
        end
      end
    end

    # The agents the sources define (agm list): valid or not, how each runs
    class Definitions < Phlex::HTML
      include Parts

      FRAME = "agent-definitions-page"

      def initialize(result:, filters:, params: {})
        @result = result
        @filters = filters
        @params = params
      end

      def view_template
        path = paths.agent_definitions_path
        sidebar = Sidebar.new(filters: @filters, id: "definition-filters", path:, frame: FRAME,
                              placeholder: "Search definitions…")
        render ListFrame.new(result: @result, filters: @filters, frame: FRAME, sidebar:, noun: "definitions",
                             title: "Definitions",
                             tabs: Views::PageTabs.new(tabs: [["Agents", paths.agents_path], ["Definitions", path]],
                                                       current: path),
                             table: ->(filters, side) { DefinitionTable.new(filters:, sidebar: side, params: @params) })
      end
    end

    class DefinitionTable < Table
      COLUMNS = [
        Column.new(key: "agent", label: "Agent", width: "w-56"),
        Column.new(key: "status", label: "Status", width: "w-24"),
        Column.new(key: "harness", label: "Harness", width: "w-28 max-md:hidden"),
        Column.new(key: "run", label: "Runs", sort: false, width: "w-24 max-md:hidden"),
        Column.new(key: "budget", label: "Budget (24 h)", sort: false, width: "w-28 max-lg:hidden"),
        Column.new(key: "description", label: "Description", sort: false)
      ].freeze

      def initialize(**) = super(columns: COLUMNS, name: "definitions", noun: "definitions", **)

      private

      def none_text
        @filters.any? ? "No definition matches. " : "No source defines an agent (agents/<name>/agent.yml). "
      end

      def row(definition)
        href = paths.agent_definition_path(definition.agent)
        tr(class: "definitions-row #{ROW}", data: { id: definition.agent, keys_row: "", href: }) do
          td(class: CELL) { a(href:, class: "font-medium") { definition.agent } }
          td(class: CELL) { badge(definition.status) }
          td(class: "#{CELL} #{TERM} max-md:hidden") { definition.harness }
          td(class: "#{CELL} #{TERM} max-md:hidden") { definition.run }
          td(class: "#{CELL} tabular-nums max-lg:hidden") { definition.budget_usd ? "$#{definition.budget_usd}" : "" }
          td(class: "#{CELL} #{TERM}") { definition.error || definition.description }
        end
      end
    end

    # One definition (agm show): what it is, what it gets, the spaces that run it, its findings
    class Definition < Phlex::HTML
      include Parts

      # resident: the ids of the long-running agents (agm status), the ones with a page
      def initialize(result:, ref:, resident: [])
        @result = result
        @ref = ref
        @resident = resident
      end

      def view_template
        render Views::Crumbs.new(trail: [["Agents", paths.agents_path], ["Definitions", paths.agent_definitions_path],
                                         [@ref, nil]])
        return failure(@result) unless @result&.ok?

        detail = AgmUi.detail(@result)
        article(class: "agents-definition", data: { id: detail["agent"] }) do
          header(class: "flex flex-wrap items-center gap-x-3 gap-y-1") do
            h1(class: "m-0 text-lg font-semibold") { detail["agent"].to_s }
            badge(detail["status"])
          end
          p(class: "mt-1 text-sm #{TERM}") { detail["description"].to_s }
          div(class: "mt-4 grid gap-6 lg:grid-cols-2") do
            properties(facts(detail))
            div(class: "flex min-w-0 flex-col gap-4") do
              list("Run in", Array(detail["spaces"])) { |id| space_agent(id) }
              list("Findings", Array(detail["findings"])) { plain it.to_s }
            end
          end
        end
      end

      private

      def facts(detail)
        [["Source", detail["source"]], ["Role", detail["role"]], ["Harness", detail["harness"]],
         ["Model", detail["model"]], ["Runs", detail["run"]], ["Where", detail["where"]],
         ["Toolkit", detail["toolkit"]], ["Budget (24 h)", detail["budget_usd"] && "$#{detail["budget_usd"]}"],
         ["Skills", Array(detail["skills"]).join(", ")], ["MCP servers", Array(detail["mcp"]).join(", ")],
         ["Wakes on", Array(detail["wake"]).join(", ")], ["Tools", Array(detail["tools"]).join(", ")],
         ["Instructions", detail["instructions"]], ["Path", detail["path"]]]
      end

      def space_agent(id) = @resident.include?(id) ? a(href: paths.agent_path(id)) { id } : plain(id)

      def list(title, values)
        return if values.empty?

        section(class: "agents-#{title.downcase.tr(" ", "-")}") do
          h2(class: "mb-1 text-sm font-semibold") { title }
          ul(class: "m-0 list-none p-0 text-sm") { values.each { |value| li { yield value } } }
        end
      end
    end

    # A space's long-running agents, on its page (anfs/ui's space_section): each one's state and
    # spend, a link to it and to the space's list
    class SpaceSection < Phlex::HTML
      include Parts

      def initialize(space:, agents:)
        @space = space
        @agents = agents
      end

      def view_template
        div(class: "agents-space flex min-w-0 flex-col gap-2 text-sm") do
          ul(class: "m-0 flex list-none flex-col gap-1 p-0") do
            @agents.each do |agent|
              li(class: "agents-space-row flex flex-wrap items-center gap-2") do
                a(href: paths.agent_path(agent.agent), class: "font-medium") { agent.role }
                badge(agent.state, title: agent.status)
                span(class: "text-xs #{TERM}") { "#{agent.session}, #{agent.spent}" }
              end
            end
          end
          a(href: paths.agents_path(space: @space), class: "text-xs") { "Every agent of #{@space}" }
        end
      end
    end
  end
end
