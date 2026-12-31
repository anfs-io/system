# frozen_string_literal: true

require "uri"

module WimUi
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
