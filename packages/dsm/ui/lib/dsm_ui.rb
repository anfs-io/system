# frozen_string_literal: true

# dsm's docs store plugin's reading of dsm's JSON (dsm store list|show --json, wsm repo list
# --json, wsm space list's sources): which docs store (a project, as the pages still say), and
# the ids, units and paths its links name. The work pages (items, units, the graph) are wim's
# plugin's (anfs-rp3dk); this one links to them by their paths (DsmUi.item_href).
# No I/O here but through the plugin's read (the toolkit API).
require "date"
require "delegate"

module DsmUi
  # A record's id (an item's, a notice's) as a path or a param says it: a path segment's shape, no
  # more (plugin.rb's matcher :record_id). Whether it is one, and what a path in a store is, are the
  # store's rules (dsm store list --json's rules, read through the SDK's Store object: DsmUi.ref?,
  # DsmUi.record_of; sagebrush, anfs-89xei, Q5 d), never a copy here
  SEGMENT_PATTERN = "[a-z0-9][a-z0-9-]{0,62}"
  # A unit's id (units/<unit>.md): matcher :unit
  UNIT_PATTERN = "[A-Za-z0-9_][A-Za-z0-9_.-]*"
  # A wsm repository id: <space>/<path>, as dsm --store takes it (a write's, which the route names)
  REPO = %r{\A[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)+\z}
  # A docs store (dsm store list): name its label (its prefix), space the space it is the docs of
  # (none: a store no space names), the label people pick it by (its prefix: its records' ids
  # start <prefix>-)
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
  # org: an organisation's name, for its own stores only (its pages: /<org>/docs; a store's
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
      project_with_rules(project, repo)
    end
  end

  # Its Project (nil: no repo), its store's rules kept by repo (stores) as they are read
  def project_with_rules(row, repo)
    return unless repo

    store = store_of(row)
    @stores = stores.merge(repo => store).freeze if store
    project_of(row, repo)
  end

  # A store's rules, the SDK's Store object built from its row (its rules: dsm store list --json's),
  # kept by the SDK until their version moves; nil when its row has none (an older dsm)
  def store_of(row)
    rules = row.respond_to?(:rules) ? row.rules : nil
    ::Anfs::Model::Store.load(row) if rules.respond_to?(:key?) && rules.key?("kinds")
  end

  # Whether a string is a record's id by the rules of repo's store (else any store's: dsm gives one
  # grammar), false when no store gives them
  def ref?(string, repo = nil) = rules(repo)&.ref?(string.to_s) || false

  # What a path in repo's store is (its record by the store's places: an item's, a unit's), nil when
  # it is none or no store gives its rules
  def record_of(path, repo = nil) = rules(repo)&.record_for(path.to_s)

  # Whether a record (record_of's) is an item, the kind a bare id names (the store's id_kind)
  def item?(record, repo = nil) = !record.nil? && record.kind == rules(repo)&.id_kind&.name

  # The Store whose rules apply to repo: its own, else the first store read
  def rules(repo = nil) = (stores[repo] || stores.values.first if stores.any?)

  # The stores' rules by repo, as DsmUi.projects last read them
  def stores = @stores || {}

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

  # A date (2026-12-18) as a number to order by
  def date(value) = value.to_s.delete("-").to_i

  # A field of a row, nil when its result has none (Admin's rows have a repo, a store's own do not)
  def field(row, name) = row.respond_to?(name) ? row.public_send(name) : nil
end

require_relative "reads"
require_relative "sources"
require_relative "texts"
require_relative "docs"
require_relative "questions"
require_relative "notices"
require_relative "counts"
require_relative "search"
require_relative "space"
require_relative "place"
require_relative "records"
require_relative "record_lists"
require_relative "reports"
