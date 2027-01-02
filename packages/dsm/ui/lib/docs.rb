# frozen_string_literal: true

require "rack/utils"
require "uri"

module DsmUi
  # path in the store repo's place (anfs-r569a: no link names a store; the path does): the
  # request's place when repo is none (nil, false) or the store that place reads, else the store's
  # space's (/anfs/docs/x.md, /anfs/technical/register/x), from Admin too; a store whose space is in no
  # organisation the ui has (none to be at) at the request's place. Outside a request (scope nil)
  # as declared. In Admin an item's or a notice's store is the one that has its id (store_of_id)
  def self.carry(scope, path, repo = nil, id: nil)
    repo = store_of_id(id, scope) if !repo && id && org(scope).nil?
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
  # store's space's path (/anfs/register/x), else placed here, whole (Anfs.place: Admin's /admin/items/x, whose
  # page goes to its space's; an organisation's /<org>/items/x for a store no space names). Whole,
  # never left for the ui to place: it places only the plugin's own paths, and a path of another
  # plugin's (dsm's line to an item, wim's page) was left bare, a 404
  def self.home_path(org, project, path)
    space = org && project && store_space(project.repo)
    space ? "/#{space}#{path}" : Anfs.place(org, path)
  end

  # The store the request's place reads (DsmUi.context keeps it on the request): nil in Admin
  def self.place_default(scope) = scope.respond_to?(:request) && scope.request&.env&.[](PLACE_STORE)

  PLACE_STORE = "dsm_ui.place_store"

  # The space whose store repo is (DsmUi.projects keeps the map, as it reads the stores): nil for a
  # store no space names. One store a space: a space that ever declares several would need its
  # store in the path, which is not built
  def self.store_space(repo) = (@store_spaces || {})[repo]

  # The store that has record id (thistle, anfs-mdzl4: an id says nothing of its store): the one
  # dsm finds it in through the stores' indexes (found_store), asked once a request (a record may
  # move to another store between two); nil when no store has it, or outside a request. One store:
  # that one, nothing asked; what is no id (a link's template, __ID__): none
  def self.store_of_id(id, scope = nil)
    id = id.to_s
    return if id.empty?
    return store_repos.values.first if store_repos.size == 1
    return unless id.match?(/\A[0-9a-z]+(-[0-9a-z]+)*\z/) && asks?(scope)

    found = (scope.env["anfs.store_of_id"] ||= {})
    found.fetch(id) { found[id] = store_found(scope, id) }
  end

  def self.store_found(scope, id) = store_repos[found_store(scope.opts[:rpc], id)]

  # A request's scope, whose client asks the tools
  def self.asks?(scope) = scope.respond_to?(:env) && scope.respond_to?(:opts) && !scope.opts[:rpc].nil?

  # The store that has record id (its name, as store_repos keys them): dsm record resolve from any
  # store (a bare id is looked for in every store on the machine); "" when none has it
  def self.found_store(rpc, id)
    from = store_repos.values.first
    return "" unless from

    rows = rpc.models.call_raw("dsm.record.resolve", { "ref_arg" => [id], "store" => from })
    row = Array(rows).first
    row.is_a?(Hash) && row["status"] == "found" ? row["store"].to_s : ""
  rescue Anfs::SDK::Error
    ""
  end

  # Every store's repo by its name (dsm's rows name their store so), the organisation's or not
  def self.store_repos = @store_repos || {}

  def self.store_spaces=(projects)
    @store_repos = projects.to_h { [it.name, it.repo] }.freeze
    @store_spaces = projects.select(&:space).to_h { [it.repo, it.space] }.freeze
  end

  # The organisation the request is in (anfs/ui's App#organization, anfs-ky0g6: /<org>/docs), nil
  # in Admin (/admin/docs, every organisation's stores), or outside a request
  def self.org(scope) = scope.respond_to?(:organization) ? scope.organization : nil

  # The space the request is in (anfs/ui's App#space, anfs-r569a: /<org>/<space path>/docs), nil
  # in Admin, outside a request, or in an older ui
  def self.space(scope) = org(scope) && scope.respond_to?(:space) ? scope.space : nil

  # A path of the plugin's (/docs/x.md) where the request is: its organisation's (/lgat/docs/x.md),
  # else Admin's (/admin/docs/x.md), as anfs/ui places it (App#place_path); outside a request as it is
  def self.at(scope, path) = scope.respond_to?(:place_path) ? scope.place_path(path) : path

  # The organisation's projects (nil: every one), an address's organisation its first segment
  def self.of_org(projects, org) = org ? projects.select { owner(it.repo) == org.to_s } : projects
  def self.owner(id) = id.to_s.split("/", 2).first.to_s

  # A path without where it is (/lgat/docs/decisions, /lgat/technical/docs/decisions,
  # /admin/docs/decisions: /docs/decisions), what the views compare with their own
  def self.bare(scope, path)
    path = path.to_s
    placed = at(scope, "/").chomp("/")
    placed.empty? || !path.start_with?("#{placed}/") ? path : path.delete_prefix(placed)
  end

  # A path with its query (a filter's params): docs_path(unit: "ui") is /docs?unit=ui
  def self.with_query(path, query)
    pairs = query.flat_map { |key, values| Array(values).map { [key.to_s, it] } }
    return path if pairs.empty?

    "#{path}#{path.include?("?") ? "&" : "?"}#{URI.encode_www_form(pairs)}"
  end

  # A path of wim's plugin's (an item's page, /items/<id>; a unit's, /units/<unit>; anfs-rp3dk), in
  # the store repo's place as this plugin's own are (carry): the ui places a path that is not one
  # of the plugin's own as it is given, so it is built here, never named (a path's name is its
  # plugin's)
  def self.item_href(scope, id, repo = nil) = carry(scope, "/items/#{id}", repo, id:)
  def self.unit_href(scope, unit, repo = nil) = carry(scope, "/units/#{unit}", repo)

  # A document's path in the source, as a route's rest (several segments, .md): no .., no dot
  # files, the characters dsm's files use (matcher :doc_path)
  DOC_PATTERN = "(?:[A-Za-z0-9_][A-Za-z0-9_.-]*/)*[A-Za-z0-9_][A-Za-z0-9_.-]*\\.md"
  # A file of a record's attachment or a document's directory, as a route's rest: a document's path
  # whose extension is an image's (dsm attachment show reads it; matcher :attachment_path), the
  # path an image a document links by a relative src resolves to (anfs-7hf2x)
  ATTACHMENT_PATTERN = "(?:[A-Za-z0-9_][A-Za-z0-9_.-]*/)*[A-Za-z0-9_][A-Za-z0-9_.-]*\\.(?i:png|jpe?g|gif|webp|svg)"
  # An SVG's own policy: shown as an image it runs nothing, opened alone it runs nothing either
  SVG_POLICY = "default-src 'none'; style-src 'unsafe-inline'; sandbox"

  # An attachment's file as the response (dsm attachment show's result: its type and its bytes,
  # base64): its bytes, typed, kept a while by the browser; an SVG sandboxed
  def self.attachment(response, file)
    response["content-type"] = file.type.to_s
    response["cache-control"] = "private, max-age=300"
    response["content-security-policy"] = SVG_POLICY if file.type == "image/svg+xml"
    file.content.to_s.unpack1("m0")
  end

  # The Documents pages' filters (dsm document list --json, the decisions: DsmUi.decisions): each a
  # field whose values are offered as a choice (from the rows), one value each (a select), and q,
  # words in the title, the description or the path. month is the date's YYYY-MM. Only declared
  # params are read, and a value must be one of its choices; anything else is dropped. The URL is
  # the view.
  class DocFilters
    Filter = Data.define(:key, :label, :field)

    DOCS = [Filter.new("kind", "Kind", "kind"), Filter.new("status", "Status", "status"),
            Filter.new("unit", "Unit", "unit_id"), Filter.new("tags", "Tag", "tags"),
            Filter.new("month", "Date", "date")].freeze
    DECISIONS = [Filter.new("kind", "Kind", "kind"), Filter.new("status", "Status", "status"),
                 Filter.new("unit", "Unit", "unit_id"), Filter.new("month", "Date", "date")].freeze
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

  # The decisions log: the ADRs (dsm decision list) and the units' decisions (wim list --kind decision:
  # a unit's D<n> is wim's, anfs-rp3dk; read through anfs rpc), one log newest first, each list's
  # own order kept within a day; the ADRs alone when the units' could not be read (no wim here)
  def self.decisions(adrs, units)
    return adrs unless adrs&.ok? && units&.ok?

    adrs.with(rows: newest_first(Array(page_rows(adrs.rows)) + Array(page_rows(units.rows))))
  end

  # Rows newest first by their date, their order kept within a day (sort_by is not stable)
  def self.newest_first(rows) = rows.each_with_index.sort_by { |row, index| [-date(row.date), index] }.map(&:first)

  module_function

  # Documents newest first (by date, then the last change), undated after, then by title
  def docs_ordered(rows)
    rows.sort_by { [-date(it.date || it.updated), it.title.to_s.downcase] }
  end
end
