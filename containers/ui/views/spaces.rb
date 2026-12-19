# frozen_string_literal: true

require "uri"
require "yaml"
# Its model is Anfs::SpaceFilters, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/space_filters"
# Its page, sidebar and table are the shared ones; a space's skill is a skill's page
require_relative "list_page"
require_relative "row_action"
require_relative "skills"

module Views
  # Spaces (anfs-iaonu): wsm's spaces (`wsm list`, the kind's rows, with the coordinator's lease)
  # as the shared list page (Views::ListPage): the header (the title, the count, Clear; Filters on
  # a phone), the filters beside the list (Anfs::SpaceFilters: the words, the status, the source,
  # what the note says, the coordinator), each pane scrolling on its own, the filters folding away.
  # A row opens the space's page (/spaces/<space>: Views::SpacePage); its action (Install,
  # Remove) is the kind's (Views::RowAction). The header, the sidebar and the table are one Turbo
  # frame; the event stream refreshes the page (a morph) when wsm's list or a command run from
  # here changes.
  class Spaces < Phlex::HTML
    register_element :turbo_frame

    PATH = "/spaces"
    FRAME = "spaces-page"
    KIND = Anfs::SpaceFilters::KIND

    # snapshot: the store's (nil until the list is first read); jobs: the latest job per subject,
    # nil for a viewer who may not act; query: the page's query string
    def initialize(snapshot:, jobs: nil, query: "")
      @snapshot = snapshot
      @jobs = jobs
      @query = query.to_s
    end

    def view_template
      section(id: "spaces", class: "panel") do
        turbo_frame(id: FRAME, target: "_top") do
          next loading if @snapshot.nil?
          next failure(@snapshot.result) unless @snapshot.result.ok?

          filters = Anfs::SpaceFilters.parse(@query, @snapshot.result.rows)
          sidebar = SpaceSidebar.new(filters:)
          render ListPage.new(filters:, sidebar:, title: "Spaces", noun: "spaces", name: "spaces") do
            render SpaceTable.new(filters:, sidebar:, params: Rack::Utils.parse_query(@query), jobs: @jobs)
          end
        end
      end
    end

    private

    def head = header(class: "page-head spaces-head") { h1 { "Spaces" } }

    def loading
      head
      render Loading.new(lines: 6, height: "h-4")
    end

    def failure(result)
      head
      render SkillFailure.new(result:, command: KIND.command)
    end
  end

  # Spaces' filters, beside the list: the search, then a facet each
  class SpaceSidebar < FilterSidebar
    ID = "space-filters"

    def initialize(filters:) = super(filters:, id: ID, path: Spaces::PATH, frame: Spaces::FRAME)

    private

    def hidden_fields
      not_fields
      order_fields
    end

    def sections
      search(value: filters.query, placeholder: "Search spaces…", label: "Search the spaces (id, directory, note)")
      facet_list(Anfs::SpaceFilters["status"])
      facet_list(Anfs::SpaceFilters["source"], find: "Find a source…", find_over: 8)
      facet_list(Anfs::SpaceFilters["note"])
      facet_list(Anfs::SpaceFilters["coordinator"])
    end
  end

  # The spaces as a table: the id (the row's link to its page) over its directory, the source,
  # the coordinator, the note, the status; the action when the viewer may act. Status and Note
  # have the kind's help (what each value means and what to do).
  class SpaceTable < ListTable
    CELL = "px-3 py-1.5 align-middle max-sm:p-0"
    ROW = "relative border-b border-border hover:bg-muted/40 max-sm:flex max-sm:flex-wrap max-sm:items-center " \
          "max-sm:gap-x-2 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
    VALUE = "rounded-sm hover:underline sm:relative sm:z-10"
    COLUMNS = [Column.new(key: "space", label: "Space"),
               Column.new(key: "source", label: "Source", width: "w-28"),
               Column.new(key: "coordinator", label: "Coordinator", width: "w-56"),
               Column.new(key: "note", label: "Note", width: "w-52"),
               Column.new(key: "status", label: "Status", width: "w-32")].freeze
    ACTION = Column.new(key: "action", label: "", sort: false, width: "w-28")
    HELP = { "status" => "Status", "note" => "Note" }.freeze

    def self.help_id(header) = "help-spaces-#{header.downcase}"

    # jobs: the latest job per subject (the action column), nil for a viewer who may not act
    def initialize(filters:, sidebar:, params:, jobs: nil)
      @jobs = jobs
      super(filters:, sidebar:, params:, columns: @jobs ? [*COLUMNS, ACTION] : COLUMNS, name: "spaces",
            noun: "spaces")
    end

    private

    def kind = Spaces::KIND

    # The headers, Status's and Note's with their help
    def headers
      columns.each do |column|
        next th(class: "#{PLAIN_HEAD} #{column.width}".strip) { column.label } unless column.sort

        help = (self.class.help_id(HELP[column.key]) if HELP.key?(column.key))
        render SortHead.new(sort: @filters.sort, key: column.key, href: @filters.sorted(@path, column.key),
                            link: @link, help:, class: "px-3 text-xs #{column.width}".strip)
      end
    end

    # The help popovers, outside the table
    def after(_pager)
      render Help.new(id: self.class.help_id("Status"), title: "Spaces: Status", terms: kind.meanings, badges: true)
      kind.help.each do |header, terms|
        render Help.new(id: self.class.help_id(header), title: "Spaces: #{header}", terms:)
      end
    end

    def row(space)
      status = Anfs::SpaceFilters.status(space)
      tr(class: "space-row #{ROW}", data: { space: space["space"] }) do
        td(class: "#{CELL} min-w-0 max-sm:order-1 max-sm:basis-full") { name(space) }
        td(class: "#{CELL} truncate text-xs max-sm:order-3") do
          filter_link("source", Anfs::SpaceFilters.source(space))
        end
        td(class: "#{CELL} truncate text-xs max-sm:order-4") { coordinator(space) }
        td(class: "#{CELL} text-xs max-sm:order-5 max-sm:basis-full") { note(space) }
        td(class: "#{CELL} max-sm:order-2") { filter_link("status", status) { render Badge.new(status) } }
        td(class: "#{CELL} text-right max-sm:order-6 max-sm:ml-auto") { action(space) } if @jobs
      end
    end

    # The id, the row's link to the space's page (the whole row), its directory under it; why the
    # last attempt on it failed
    def name(space)
      href = context[:app]&.space_path(space["space"], back:) || "#{Spaces::PATH}/#{space["space"]}"
      a(href:, data: { turbo_frame: "_top" }, title: space["space"],
        class: "block min-w-0 truncate font-medium hover:no-underline after:absolute after:inset-0") { space["space"] }
      dir = space["dir"].to_s
      span(class: "block truncate text-xs text-muted-foreground") { SpacePage.home(dir) } unless dir.empty?
      render RowAction::Reason.new(job: @jobs[subject(space)]) if @jobs && subject(space)
    end

    def coordinator(space)
      holder = space["holder"].to_s
      return span(class: "muted") { "–" } if holder.empty?

      span(title: holder) { holder }
    end

    def note(space)
      text = space["note"].to_s
      return span(class: "muted") { "–" } if text.empty?

      span(class: "[overflow-wrap:anywhere]") { text }
    end

    def subject(space) = kind.action[space]&.last

    def action(space)
      verb, subject = kind.action[space]
      return unless verb

      div(class: "relative z-10 inline-flex items-center gap-2") do
        render RowAction.new(kind:, verb:, subject:, job: @jobs[subject], back: back.to_s.split("?", 2)[1])
      end
    end

    # A value as a link to only it (the other filters kept); none: a dash
    def filter_link(key, value, &block)
      return span(class: "muted") { "–" } if value.to_s.empty?

      a(href: @filters.only(@path, key, value.to_s), data: @link, class: VALUE, title: "Only #{key} #{value}") do
        block ? yield : plain(value.to_s)
      end
    end

    # This list as it is (its filters, order and page), for the space page's way back
    # (Anfs::Back); nil for the plain list
    def back
      return @back if defined?(@back)

      pairs = @filters.pairs
      page = @params["page"].to_s
      pairs += [["page", page]] if page.match?(/\A\d+\z/) && page != "1"
      @back = pairs.empty? ? nil : "#{Spaces::PATH}?#{URI.encode_www_form(pairs)}"
    end
  end

  # One space (/spaces/<space>; anfs-iaonu), over `wsm show <space> --json`: the way back
  # (Views::Crumbs over trail), its id, status and action, its properties (the directory, the
  # note, the id, the coordinator, what it works with), then its space.yml (rendered: each key
  # with its value, a list of records as a table; and as written), beside its skills and its
  # repositories, each a list that scrolls on its own. A skill opens its page under the space
  # (/spaces/<space>/skills/<name>: Views::SkillPage).
  #
  #   render Views::SpacePage.new(trail: [["Spaces", "/spaces"], ["lgat/spikes", nil]], space: result.rows)
  #
  # space: `wsm show`'s object (core AGENTS.md's keys table); row: the list's row (its coordinator,
  # holder); error: an Anfs::Result that failed, shown in place of the space; action: a component
  # beside the status (Views::RowAction); back: the list's view, which a skill's page goes back to.
  class SpacePage < Phlex::HTML
    FACT = "text-muted-foreground"

    def self.home(text) = text.to_s.sub(%r{\A#{Regexp.escape(Dir.home)}(?=/|\z)}o, "~")

    def initialize(trail:, space: nil, row: nil, error: nil, action: nil, back: nil) # rubocop:disable Metrics/ParameterLists
      @trail = trail
      @space = space.to_h
      @row = row.to_h
      @error = error
      @action = action
      @back = back
    end

    def view_template
      section(id: "space", class: "panel") do
        render Crumbs.new(trail: @trail)
        next render(SkillFailure.new(result: @error, command: "wsm show")) if @error

        heading
        div(class: "space-body mt-4 grid max-w-7xl gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,30rem)]") do
          div(class: "min-w-0") do
            properties
            configuration
          end
          render SpaceLists.new(space: @space, back: @back)
        end
      end
    end

    private

    def id = @space["space"].to_s

    def status = @space["status"] || Spaces::KIND.unset

    def heading
      header(class: "page-head space-head block") do
        div(class: "flex flex-wrap items-center gap-3") do
          h1(class: "m-0 text-xl font-semibold [overflow-wrap:anywhere]") { id }
          render Badge.new(status.to_s)
          render @action if @action
        end
        dir = @space["dir"].to_s
        unless dir.empty?
          code(class: "mt-1 block text-xs text-muted-foreground [overflow-wrap:anywhere]") { self.class.home(dir) }
        end
      end
    end

    def properties
      dl(class: "space-facts m-0 mb-6 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm") do
        fact("Note", @space["note"])
        fact("Id", @space["id"]) { code(class: "text-xs") { @space["id"].to_s } }
        fact("Coordinator", @row["holder"])
        fact("Policy", @space["coordinator"])
        list("Containers", @space["containers"])
        list("Machines", @space["machines"])
        files
      end
    end

    def fact(term, value, &block)
      return if value.to_s.empty?

      dt(class: FACT) { term }
      dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { block ? yield : plain(value.to_s) }
    end

    def list(term, values)
      values = Array(values).map(&:to_s).reject(&:empty?)
      fact(term, values.join(", ")) unless values.empty?
    end

    # Its files and links out of the tree that are not as they should be (all well: how many)
    def files
      entries = Array(@space["files"]).map { [it["file"], it["status"]] } +
                Array(@space["links"]).map { [it["dest"], it["status"]] }
      return if entries.empty?

      wrong = entries.reject { |_, state| state == "ok" }
      fact("Files", entries.size) do
        next plain("#{entries.size} in place") if wrong.empty?

        ul(class: "space-files m-0 flex list-none flex-col gap-1 p-0") do
          wrong.each do |path, state|
            li(class: "flex min-w-0 flex-wrap items-center gap-x-2") do
              code(class: "text-xs [overflow-wrap:anywhere]") { self.class.home(path) }
              render Badge.new(state.to_s, tone: state == "leftover" ? :warn : nil)
            end
          end
        end
      end
    end

    # space.yml: rendered (Views::SpaceConfig), and as written
    def configuration
      text = @space["space_yml"].to_s
      section(class: "space-config min-w-0", aria_label: "space.yml") do
        h2(class: "m-0 mb-2 text-base font-semibold") { "Configuration" }
        next p(class: "muted") { "No space.yml in the source." } if text.strip.empty?

        render SpaceConfig.new(text)
        details(class: "space-yml mt-4") do
          summary(class: "cursor-pointer text-sm text-muted-foreground") { "space.yml as written" }
          pre(class: "mt-2 overflow-x-auto rounded-md bg-muted/40 p-3 text-xs") { code { text } }
        end
      end
    end
  end

  # A space's skills and repositories (wsm show's skills and repos), each a list in a box that
  # scrolls by itself, its count in its heading. A skill opens its page under the space; a whole
  # remote repository's (*) has none.
  class SpaceLists < Phlex::HTML
    SCROLL = "overflow-auto overscroll-contain max-h-[45vh] lg:max-h-[min(32rem,60vh)]"
    BOX = "rounded-lg border border-border bg-background shadow-xs"

    def initialize(space:, back: nil)
      @space = space
      @back = back
    end

    def view_template
      div(class: "flex min-w-0 flex-col gap-6") do
        skills
        repos
      end
    end

    private

    def id = @space["space"].to_s

    def skills
      rows = Array(@space["skills"])
      pane("Skills", rows, "space-skills", "No skills declared.") do
        rows.each do |skill|
          li(class: "space-skill flex min-w-0 items-center gap-3 px-3 py-2", data: { skill: skill["skill"] }) do
            div(class: "min-w-0 flex-1") do
              skill_name(skill)
              span(class: "block truncate text-xs text-muted-foreground", title: skill["repo"]) { skill["repo"].to_s }
            end
            render Badge.new(skill["status"].to_s.empty? ? "not installed" : skill["status"])
          end
        end
      end
    end

    # A skill's page, but for a whole remote repository (*): nothing to show of it alone
    def skill_name(skill)
      name = skill["name"].to_s
      return span(class: "block truncate font-medium") { name == "*" ? "every skill of the repository" : name } if
        name == "*" || name.empty?

      href = context[:app]&.space_skill_path(id, name, back: @back) || "#{Spaces::PATH}/#{id}/skills/#{name}"
      a(href:, class: "block truncate font-medium", title: skill["skill"]) { name }
    end

    def repos
      rows = Array(@space["repos"])
      pane("Repositories", rows, "space-repos", "No repositories declared.") do
        rows.each do |repo|
          li(class: "space-repo flex min-w-0 items-center gap-3 px-3 py-2", data: { repository: repo["repository"] }) do
            div(class: "min-w-0 flex-1") do
              span(class: "block truncate font-medium", title: SpacePage.home(repo["dir"])) { repo["path"].to_s }
              span(class: "block truncate text-xs text-muted-foreground", title: repo["url"]) { repo["url"].to_s }
            end
            ahead = repo["ahead"].to_s
            span(class: "text-xs text-muted-foreground", title: "Commits ahead of its upstream") { "↑#{ahead}" } if
              ahead.match?(/\A[1-9]\d*\z/)
            render Badge.new(repo["status"].to_s)
          end
        end
      end
    end

    # A list in a box of its own that scrolls by itself, its count in its heading
    def pane(title, rows, name, none, &)
      section(class: "#{name} min-w-0", aria_label: title) do
        h2(class: "m-0 mb-2 flex items-baseline gap-2 text-base font-semibold") do
          plain title
          span(class: "text-sm font-normal text-muted-foreground") { rows.size.to_s }
        end
        next p(class: "muted m-0 text-sm") { none } if rows.empty?

        div(class: "#{name}-scroll #{BOX} #{SCROLL}", tabindex: 0, aria_label: "#{title} list") do
          ul(class: "m-0 list-none divide-y divide-border p-0 text-sm", &)
        end
      end
    end
  end

  # A space.yml as a person reads it: each key with its value; a list of strings a line of them; a
  # list of records (repositories:, skills:) a table, a column per key; a record its keys again.
  # Text that is not a mapping (or not YAML) says so; the raw text is SpacePage's. Its documents are
  # one, as wsm reads them.
  class SpaceConfig < Phlex::HTML
    TERM = "text-muted-foreground font-mono text-xs pt-0.5"

    def initialize(text)
      @text = text.to_s
    end

    def view_template
      data = parse
      return mapping(data, "space-config-keys") if data.is_a?(Hash)

      p(class: "muted text-sm") { "space.yml is not a mapping of keys: see it as written." }
    end

    private

    # Every document of it, merged (wsm reads a space.yml of two, an id: above a ---, as one)
    def parse
      docs = YAML.safe_load_stream(@text, permitted_classes: [Date, Time], aliases: false).compact
      docs.all?(Hash) && docs.any? ? docs.reduce(:merge) : docs.first
    rescue Psych::Exception
      nil
    end

    def mapping(hash, name = nil)
      dl(class: "#{name} m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm".strip) do
        hash.each do |key, value|
          dt(class: TERM) { key.to_s }
          dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") { value(value) }
        end
      end
    end

    def value(value)
      case value
      when Hash then value.empty? ? none("{}") : mapping(value)
      when Array then array(value)
      when nil then none("none")
      else plain value.to_s
      end
    end

    def none(text) = span(class: "muted") { text }

    def array(list)
      return none("[]") if list.empty?
      return plain(list.join(", ")) if list.none? { it.is_a?(Hash) || it.is_a?(Array) }
      return records(list) if list.all? { record?(it) }

      ul(class: "space-config-items m-0 list-none divide-y divide-border rounded-md border border-border p-0") do
        list.each { |item| li(class: "px-2 py-1") { item(item) } }
      end
    end

    # One item of a mixed list: a record on one line, its keys before their values; else its value
    def item(item)
      return value(item) unless record?(item)

      div(class: "flex flex-wrap gap-x-4 gap-y-0.5") do
        item.each do |key, value|
          span(class: "min-w-0") do
            span(class: "#{TERM} mr-1.5") { key.to_s }
            cell(value)
          end
        end
      end
    end

    # A Hash of plain values (a list of plain values counts: skills: [a, b])
    def record?(item)
      item.is_a?(Hash) && item.values.all? { !it.is_a?(Hash) && (!it.is_a?(Array) || it.none?(Enumerable)) }
    end

    def records(list)
      keys = list.flat_map(&:keys).uniq
      div(class: "space-config-table overflow-x-auto rounded-md border border-border") do
        table(class: "w-full text-xs") do
          thead(class: "bg-muted/40") do
            tr { keys.each { |key| th(class: "px-2 py-1 text-left font-medium text-muted-foreground") { key.to_s } } }
          end
          tbody do
            list.each do |item|
              tr(class: "border-t border-border") do
                keys.each { |key| td(class: "px-2 py-1 align-top [overflow-wrap:anywhere]") { cell(item[key]) } }
              end
            end
          end
        end
      end
    end

    def cell(value)
      return none("–") if value.nil? || (value.respond_to?(:empty?) && value.empty?)

      plain(value.is_a?(Array) ? value.join(", ") : value.to_s)
    end
  end
end
