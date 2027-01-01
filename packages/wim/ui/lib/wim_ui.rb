# frozen_string_literal: true

# wim's Items plugin's reading of the JSON (wim list|show --json; the docs stores its records are
# kept in: dsm store list --json, wsm repo list --json, wsm space list's sources): which docs store
# (a project, as the pages still say), how items group, sort and sit on the board, an item's body
# as sections. Split from dsm's plugin (anfs-rp3dk): the work pages are wim's, the docs store's dsm's.
# No I/O here but through the plugin's read (the toolkit API).
require "date"
require "delegate"

module WimUi
  # An item's ref as a path or a param says it, its id or its name (FORMAT.md 2.4: falcon; walnut's
  # two or three words, quiet-otter, which can have an id's shape): a path segment's shape, no more.
  # Which it is, and whether there is one, is the store engine's (the id grammar's one definition,
  # dsm's: dsm store show --json's id_pattern; wim show resolves either), never a copy here
  # (sagebrush, anfs-89xei, Q3). Routes (plugin.rb's matcher :item_ref), actions and links use it.
  REF_PATTERN = "[a-z0-9][a-z0-9-]{0,62}"
  REF = /\A#{REF_PATTERN}\z/
  # A unit's id (units/<unit>.md): matcher :unit
  UNIT_PATTERN = "[A-Za-z0-9_][A-Za-z0-9_.-]*"
  # A window wim stats show takes from a page's ?since=: <n>d, a date or all (anything else: none)
  SINCE = /\A(\d{1,4}d|\d{4}-\d{2}-\d{2}|all)\z/
  # The writes PATCH /items/:id takes, each one param (state=done, priority=2): the plugin's actions
  WRITES = %w[state priority].freeze
  # A wsm repository id: <space>/<path>, as dsm --store takes it (a write's, which the route names)
  REPO = %r{\A[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+\z}
  # The board's columns, what is moving first: active is derived (a branch, or commits not merged),
  # never set; blocked too (anfs-rbv2c: ready, but an item of its after: is open; wim list's
  # blocked), so Ready is what can start
  COLUMNS = { "active" => "Active", "ready" => "Ready", "blocked" => "Blocked", "draft" => "Draft",
              "done" => "Done" }.freeze
  # The list's groups by state: what is moving, what is next, what waits, what is thought of; then history
  GROUP_ORDER = %w[active ready blocked draft done dropped].freeze
  GROUP_LABELS = { "active" => "Active", "ready" => "Ready", "blocked" => "Blocked", "draft" => "Draft",
                   "done" => "Done", "dropped" => "Dropped" }.freeze
  NEEDS = /\A\*\*Needs the person:\*\*\s*/
  DAY = 86_400

  # A docs store (dsm store list: wim's records are kept in one): name its label (its prefix),
  # space the space it is the docs of (none: a store no space names), the label people pick it by
  # (its prefix: its items' ids start <prefix>-)
  # spaces: the spaces that read it (dsm store list's spaces: its own space, and those below it
  # that have none of their own), the place of a page whose space is one of them
  Project = Data.define(:name, :repo, :source, :space, :above, :prefix, :spaces) do
    def initialize(name:, repo:, source:, space: nil, above: [], prefix: nil, spaces: []) = super
    def label = space || name
  end

  module_function

  # The docs stores the ui can address: each store dsm found (a space's repository of role docs,
  # anfs-49apq), whose source is one of wsm's repositories (dsm --store takes the repository's
  # id): its source_id when that is one, else matched by directory. Nil when a read failed: the
  # error is the result's.
  # org: an organisation's name, for its own stores only (its pages: /<org>/items; a store's
  # repository is one of its spaces', <space>/<path>, the space's id a path under it)
  def projects(plugin, org = nil)
    results = stores_read(plugin)
    failed = results.find { !it.ok? }
    return [[], failed] if failed

    all = addressable(*results.map(&:rows))
    self.store_spaces = all
    [of_org(all, org), nil]
  end

  # dsm's stores, wsm's repositories and its spaces (the sources each works on, which wsm repo
  # leaves out: anfs-pdmzq), at once; of wsm's only the columns read here (addressable,
  # source_repos), so wsm asks no clone's git nor the spaces' skills (3-4 s cold: jersey anfs-6deiy)
  def stores_read(plugin)
    read_all(plugin, ->(anfs) { anfs.dsm.store.list }, ->(anfs) { anfs.wsm.repo.list(columns: REPO_COLUMNS) },
             ->(anfs) { anfs.wsm.space.list(columns: SPACE_COLUMNS) })
  end

  def addressable(projects, repos, spaces = nil)
    by_id = (source_repos(spaces) + Array(repos).map { [it.repository, it.dir] }).to_h
    by_dir = by_id.invert
    Array(projects).filter_map do |project|
      repo = by_id.key?(project.source_id) ? project.source_id : by_dir[project.source]
      repo && project_of(project, repo)
    end
  end

  # The stores above it (its parent spaces' docs), whose changes its list shows too: none when dsm says none
  def project_of(row, repo)
    Project.new(name: row.store, repo:, source: row.source, space: space_of(row),
                above: Array(row.respond_to?(:above) ? row.above : nil),
                prefix: (row.prefix.to_s if row.respond_to?(:prefix) && !row.prefix.to_s.empty?),
                spaces: spaces_of(row))
  end

  # The spaces that read a store (dsm store list's spaces: a Hash by space id)
  def spaces_of(row) = row.respond_to?(:spaces) && row.spaces.respond_to?(:keys) ? row.spaces.keys.map(&:to_s) : []

  # A store's space (dsm store list's space; - or none: a store no space names)
  def space_of(row) = [nil, "", "-"].include?(row.space) ? nil : row.space

  # Every project's list read, at once: [[project, result]]
  def lists(plugin, projects) = projects.zip(read_all(plugin, *projects.map { |proj| list_call(proj.repo) }))

  def list_call(repo) = ->(anfs) { anfs.wim.item.list(store: repo) }

  # Where a page is: Admin's (/admin), an organisation's or one of its spaces' (/<org>,
  # /<org>/<space path>): what the ways back (WimUi.back) take before a page's own path
  ORG_PREFIX = "(?:/[A-Za-z0-9][A-Za-z0-9._-]*)*"

  # Lower priority first (0 is the most urgent), none last; then the newest
  def sort(items)
    items.sort_by { [it.priority.nil? ? 1 : 0, it.priority.to_i, -date(it.created_at)] }
  end

  # A date or a time (created_at, closed_at) as its day, a number: 20261229
  def date(value) = day(value).delete("-").to_i

  # A date or a time as its day, as the pages show it: 2026-12-29
  def day(value) = iso(value)[0, 10].to_s

  # A time as ISO 8601 text, its offset kept (a model's Time, as wim's JSON gives it), a date's
  # or a text as it is
  def iso(value) = value.is_a?(Time) ? value.iso8601 : value.to_s

  # A field of a row, nil when its result has none (wim list's rows have progress, wim graph show's do not)
  def field(row, name) = row.respond_to?(name) ? row.public_send(name) : nil

  # What an item is grouped by (when the list is: none by default): its state (active as the board
  # derives it), its unit, its area
  GROUP_KEYS = { "state" => ->(item) { column(item) }, "unit" => lambda(&:unit_id),
                 "area" => ->(item) { area(item) } }.freeze

  def group_key(item, by) = GROUP_KEYS.fetch(by, GROUP_KEYS["state"]).call(item).to_s

  # An item's product area: its first area/<x> tag's <x> (FORMAT.md 2.8), nil none
  def area(item) = Array(item.tags).find { it.to_s.start_with?("area/") }&.delete_prefix("area/")

  # Whether any item has an area (the list offers to group by it then)
  def areas?(items) = items.any? { area(it) }

  # Items in groups by state (active, ready, draft, done, dropped), by unit or by area (by name, none
  # last), each group keeping the items' order (the list's sort): [[group, items]]
  def group(items, by)
    groups = items.group_by { group_key(it, by) }
    order = if %w[unit area].include?(by)
              groups.keys.sort_by { [it.empty? ? 1 : 0, it] }
            else
              GROUP_ORDER | groups.keys
            end
    order.filter_map { |key| [key, groups[key]] if groups[key] }
  end

  # The board's column for an item: active when wim derives it so (and it is not done), blocked
  # when it is ready but waits on an open item (wim's derived blocked)
  def column(item)
    return "active" if field(item, :progress) == "active" && %w[draft ready].include?(item.state)
    return "blocked" if item.state == "ready" && blocked?(item)

    item.state
  end

  # A page's ?unit=: a unit's id, else none
  def unit_param(value) = (value.to_s if value.to_s.match?(/\A#{UNIT_PATTERN}\z/))

  # A page's ?since=: a window wim stats show takes, else none (its default, 14d)
  def since_param(value) = (value.to_s if SINCE.match?(value.to_s))

  def board(items) = COLUMNS.keys.to_h { |col| [col, sort(items.select { column(it) == col })] }

  # Waiting on the person: needs person, not closed (Workflow); the longest waiting first (the oldest
  # created: the item says no more of when its needs was set), then by priority
  def waiting(items)
    items.select { it.needs == "person" && !Workflow.closed?(it.state) }
         .sort_by { [date(it.created_at), it.priority.nil? ? 9 : it.priority.to_i] }
  end

  # The branch name wim derives progress from: the item's file name (<id>-<slug>)
  def branch(item) = File.basename(item.path.to_s, ".md").then { it.empty? ? item.id.to_s : it }

  # An item's body as [heading, markdown] sections (## headings), the title line left out
  def sections(body)
    sections = body.to_s.each_line.slice_before(/\A## /).map do |lines|
      heading = lines.first[/\A## (.+)/, 1]
      heading ? [heading.strip, lines.drop(1).join] : ["", lines.grep_v(/\A# /).join]
    end
    sections.reject { |heading, text| heading.empty? && text.strip.empty? }
  end

  # Tasks: "3 of 6", nil when the item has none
  def tasks(item)
    total = item.tasks_count.to_i
    "#{item.done_tasks_count.to_i} of #{total}" if total.positive?
  end

  # A unit's feature catalog (wim list --kind feature --unit <unit> --json): its rows in build order, and how many
  # are done (✓ or their item done), scheduled (an item) and deferred
  def catalog_counts(rows)
    { "features" => rows.size, "done" => rows.count { it.state == "done" },
      "scheduled" => rows.count(&:item_id), "deferred" => rows.count { it.state == "deferred" } }
  end

  # A row's look: done and dropped rows are history, deferred ones put off; both are quieter
  def quiet?(row) = %w[done dropped deferred].include?(row.state)
end

require_relative "workflow"
require_relative "reads"
require_relative "sorting"
require_relative "sources"
require_relative "filters"
require_relative "texts"
require_relative "paths"
require_relative "questions"
require_relative "messages"
require_relative "counts"
require_relative "lists"
require_relative "rows"
require_relative "space"
require_relative "graph"
require_relative "place"
require_relative "models"
