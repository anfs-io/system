# frozen_string_literal: true

require "uri"
require "yaml"
# Its model is Anfs::SkillFilters, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/skill_filters"
# Its page, sidebar and table are the shared ones

module Views
  # Skills (anfs-ewljy): psm's recorded skills (`psm list`, the kind's rows) as the shared list
  # page (Views::ListPage): the header (the title, the count, Clear; Filters on a phone), the
  # filters beside the list (Anfs::SkillFilters: the words, the status, the source, how, who
  # asked), each pane scrolling on its own, the filters folding away. A row opens the skill's page
  # (/skills/<address>: Views::SkillPage); its action (Kind#action: Install, for a skill not in
  # place) is the kind's (Views::RowAction). The header, the sidebar and the table are one Turbo
  # frame: a filter, a sort or a page reloads it and advances the address; the page updates
  # refresh the page (a morph) when psm's list or a command run from here changes.
  class Skills < Phlex::HTML
    register_element :turbo_frame

    PATH = "#{Anfs::ADMIN}/skills".freeze
    FRAME = "skills-page"
    KIND = Anfs::SkillFilters::KIND

    # snapshot: the store's (nil until the list is first read); jobs: the latest job per subject,
    # nil for a viewer who may not act; query: the page's query string
    def initialize(snapshot:, jobs: nil, query: "")
      @snapshot = snapshot
      @jobs = jobs
      @query = query.to_s
    end

    def view_template
      section(id: "skills", class: "panel") do
        turbo_frame(id: FRAME, target: "_top") do
          next loading if @snapshot.nil?
          next failure(@snapshot.result) unless @snapshot.result.ok?

          filters = Anfs::SkillFilters.parse(@query, @snapshot.result.rows)
          sidebar = SkillSidebar.new(filters:)
          render ListPage.new(filters:, sidebar:, title: "Skills", noun: "skills", name: "skills") do
            render SkillTable.new(filters:, sidebar:, params: Rack::Utils.parse_query(@query), jobs: @jobs)
          end
        end
      end
    end

    private

    def head = header(class: "page-head skills-head") { h1 { "Skills" } }

    def loading
      head
      render Loading.new(lines: 6, height: "h-4")
    end

    def failure(result)
      head
      render SkillFailure.new(result:, command: KIND.command)
    end
  end

  # Why a psm read failed (the list, or one skill), and what to do: ruby_ui's Alert
  class SkillFailure < Phlex::HTML
    def initialize(result:, command:)
      @result = result
      @command = command
    end

    def view_template
      terminal = @result.needs_terminal?
      render RubyUI::Alert.new(variant: terminal ? :warning : :destructive, class: "failure max-w-3xl") do
        render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { title(terminal) }
        render RubyUI::AlertDescription.new(class: "text-sm") do
          pre(class: "m-0 whitespace-pre-wrap") { terminal ? Array(@result.command).join(" ") : @result.error }
          p(class: "muted m-0 mt-1") { @result.error } if terminal
        end
      end
    end

    private

    def title(terminal)
      return "Run this in a terminal:" if terminal

      "#{@command} failed#{" (exit #{@result.exit_code})" if @result.exit_code}"
    end
  end

  # Skills' filters, beside the list: the search, then a facet each
  class SkillSidebar < FilterSidebar
    ID = "skill-filters"

    def initialize(filters:) = super(filters:, id: ID, path: Skills::PATH, frame: Skills::FRAME)

    private

    def hidden_fields
      not_fields
      order_fields
    end

    def sections
      search(value: filters.query, placeholder: "Search skills…", label: "Search the skills (name, address, path)")
      facet_list(Anfs::SkillFilters["status"])
      facet_list(Anfs::SkillFilters["source"], find: "Find a source…", find_over: 8)
      facet_list(Anfs::SkillFilters["how"])
      facet_list(Anfs::SkillFilters["by"], find: "Find who asked…", find_over: 8)
    end
  end

  # The skills as a table: the name (the row's link to its page) over its address, the source (a
  # linked skill's: its organisation's skills, /<org>/skills, when the ui has it), how, who asked,
  # the status; the action when the viewer may act
  class SkillTable < ListTable
    CELL = "px-3 py-1.5 align-middle max-sm:p-0"
    ROW = "relative border-b border-border hover:bg-muted/40 max-sm:flex max-sm:flex-wrap max-sm:items-center " \
          "max-sm:gap-x-2 max-sm:gap-y-0.5 max-sm:px-3 max-sm:py-2"
    VALUE = "rounded-sm hover:underline sm:relative sm:z-10"
    COLUMNS = [Column.new(key: "skill", label: "Skill"),
               Column.new(key: "source", label: "Source", width: "w-32"),
               Column.new(key: "how", label: "How", width: "w-20"),
               Column.new(key: "by", label: "Asked for by", width: "w-56"),
               Column.new(key: "status", label: "Status", width: "w-28")].freeze
    ACTION = Column.new(key: "action", label: "", sort: false, width: "w-28")

    # jobs: the latest job per subject (the action column), nil for a viewer who may not act
    def initialize(filters:, sidebar:, params:, jobs: nil)
      @jobs = jobs
      super(filters:, sidebar:, params:, columns: @jobs ? [*COLUMNS, ACTION] : COLUMNS, name: "skills",
            noun: "skills")
    end

    private

    def kind = Skills::KIND

    def row(skill)
      status = Anfs::SkillFilters.status(skill)
      tr(class: "skill-row #{ROW}", data: { skill: skill.skill }) do
        td(class: "#{CELL} min-w-0 max-sm:order-1 max-sm:basis-full") { name(skill) }
        td(class: "#{CELL} truncate text-xs max-sm:order-3") do
          source(skill)
        end
        td(class: "#{CELL} text-xs max-sm:order-4") { filter_link("how", skill.how) }
        td(class: "#{CELL} truncate text-xs max-sm:order-5") { claims(skill) }
        td(class: "#{CELL} max-sm:order-2") { filter_link("status", status) { render Badge.new(status) } }
        td(class: "#{CELL} text-right max-sm:order-6 max-sm:ml-auto") { action(skill) } if @jobs
      end
    end

    # The name, the row's link to the skill's page (the whole row), its address under it; why the
    # last attempt on it failed
    def name(skill)
      href = context[:app]&.skill_path(skill.skill, back:) || "#{Skills::PATH}/#{skill.skill}"
      a(href:, data: { turbo_frame: "_top" }, title: skill.skill,
        class: "block min-w-0 truncate font-medium hover:no-underline after:absolute after:inset-0") do
        skill.name || skill.skill
      end
      span(class: "block truncate text-xs text-muted-foreground") { skill.skill }
      render RowAction::Reason.new(job: @jobs[subject(skill)]) if @jobs && subject(skill)
    end

    def claims(skill)
      list = Anfs::SkillFilters.claims(skill)
      return span(class: "muted") { "–" } if list.empty?

      list.each_with_index do |claim, index|
        plain ", " if index.positive?
        filter_link("by", claim)
      end
    end

    def subject(skill) = kind.action[skill]&.last

    def action(skill)
      component = RowAction.for(kind:, row: skill, jobs: @jobs, back: back.to_s.split("?", 2)[1])
      return unless component

      div(class: "relative z-10 inline-flex items-center gap-2") { render component }
    end

    # A value as a link to only it (the other filters kept); none: a dash
    # A linked skill's organisation: its skills' page (the path, not ?source=: anfs-ucuop); an npx
    # skill's repo, or an organisation the ui has not, only it (a filter of this list)
    def source(skill)
      source = Anfs::SkillFilters.source(skill)
      place = Anfs::Organizations.known(context[:app], source) unless skill.how == "npx"
      return filter_link("source", source) unless place

      a(href: Anfs.place(place, "/skills"), data: { turbo_frame: "_top" }, class: VALUE,
        title: "#{source}'s skills") { source }
    end

    def filter_link(key, value, &block)
      return span(class: "muted") { "–" } if value.to_s.empty?

      a(href: @filters.only(@path, key, value.to_s), data: @link, class: VALUE, title: "Only #{key} #{value}") do
        block ? yield : plain(value.to_s)
      end
    end

    # This list as it is (its filters, order and page), for the skill page's way back (Anfs::Back);
    # nil for the plain list
    def back
      return @back if defined?(@back)

      pairs = @filters.pairs
      page = @params["page"].to_s
      pairs += [["page", page]] if page.match?(/\A\d+\z/) && page != "1"
      @back = pairs.empty? ? nil : "#{Skills::PATH}?#{URI.encode_www_form(pairs)}"
    end
  end

  # One skill (/skills/<address>; anfs-ewljy), a page a space's skill shares (anfs-iaonu:
  # /spaces/<space>/skills/<skill>): the way back (Views::Crumbs over trail), its name, status and
  # address, then its SKILL.md rendered (Views::Markdown; the front matter's description as the
  # lead, its other keys among the properties) beside its properties: the source, how it is
  # installed, who asked, the commit, its directory, and each place it is linked with the link's
  # state. On a phone the properties come first, above the text.
  #
  #   render Views::SkillPage.new(skill: result.rows, trail: [["Skills", "/admin/skills"], ["pmm-images", nil]])
  #
  # skill: `psm show --json`'s object (core AGENTS.md's keys table): skill, status, how, by[], name,
  # path, asked[], ref, links[{path, state}], skill_md; a space's skill gives what it has of the
  # same keys (and space), a key it lacks left out. error: an Anfs::Result that failed, shown in
  # place of the skill. action: a component drawn beside the status (Views::RowAction).
  class SkillPage < Phlex::HTML
    FRONT = /\A---[ \t]*\r?\n(.*?)\r?\n---[ \t]*(?:\r?\n|\z)/m
    FACT = "text-muted-foreground"

    def initialize(trail:, skill: nil, error: nil, command: "psm show", action: nil)
      @trail = trail
      @skill = skill
      @error = error
      @command = command
      @action = action
    end

    def view_template
      section(id: "skill", class: "panel") do
        render Crumbs.new(trail: @trail)
        next render(SkillFailure.new(result: @error, command: @command)) if @error

        front, body = self.class.split(@skill.skill_md)
        heading(front)
        div(class: "skill-body mt-4 grid max-w-6xl gap-6 lg:grid-cols-[minmax(0,1fr)_20rem]") do
          aside(class: "skill-properties min-w-0 lg:order-2", aria_label: "Properties") { properties(front) }
          div(class: "min-w-0 max-w-3xl lg:order-1") { text(body) }
        end
      end
    end

    # A SKILL.md's front matter (a Hash: {} when there is none, or it is not YAML) and the rest
    def self.split(markdown)
      markdown = markdown.to_s
      return [{}, markdown] unless (match = FRONT.match(markdown))

      front = begin
        YAML.safe_load(match[1])
      rescue Psych::Exception
        nil
      end
      [front.is_a?(Hash) ? front.transform_keys(&:to_s) : {}, match.post_match]
    end

    private

    def heading(front)
      header(class: "page-head skill-head block") do
        div(class: "flex flex-wrap items-center gap-3") do
          h1(class: "m-0 text-xl font-semibold") { @skill.name || front["name"] || @skill.skill }
          render Badge.new(@skill.status.to_s) if @skill.status
          render @action if @action
        end
        code(class: "mt-1 block text-xs text-muted-foreground [overflow-wrap:anywhere]") { @skill.skill }
        description = front["description"].to_s
        p(class: "skill-description m-0 mt-2 max-w-3xl text-sm text-balance") { description } unless description.empty?
      end
    end

    def text(body)
      return p(class: "muted skill-none") { "No SKILL.md to show." } if body.strip.empty?

      render Markdown.new(body, class_name: "markdown skill-md")
    end

    def properties(front)
      dl(class: "skill-facts m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm") do
        record
        list("Asked for by", field(:by))
        list("Asked as", Array(field(:asked)) - [@skill.skill])
        fact("Commit") { code(class: "text-xs") { field(:ref).to_s } } if field(:ref)
        fact("Directory") { path(@skill.path) } if @skill.path
        links
        front.except("name", "description").each { |key, value| fact(key) { plain frontmatter(value) } }
      end
    end

    # Where it is from, and how it is installed
    def record
      fact("Space") { plain field(:space).to_s } if field(:space)
      fact("Source") { plain Anfs::SkillFilters.source(@skill).to_s } if @skill.how && !field(:space)
      fact("Repository") { plain field(:repo).to_s } if field(:repo)
      fact("Installed by") { plain @skill.how.to_s } if @skill.how
    end

    # A field of the skill the page has: psm show's and wsm skill show's differ (a space's skill has
    # its space and repo, a machine's its asked, by and ref)
    def field(name) = @skill.respond_to?(name) ? @skill.public_send(name) : nil

    def fact(term, &)
      dt(class: FACT) { term }
      dd(class: "m-0 min-w-0", &)
    end

    def list(term, values)
      values = Array(values).map(&:to_s).reject(&:empty?)
      fact(term) { plain values.join(", ") } unless values.empty?
    end

    # Each place it is linked, and the link's state (ok quietly; anything else in its tone)
    def links
      places = Array(@skill.links)
      return if places.empty?

      fact("Linked in") do
        ul(class: "skill-links m-0 flex list-none flex-col gap-1 p-0") do
          places.each do |place|
            li(class: "flex min-w-0 flex-wrap items-center gap-x-2") do
              path(place.path)
              render Badge.new(place.state.to_s, tone: place.state == "ok" ? :good : :warn)
            end
          end
        end
      end
    end

    def path(value) = code(class: "text-xs [overflow-wrap:anywhere]") { home(value.to_s) }

    def home(text) = text.sub(%r{\A#{Regexp.escape(Dir.home)}(?=/|\z)}o, "~")

    def frontmatter(value) = value.is_a?(Array) ? value.join(", ") : value.to_s
  end
end
