# frozen_string_literal: true

require "yaml"

module Views
  # One space (/<org>/<space path>, Admin's /admin/spaces/<space>; anfs-iaonu, anfs-qen3r,
  # anfs-r569a), over `wsm show <space> --json`: the way
  # back (Views::Crumbs over trail), its id, status and action; then, beside its repositories and
  # skills (each a list that scrolls on its own), its status in plain words with what puts it right
  # (SpaceStatus), its properties, what the plugins add (a section each: a package's view of the
  # space, as its stores and guard), and its space.yml (rendered, and as written, a line each a
  # link's target). A skill opens its page under the space (<space's page>/skills/<name>).
  #
  #   render Views::SpacePage.new(trail: [["Spaces", "/admin/spaces"], ["lgat/spikes", nil]], space: result.rows)
  #
  # space: `wsm show`'s object (core AGENTS.md's keys table); row: the list's row (its coordinator,
  # holder); error: an Anfs::Result that failed, shown in place of the space; action: a component
  # beside the status (Views::RowAction); fix: the Reinstall that puts the status right (RowAction
  # of the kind's fix); repos: the Repositories kind's rows by id and their jobs (each repository's
  # status and action, as the Repositories page offers it); sections: [label, component, error] the
  # plugins add (Anfs::Plugin#space_section); back: the list's view, which a skill's page goes back to.
  class SpacePage < Phlex::HTML
    FACT = "text-muted-foreground"
    H2 = "m-0 mb-2 text-base font-semibold"

    def self.home(text) = text.to_s.sub(%r{\A#{Regexp.escape(Dir.home)}(?=/|\z)}o, "~")

    # What a block of its space.yml names under a key (sections.pcm.containers, sections.pmm.machines):
    # wsm show's sections, by package (string keys from the wire, symbol keys from a test's Hash)
    def self.declared(space, block, key)
      sections = space.sections if space.respond_to?(:sections)
      Array(field(field(sections, block), key)).map(&:to_s).reject(&:empty?)
    end

    # A Hash's value at key, by its string or symbol key; nil when it is not a Hash
    def self.field(hash, key) = (hash[key.to_s] || hash[key.to_sym] if hash.is_a?(Hash))

    # The anchor of line n of the space.yml as written (a link to a line of it)
    def self.line_anchor(line) = "space-yml-L#{line}"

    def initialize(trail:, space: nil, row: nil, error: nil, action: nil, fix: nil, repos: {}, sections: [], # rubocop:disable Metrics/ParameterLists
                   back: nil)
      @trail = trail
      @space = space
      @row = row
      @error = error
      @action = action
      @fix = fix
      @repos = repos
      @sections = sections
      @back = back
    end

    def view_template
      section(id: "space", class: "panel") do
        render Crumbs.new(trail: @trail) unless @trail.empty?
        next render(SkillFailure.new(result: @error, command: "wsm show")) if @error

        heading
        div(class: "space-body mt-4 grid max-w-7xl gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,30rem)]") do
          div(class: "flex min-w-0 flex-col gap-6") do
            render SpaceStatus.new(space: @space, fix: @fix)
            properties
            plugin_sections
            configuration
          end
          render SpaceLists.new(space: @space, back: @back, repos: @repos)
        end
      end
    end

    private

    def id = @space.space.to_s

    def status = @space.status || Spaces::KIND.unset

    def heading
      header(class: "page-head space-head block") do
        div(class: "flex flex-wrap items-center gap-3") do
          h1(class: "m-0 text-xl font-semibold [overflow-wrap:anywhere]") { id }
          render Badge.new(status.to_s)
          render @action if @action
        end
        dir = @space.dir.to_s
        unless dir.empty?
          code(class: "mt-1 block text-xs text-muted-foreground [overflow-wrap:anywhere]") { self.class.home(dir) }
        end
      end
    end

    def properties
      dl(class: "space-facts m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2 text-sm") do
        fact("Id", @space.id) { code(class: "text-xs") { @space.id.to_s } }
        fact("Coordinator", @row&.holder)
        list("Containers", self.class.declared(@space, :pcm, :containers))
        list("Machines", self.class.declared(@space, :pmm, :machines))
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
  end

  # A space's page's parts beyond its facts: its files, the plugins' sections, its space.yml
  class SpacePage
    private

    # Its files and links out of the tree that are not as they should be (all well: how many)
    def files
      entries = Array(@space.files).map { [it.file, it.status] } +
                Array(@space.links).map { [it.dest, it.status] }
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

    # What the plugins add to a space's page, each a section of its own (a failed one says so)
    def plugin_sections
      @sections.each do |label, component, error|
        next unless component || error

        section(class: "space-plugin min-w-0", aria_label: label, data: { plugin_section: label.downcase }) do
          h2(class: H2) { label }
          next render(component) if component

          p(class: "muted m-0 text-sm") { "Could not be shown: #{error}" }
        end
      end
    end

    # space.yml: rendered (Views::SpaceConfig), and as written, each line a target
    def configuration
      text = @space.space_yml.to_s
      section(class: "space-config min-w-0", aria_label: "space.yml") do
        h2(class: H2) { "Configuration" }
        next p(class: "muted") { "No space.yml in the source." } if text.strip.empty?

        render SpaceConfig.new(text)
        details(class: "space-yml mt-4", id: "space-yml") do
          summary(class: "cursor-pointer text-sm text-muted-foreground") { "space.yml as written" }
          pre(class: "mt-2 overflow-x-auto rounded-md bg-muted/40 py-3 text-xs") do
            code(class: "block min-w-max") do
              text.each_line.with_index(1) do |line, n|
                span(id: self.class.line_anchor(n),
                     class: "block scroll-mt-24 px-3 target:bg-warning/25 target:outline target:outline-1 " \
                            "target:outline-warning") do
                  span(class: "mr-3 inline-block w-6 select-none text-right text-muted-foreground/70") { n.to_s }
                  plain line.chomp
                end
              end
            end
          end
        end
      end
    end
  end

  # What the reasons Note has no word for mean (SpaceStatus::PARTS)
  REASON_HELP = {
    "N repos missing" => "Repositories space.yml declares that are not in the space: a clone not made, or a " \
                         "source's link: wsm install <space> clones and links them.",
    "N skill links missing" => "Skills space.yml declares whose links are not where the harnesses read them: " \
                               "wsm install <space>."
  }.freeze

  # A space's status in plain words, by its state (wsm show's state, wsm ls's STATE): one row per
  # reason its NEXT gives (wsm show's reason: "1 missing, 1 leftover, coordinator setup changed; no
  # id"; an invalid space's, its first error), each with what it means, the command that puts it
  # right in a terminal, and the button that runs it here (the kind's fix, Reinstall: wsm install,
  # through the toolkit API, confirmed first) on the first row it puts right. The coordinator's row
  # says what changed: what install recorded against what space.yml asks now (wsm show's recorded).
  class SpaceStatus < Phlex::HTML
    Problem = Data.define(:title, :detail, :command, :fixes, :changes)
    NOTE_HELP = -> { Spaces::KIND.help.fetch("Note") }
    # What a reason is: [pattern, title, help key (Note's, else REASON_HELP's), command (its id in
    # %s), wsm install fixes it]
    PARTS = [
      [/\A(\d+) missing\z/, "%d link(s) or copies missing", "N missing", "wsm install %s", true],
      [/\A(\d+) wrong\z/, "%d link(s) pointing somewhere else", "N wrong", "wsm install %s", true],
      [/\A(\d+) in the way\z/, "%d file(s) in the way of a link", "N in the way", "wsm install -f %s", false],
      [/\A(\d+) leftovers?\z/, "%d leftover link(s) into the source", "N leftover(s)", "wsm install %s", true],
      [/\A(\d+) repos? missing\z/, "%d repo(s) not cloned or not linked", "N repos missing", "wsm install %s", true],
      [/\A(\d+) skill links? missing\z/, "%d skill link(s) missing", "N skill links missing", "wsm install %s", true],
      [/\Ano id\z/, "No id in space.yml", "no id", "wsm id --new %s", false],
      [/\Ainvalid id\z/, "Its id is not a valid id", "invalid id", nil, false],
      [/\Aduplicate id/, "Another space has the same id", "duplicate id (also <space>)", nil, false]
    ].freeze

    def initialize(space:, fix: nil)
      @space = space
      @fix = fix
    end

    def view_template
      section(class: "space-status min-w-0", aria_label: "Status") do
        h2(class: SpacePage::H2) { "Status" }
        rows = problems
        next good if rows.empty?

        ul(class: "m-0 flex list-none flex-col gap-2 p-0") do
          fixed = false
          rows.each do |problem|
            button = @fix if problem.fixes && !fixed
            fixed ||= !button.nil?
            row(problem, button)
          end
        end
      end
    end

    private

    def id = @space.space.to_s
    def status = (@space.status || Spaces::KIND.unset).to_s

    def good
      p(class: "m-0 text-sm text-muted-foreground") { Spaces::KIND.meanings.fetch(status, status) }
    end

    def row(problem, button)
      li(class: "space-problem rounded-lg border border-warning/40 bg-warning/10 px-3 py-2 text-sm") do
        div(class: "flex flex-wrap items-start justify-between gap-x-3 gap-y-2") do
          div(class: "min-w-0 flex-1") do
            p(class: "m-0 font-medium") { problem.title }
            p(class: "m-0 mt-0.5 text-muted-foreground") { problem.detail } if problem.detail
          end
          render button if button
        end
        changes(problem.changes) if problem.changes&.any?
        terminal(problem.command) if problem.command
      end
    end

    # What install recorded against what space.yml asks now, for each that differs
    def changes(list)
      dl(class: "space-changes m-0 mt-2 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-3 gap-y-1 text-xs") do
        list.each do |entry|
          dt(class: "font-mono text-muted-foreground") { "#{entry.what}:" }
          dd(class: "m-0 min-w-0 [overflow-wrap:anywhere]") do
            plain "recorded at install "
            code { recorded(entry, "recorded") }
            plain ", space.yml now "
            code { recorded(entry, "wanted") }
          end
        end
      end
    end

    def recorded(entry, key)
      value = entry.public_send(key).to_s
      return value unless value.empty?

      entry.what == "anfs" ? "unset (the machine's WSM_ANFS)" : "nothing"
    end

    def terminal(command)
      p(class: "m-0 mt-2 text-xs text-muted-foreground") do
        plain "In a terminal: "
        code(class: "rounded-sm bg-muted px-1 py-0.5 text-foreground [overflow-wrap:anywhere]") { command }
      end
    end

    # Each reason as a problem, by the state; an invalid space's reason is its first error
    def problems
      case @space.state.to_s
      when "invalid"
        [Problem.new(title: "space.yml is refused", detail: @space.reason.to_s, command: "wsm validate #{id}",
                     fixes: false, changes: nil)]
      when "incomplete", "stale" then @space.reason.to_s.split(/; |, /).reject(&:empty?).map { problem(it) }.uniq
      else []
      end
    end

    # A reason as a problem: coordinator setup changed, wsm.anfs changed (stale) are the coordinator's
    def problem(part)
      return coordinator if part.end_with?(" changed")

      pattern, title, key, command, fixes = PARTS.find { |pattern, *| pattern.match?(part) }
      return Problem.new(title: part, detail: nil, command: nil, fixes: false, changes: nil) unless pattern

      count = part[/\A\d+/].to_i
      Problem.new(title: format(title, count), detail: NOTE_HELP.call[key] || REASON_HELP[key],
                  command: command && format(command, id), fixes:, changes: nil)
    end

    def coordinator
      changed = Array(@space.recorded).reject { it.recorded.to_s == it.wanted.to_s }
      Problem.new(title: "Coordinator settings changed since install",
                  detail: "wsm install records the space's agm.agents.coordinator and wsm.anfs beside its lease, for " \
                          "the agent's adapter; space.yml asks for something else now. Reinstalling records it again.",
                  command: "wsm install #{id}", fixes: true, changes: changed)
    end
  end

  # A space's repositories and skills (wsm show's repos and skills), each a list in a box that
  # scrolls by itself, its count in its heading. A repository has its name (how the other tools name
  # it: wsm show's name; its path where they differ), its status and action as the Repositories page
  # shows them (the kind's rows: Views::RowAction.for), and its URL a link where it names a web
  # host. A skill opens its page under the space; a whole remote repository's (*) has none.
  class SpaceLists < Phlex::HTML
    SCROLL = "overflow-auto overscroll-contain max-h-[45vh] lg:max-h-[min(32rem,60vh)]"
    BOX = "rounded-lg border border-border bg-background shadow-xs"
    REPOS = -> { Anfs::KINDS.fetch("repos") }

    # repos: { rows: {repository => the Repositories kind's row}, jobs: their latest jobs (nil: no actions) }
    def initialize(space:, back: nil, repos: {})
      @space = space
      @back = back
      @kind_rows = repos[:rows] || {}
      @jobs = repos[:jobs]
    end

    def view_template
      div(class: "flex min-w-0 flex-col gap-6") do
        repos
        skills
      end
    end

    private

    def id = @space.space.to_s

    def skills
      rows = Array(@space.skills)
      pane("Skills", rows, "space-skills", "No skills declared.") do
        rows.each do |skill|
          li(class: "space-skill flex min-w-0 items-center gap-3 px-3 py-2", data: { skill: skill.skill }) do
            div(class: "min-w-0 flex-1") do
              skill_name(skill)
              span(class: "block truncate text-xs text-muted-foreground", title: skill.repo) { skill.repo.to_s }
            end
            render Badge.new(skill.status.to_s.empty? ? "not installed" : skill.status)
          end
        end
      end
    end

    # A skill's page, but for a whole remote repository (*): nothing to show of it alone
    def skill_name(skill)
      name = skill.name.to_s
      return span(class: "block truncate font-medium") { name == "*" ? "every skill of the repository" : name } if
        name == "*" || name.empty?

      href = context[:app]&.space_skill_path(id, name, back: @back) || "#{Spaces::PATH}/#{id}/skills/#{name}"
      a(href:, class: "block truncate font-medium", title: skill.skill) { name }
    end

    def repos
      rows = Array(@space.repos)
      pane("Repositories", rows, "space-repos", "No repositories declared.") do
        rows.each { repo(it) }
      end
    end

    def repo(repo)
      rid = repo.repository.to_s
      row = @kind_rows[rid]
      li(class: "space-repo flex min-w-0 items-start gap-3 px-3 py-2", data: { repository: rid }) do
        div(class: "min-w-0 flex-1") do
          div(class: "flex min-w-0 flex-wrap items-center gap-x-2") do
            span(class: "truncate font-medium", title: SpacePage.home(repo.dir)) { name_of(repo) }
            path = repo.path.to_s
            span(class: "truncate text-xs text-muted-foreground") { path } unless path.empty? || path == name_of(repo)
          end
          url(repo.url.to_s)
          render RowAction::Reason.new(job: @jobs[rid]) if @jobs
        end
        state(repo, row)
      end
    end

    # Its status as the Repositories kind says it (its meaning the tooltip), commits ahead, its action
    def state(repo, row)
      div(class: "flex shrink-0 items-center gap-2") do
        ahead = repo.ahead.to_s
        span(class: "text-xs text-muted-foreground", title: "Commits ahead of its upstream") { "↑#{ahead}" } if
          ahead.match?(/\A[1-9]\d*\z/)
        status = (row ? REPOS.call.status[row] : repo.status).to_s
        render Badge.new(status, title: REPOS.call.meanings[status])
        action = RowAction.for(kind: REPOS.call, row:, jobs: @jobs, refresh: true)
        render action if action
      end
    end

    # A list in a box of its own that scrolls by itself, its count in its heading; before: what goes
    # between the heading and the box
    def pane(title, rows, name, none, before: nil, &)
      section(class: "#{name} min-w-0", aria_label: title) do
        h2(class: "m-0 mb-2 flex items-baseline gap-2 text-base font-semibold") do
          plain title
          span(class: "text-sm font-normal text-muted-foreground") { rows.size.to_s }
        end
        before&.call
        next p(class: "muted m-0 text-sm") { none } if rows.empty?

        div(class: "#{name}-scroll #{BOX} #{SCROLL}", tabindex: 0, aria_label: "#{title} list") do
          ul(class: "m-0 list-none divide-y divide-border p-0 text-sm", &)
        end
      end
    end
  end

  # A repository's name and its web page
  class SpaceLists
    # A repository URL's web page where it names a host (git@host:path, https://host/path), else nil
    WEB = %r{\A(?:git@([\w.-]+):|https://([\w.-]+)/)([\w./-]+?)(?:\.git)?/?\z}

    def self.web(url)
      match = WEB.match(url.to_s) or return nil
      "https://#{match[1] || match[2]}/#{match[3]}"
    end

    private

    # Its name (wsm show's: name:, else the URL's last part); an older wsm's, its path
    def name_of(repo) = (repo.name.to_s.empty? ? repo.path : repo.name).to_s

    # The URL, a link to its web page where it names a host (git@host:path, https://host/path)
    def url(text)
      return if text.empty?

      web = self.class.web(text)
      klass = "block truncate text-xs text-muted-foreground"
      return span(class: klass, title: text) { text } unless web

      a(href: web, class: "#{klass} hover:text-foreground", title: text, target: "_blank",
        rel: "noopener noreferrer") { text }
    end
  end

  # A space.yml as a person reads it: each key with its value; a list of strings a line of them; a
  # list of records (repositories:, psm.skills) a table, a column per key; a record its keys again.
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

    # A Hash of plain values (a list of plain values counts: skills: [a, b], as psm.skills' records have)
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
