# frozen_string_literal: true

require "rack/utils"
require "uri"

module DsmUi
  # path in the store repo's place (anfs-r569a: no link names a store; the path does): the
  # request's place when repo is none (nil, false) or the store that place reads, else the store's
  # space's (/anfs/items/x, /anfs/technical/items/x), from Admin too; a store whose space is in no
  # organisation the ui has (none to be at) at the request's place. Outside a request (scope nil)
  # as declared. In Admin an item's or a notice's id names its store by its prefix (store_of_id)
  def self.carry(scope, path, repo = nil, id: nil)
    repo = store_of_id(id) if !repo && id && org(scope).nil?
    return at(scope, path) if !repo || repo == place_default(scope)

    space = addressable_space(scope, repo)
    space ? "/#{space}#{path}" : at(scope, path)
  end

  # The space of store repo when the ui has its organisation (the request's app knows them: anfs/ui's
  # organizations), nil else (an older ui, a space in none: its records are Admin's)
  def self.addressable_space(scope, repo)
    space = store_space(repo)
    return unless space && scope.respond_to?(:organizations) && scope.organizations

    space if scope.organizations[owner(space)]
  end

  # A record's page on a Home (an attention's line, outside a request): on an organisation's at its
  # store's space's path (/anfs/items/x; anfs/ui places a path that is not one of the plugin's own as
  # it is), on Admin's under /admin (its record's page there goes to its space's)
  def self.home_path(org, project, path)
    space = org && project && store_space(project.repo)
    space ? "/#{space}#{path}" : path
  end

  # The store the request's place reads (DsmUi.context keeps it on the request): nil in Admin
  def self.place_default(scope) = scope.respond_to?(:request) && scope.request&.env&.[](PLACE_STORE)

  PLACE_STORE = "dsm_ui.place_store"

  # The space whose store repo is (DsmUi.projects keeps the map, as it reads the stores): nil for a
  # store no space names. One store a space: a space that ever declares several would need its
  # store in the path, which is not built
  def self.store_space(repo) = (@store_spaces || {})[repo]

  # The store whose items' ids start <prefix>-: nil when none does, or more than one
  def self.store_of_id(id) = (@store_prefixes || {})[id.to_s[/\A([a-z][a-z0-9]*)-/, 1]]

  # Every store's repo by its name (dsm's rows name their store so), the organisation's or not
  def self.store_repos = @store_repos || {}

  def self.store_spaces=(projects)
    @store_repos = projects.to_h { [it.name, it.repo] }.freeze
    @store_spaces = projects.select(&:space).to_h { [it.repo, it.space] }.freeze
    @store_prefixes = by_prefix(projects)
  end

  # {prefix => repo} of the stores whose prefix no other store has
  def self.by_prefix(projects)
    projects.select(&:prefix).group_by(&:prefix)
            .filter_map { |prefix, stores| [prefix, stores.first.repo] if stores.one? }.to_h.freeze
  end

  # The organisation the request is in (anfs/ui's App#organization, anfs-ky0g6: /<org>/items), nil
  # in Admin (/admin/items, every organisation's stores), or outside a request
  def self.org(scope) = scope.respond_to?(:organization) ? scope.organization : nil

  # The space the request is in (anfs/ui's App#space, anfs-r569a: /<org>/<space path>/items), nil
  # in Admin, outside a request, or in an older ui
  def self.space(scope) = org(scope) && scope.respond_to?(:space) ? scope.space : nil

  # A path of the plugin's (/items/x) where the request is: its organisation's (/lgat/items/x), else
  # Admin's (/admin/items/x), as anfs/ui places it (App#place_path); outside a request as it is
  def self.at(scope, path) = scope.respond_to?(:place_path) ? scope.place_path(path) : path

  # The organisation's projects (nil: every one), an address's organisation its first segment
  def self.of_org(projects, org) = org ? projects.select { owner(it.repo) == org.to_s } : projects
  def self.owner(id) = id.to_s.split("/", 2).first.to_s

  # A path without where it is (/lgat/items/board, /lgat/technical/items/board, /admin/items/board:
  # /items/board), what the views compare with their own
  def self.bare(scope, path)
    path = path.to_s
    placed = at(scope, "/").chomp("/")
    placed.empty? || !path.start_with?("#{placed}/") ? path : path.delete_prefix(placed)
  end

  # A path with its query (a filter's params): items_path(unit: "ui") is /items?unit=ui
  def self.with_query(path, query)
    pairs = query.flat_map { |key, values| Array(values).map { [key.to_s, it] } }
    return path if pairs.empty?

    "#{path}#{path.include?("?") ? "&" : "?"}#{URI.encode_www_form(pairs)}"
  end

  # A document's path in the source, as a route's rest (several segments, .md): no .., no dot
  # files, the characters dsm's files use (matcher :doc_path)
  DOC_PATTERN = "(?:[A-Za-z0-9_][A-Za-z0-9_.-]*/)*[A-Za-z0-9_][A-Za-z0-9_.-]*\\.md"
  UNIT_FILE = %r{\Aunits/([^/.]+)\.md\z}

  # The Documents pages' filters (dsm doc list --json, dsm decision list --json): each a field whose
  # values are offered as a choice (from the rows), one value each (a select), and q, words in the
  # title, the description or the path. month is the date's YYYY-MM. Only declared params are read,
  # and a value must be one of its choices; anything else is dropped. The URL is the view.
  class DocFilters
    Filter = Data.define(:key, :label, :field)

    DOCS = [Filter.new("type", "Type", "type"), Filter.new("status", "Status", "status"),
            Filter.new("unit", "Unit", "unit"), Filter.new("tags", "Tag", "tags"),
            Filter.new("month", "Date", "date")].freeze
    DECISIONS = [Filter.new("kind", "Kind", "kind"), Filter.new("status", "Status", "status"),
                 Filter.new("unit", "Unit", "unit"), Filter.new("month", "Date", "date")].freeze
    QUERY_MAX = 200

    attr_reader :rows, :declared, :selected, :query

    def initialize(rows, query_string, declared: DOCS)
      @rows = rows
      @declared = declared
      raw = self.class.parse(query_string)
      @query = Array(raw["q"]).last.to_s.strip[0, QUERY_MAX]
      @selected = pick(raw)
    end

    def self.parse(query_string)
      Rack::Utils.parse_query(query_string.to_s)
    rescue StandardError
      {}
    end

    # A row's values for a filter (month: the date's first seven characters)
    def self.values(row, filter)
      values = Array(row.public_send(filter.field)).map(&:to_s).reject(&:empty?)
      filter.key == "month" ? values.map { it[0, 7] } : values
    end

    # What a filter offers: the rows' values (months newest first, the rest by name)
    def choices(filter)
      (@choices ||= {})[filter.key] ||= begin
        seen = rows.flat_map { self.class.values(it, filter) }.uniq
        filter.key == "month" ? seen.sort.reverse : seen.sort
      end
    end

    def any? = !selected.empty? || !query.empty?

    # The rows the filters match, in the order given
    def apply = rows.select { matches?(it) }

    def matches?(row)
      selected.all? { |key, value| self.class.values(row, by_key(key)).include?(value) } && searched?(row)
    end

    # The query of this view as pairs, for a link (a pager's, a header's)
    def pairs = selected.map { |key, value| [key, value] } + (query.empty? ? [] : [["q", query]])

    def href(path) = DsmUi.with_query(path, pairs)

    # Every filter and the search cleared
    def cleared(path) = path

    private

    # What of each filter's choices was asked for (one value each)
    def pick(raw)
      declared.each_with_object({}) do |filter, picked|
        value = Array(raw[filter.key]).last.to_s
        picked[filter.key] = value if choices(filter).include?(value)
      end
    end

    def by_key(key) = declared.find { it.key == key }

    def searched?(row)
      return true if query.empty?

      text = "#{row.title} #{DsmUi.field(row, :description)} #{row.path} #{DsmUi.field(row, :id)}".downcase
      query.downcase.split.all? { text.include?(it) }
    end
  end

  module_function

  # Documents newest first (by date, then the last change), undated after, then by title
  def docs_ordered(rows)
    rows.sort_by { [-date(it.date || it.updated), it.title.to_s.downcase] }
  end

  # An item's or a unit's documents (show's documents), the attached first, then by date
  def documents(record)
    Array(record.documents).sort_by { [it.relation == "attached" ? 0 : 1, -date(it.date)] }
  end

  # How a document relates to the record it is listed on, in words
  RELATIONS = { "attached" => "attached", "names" => "names it", "unit" => "of the unit",
                "item" => "of an item" }.freeze
end
