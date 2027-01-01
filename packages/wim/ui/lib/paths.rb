# frozen_string_literal: true

require "uri"

module WimUi
  # path in the store repo's place (anfs-r569a: no link names a store; the path does): the
  # request's place when repo is none (nil, false) or the store that place reads, else the store's
  # space's (/anfs/items/x, /anfs/technical/items/x), from Admin too; a store whose space is in no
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
  # store's space's path (/anfs/items/x), else placed here, whole (Anfs.place: Admin's /admin/items/x, whose
  # page goes to its space's; an organisation's /<org>/items/x for a store no space names). Whole,
  # never left for the ui to place: it places only the plugin's own paths, and a path of another
  # plugin's (dsm's line to an item, wim's page) was left bare, a 404
  def self.home_path(org, project, path)
    space = org && project && store_space(project.repo)
    space ? "/#{space}#{path}" : Anfs.place(org, path)
  end

  # The store the request's place reads (WimUi.context keeps it on the request): nil in Admin
  def self.place_default(scope) = scope.respond_to?(:request) && scope.request&.env&.[](PLACE_STORE)

  PLACE_STORE = "wim_ui.place_store"

  # The space whose store repo is (WimUi.projects keeps the map, as it reads the stores): nil for a
  # store no space names. One store a space: a space that ever declares several would need its
  # store in the path, which is not built
  def self.store_space(repo) = (@store_spaces || {})[repo]

  # What may be an item's id, read before its name (an id the store engine's, 10 of 0-9a-z, or one
  # given before, <prefix>-<hash>; a name of the same shape is found after it: wim show's order)
  def self.id_like?(ref) = ref.include?("-") || ref.length == 10

  # An item's page's reads (WimUi::Models.page) when ref may be its id; none (a name) when not
  def self.page_of(scope, plugin, project, ref) = (Models.page(scope, plugin, project, ref) if project && id_like?(ref))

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

  # A unit's file (units/<unit>.md): a relation to it is the unit's page
  UNIT_FILE = %r{\Aunits/([^/.]+)\.md\z}

  # A path of another plugin's (dsm's: /docs/<path>, /register/<id>), in the store repo's place as
  # this plugin's own are (carry): the ui places a path that is not one of the plugin's own as it is
  # given, so it is built here, never named (a path's name is its plugin's)
  def self.doc_href(scope, path, repo = nil) = carry(scope, "/docs/#{path}", repo)
  def self.notice_href(scope, id, repo = nil) = carry(scope, "/register/#{id}", repo, id:)
  def self.register_href(scope, repo = nil) = carry(scope, "/register", repo)

  module_function

  # An item's or a unit's documents (show's documents), the attached first, then by date
  def documents(record)
    Array(record.documents).sort_by { [it.relation == "attached" ? 0 : 1, -date(it.created_at)] }
  end

  # How a document relates to the record it is listed on, in words
  RELATIONS = { "attached" => "attached", "names" => "names it", "unit" => "of the unit",
                "item" => "of an item" }.freeze
end
