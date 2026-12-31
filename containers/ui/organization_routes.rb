# frozen_string_literal: true

# An organisation's pages (anfs-ky0g6), included in App. A path is /<org>/<space path>/<resource>
# (anfs-r569a): read segment by segment, a segment that is a resource's name (RESOURCES, and a
# plugin's organisation pages: items, docs, ...) ends the space path, every other one is a space
# under the one before it. So /<org> is its Home (its root space), /<org>/<resource> the root
# space's (the organisation's: /anfs/items, /anfs/containers), /<org>/technical a sub-space's page,
# /<org>/technical/docs its resource, /roteoh/clients/acme/items a nested one's. Resource names are
# reserved for spaces at every level (every kind of the kinds register, and the kernel's
# reserved-names' resource lines; wsm create refuses them). A space's resources: spaces (its
# sub-spaces), events (about it), skills/<name> (one it declares), containers (the ones it
# declares, at the root the organisation's catalog), the catalog's other kinds (the root's only:
# the polled ones, then every resource kind of the register the ui has no page of its own for,
# catalog_keys) and a plugin's organisation pages (Anfs::Plugin#organization_pages), whose routes
# run with organization and space set and keep to them (dsm: the space's docs store).
# sources/<label>/<path> (the root's) and repos/<repo>/<path> are a source's and a space's
# repository's tracked files, read-only (anfs-sgokm: anfs file show).
# Every read is the organisation's: its rows of the kinds the poller keeps (its namespace:
# Anfs::Organizations.owns?), its events (about its spaces and its resources), its catalog (anfs
# catalog list <kind> for the register's kinds).
# The last organisation is remembered (a cookie) for /.
module OrganizationRoutes
  # The resources of a space that are the ui's own pages (the register's other resource kinds, the
  # catalog's generic pages, and a plugin's organisation pages are the others): each a core kind of
  # the kinds register or a `resource core` line of the kernel's reserved-names (a test holds them so)
  RESOURCES = %w[spaces events packages containers images skills sources repos].freeze

  # anfs file show's exits for a path it serves nothing at: 64 no path in the clone, 66 not tracked
  NOT_TRACKED = [64, 66].freeze

  # Where a space.yml names a kind: its package's block and key (pcm.containers)
  DECLARED = { "containers" => %i[pcm containers] }.freeze

  # A space's row actions but Remove (its DELETE): Install, Reinstall (row_request)
  SPACE_VERBS = /(#{(Anfs::KINDS.fetch("spaces").subjects.keys - [Anfs::REMOVE]).join("|")})/

  # The organisation the request is in, nil outside one (Admin, Help): a plugin's routes and paths
  # read it
  attr_reader :organization
  # The space the request is in, its id (lgat, the root space; lgat/technical): nil outside an
  # organisation. A plugin's routes read it (dsm: the space's docs store)
  attr_reader :space

  # Where an organisation's page refresh follows (the hub keys; page updates refresh it whole): by
  # its `show` (a catalog kind's list its sources: org_keys)
  ORG_WATCHES = { "org-spaces" => %w[spaces repos], "org-space" => %w[spaces repos], "org-events" => %w[events] }.freeze
  # Add a space's page follows the spaces, and each install running from here as it prints (org_keys)
  ADD_WATCHES = %w[spaces repos jobs].freeze

  # Its events: about one of its spaces (a space's path, or a space's id the Spaces kind has), or a
  # resource in its namespace (lgat/postgres)
  OrgLog = Data.define(:entries, :state) do
    def all = entries
    def find(id) = entries.find { it.id == id }
  end

  def organizations = opts[:organizations]

  # The document stores' rules (Anfs::Stores: the SDK's Store objects), what the ui's own pages
  # apply to say what an id is
  def stores = opts[:stores]

  # A plugin's path (/items/x) where this request is: its space's (/lgat/items/x, the root space;
  # /lgat/technical/items/x), else Admin's (/admin/items/x). Its path blocks give theirs so
  # (Anfs::RouteNames::Mount)
  def place_path(path) = Anfs.place(organization && (space || organization.name), path)
  def catalog = opts[:catalog]

  # The register's resource kinds the catalog lists in place (Anfs::Catalog: blueprints, targets,
  # people, ...): every one the ui has no page of its own for (RESOURCES) and no plugin offers
  # inside an organisation (agm's agents), in the register's order
  def catalog_keys
    @catalog_keys ||= catalog.resource_kinds(except: RESOURCES + plugin_organization_pages).map(&:key)
  end

  # Every kind an organisation's catalog lists: the polled ones, then the register's (the rail's,
  # Home's counts)
  def org_catalog_keys = Anfs::CatalogFilters.kinds + catalog_keys

  # Where / goes: the organisation the cookie remembers, else the first, else Admin
  def root_path
    org = organizations.remembered(request.cookies[Anfs::Organizations::COOKIE])
    org ? org.path : Anfs::ADMIN
  end

  # The events list of the page's place (Views::Events.base): the organisation's, else Admin's
  def org_events_base = organization ? organization.path("events") : Views::Events::PATH

  # A space's page: in its organisation's pages when the request is in that organisation (its root
  # space is its Home, /<org>; another at its path, /<org>/<path>), else Admin's
  def space_href(space)
    org = organization
    return "#{Views::Spaces::PATH}/#{space}" unless org&.owns?(space)
    return org.path if space == org.name

    "/#{space}"
  end

  # A row's action as a request (Views::RowAction): a space of the page's organisation's at the
  # space's path (anfs-r569a: POST /<org>/<space path>/install, DELETE /<org>/<space path>; the
  # space's writes, space_writes), else the kind's (/admin/spaces/<id>/install)
  def row_request(kind, verb, subject)
    return kind.action_request(verb, subject) unless kind.key == "spaces" && organization&.owns?(subject)

    verb == Anfs::REMOVE ? ["delete", "/#{subject}"] : ["post", "/#{subject}/#{verb}"]
  end

  private

  def org_route(route, org)
    @organization = org
    @space = org.name
    route_segment(":org")
    remember(org)
    space_is(route, org.name) { org_layout(org.name, "org", org_home(org)) }
    space_route(route, org, org.name)
  end

  # A space's path itself: its page (GET), and its removal (DELETE: its row action, row_request)
  def space_is(route, id, &)
    route.is do
      route.get(&)
      route.delete { act(Anfs::KINDS.fetch("spaces"), Anfs::REMOVE, id) }
    end
  end

  # The rest of the path in space id: its row action's verb (POST /<space path>/install:
  # row_request; a POST is no page, so no space's name is taken), a resource of it, else a space
  # under it (its page, and its own rest); nil, a 404, for a segment that is none of them
  def space_route(route, org, id)
    route.post(SPACE_VERBS) { |verb| act(Anfs::KINDS.fetch("spaces"), verb, id) }
    route.on(String) do |segment|
      route_segment(resource?(segment) ? segment : ":space")
      next space_resource(route, org, id, segment) if resource?(segment)

      sub = "#{id}/#{segment}"
      next unless space?(sub)

      @space = sub
      space_is(route, sub) { org_space_page(org, sub) }
      space_route(route, org, sub)
    end
  end

  # A space's resource: the ui's own (RESOURCES), a plugin's organisation page, else a kind the
  # catalog lists (catalog_keys)
  def resource?(segment) = RESOURCES.include?(segment) || !org_plugin(segment).nil? || catalog_keys.include?(segment)

  def plugin_organization_pages
    plugins.flat_map { it.respond_to?(:organization_pages_declared) ? it.organization_pages_declared : [] }
  end

  def org_plugin(key)
    found = plugins.at(key)
    found if found && organization_page?(found.first, key)
  end

  # Whether id is a space wsm defines: the Spaces kind's rows, else (not polled yet) wsm show
  def space?(id)
    return true if store.rows("spaces").any? { it.space == id }

    result = rpc.cached { it.wsm.space.show(space: id) }
    result.ok? && result.rows.respond_to?(:space)
  end

  def root?(org, id) = id == org.name

  # A resource of space id: its sub-spaces, its events, a skill it declares, its containers, the
  # catalog's other kinds (the root's), a plugin's organisation page
  def space_resource(route, org, id, key)
    @space = id
    return plugin_route(route, *org_plugin(key)) if org_plugin(key)

    case key
    when "spaces" then org_spaces(route, org, id)
    when "events" then org_events_routes(route, org, id)
    when "skills" then org_skills(route, org, id)
    when "sources" then org_sources(route, org, id)
    when "repos" then org_repos(route, org, id)
    else org_kind(route, org, id, key)
    end
  end

  # A kind of the catalog: the list, one of it. At the root the organisation's; in a sub-space only
  # containers, the ones it declares (space.yml's pcm.containers)
  def org_kind(route, org, id, key)
    return unless root?(org, id) || key == "containers"

    route.get(true) { org_catalog(org, key, id) }
    route.get(:org_name) { |name| org_resource(org, key, name, id) }
  end

  # Skills: at the root the catalog's (one of it, else a skill the root space declares); in a
  # sub-space a skill it declares (its list is its page's)
  def org_skills(route, org, id)
    if root?(org, id)
      route.get(true) { org_catalog(org, "skills", id) }
      route.get(:org_name) { |name| org_resource(org, "skills", name, id) || space_skill_page(id, name) }
    else
      route.get(true) { route.redirect(space_href(id)) }
      route.get(:space_skill) { |name| space_skill_page(id, name) }
    end
  end

  # A source's tracked files (anfs-sgokm): the organisation's sources, at its root space only
  def org_sources(route, org, id)
    return unless root?(org, id)

    route.get(:tracked) do |label, rest|
      tracked(Views::Tracked::Clone.new(repository: "#{org.name}/#{label}", base: "/#{org.name}/sources/#{label}",
                                        label:, trail: [[org.name, org.path], ["Sources", nil]], source: true),
              rest)
    end
  end

  # A space's repository's tracked files (anfs-sgokm): its repository <space>/<repo>
  def org_repos(route, org, id)
    route.get(:tracked) do |name, rest|
      tracked(Views::Tracked::Clone.new(repository: "#{id}/#{name}", base: Anfs.place(id, "/repos/#{name}"),
                                        label: name, trail: [*space_crumbs(org, id), ["Repositories", nil]]),
              rest)
    end
  end

  # The crumbs of space id's page: the organisation, then each space down to it, each a link
  def space_crumbs(org, id)
    segments = id == org.name ? [] : id.delete_prefix("#{org.name}/").split("/")
    [[org.name, org.path], *segments.each_index.map { |i| [segments[i], "/#{org.name}/#{segments[0..i].join("/")}"] }]
  end

  # One tracked path of a clone (anfs file show, a read): its page, or ?raw=1 its bytes; a path
  # it has no tracked file or directory at (66), or refuses as no path in the clone (64: .., .git),
  # is a 404, as is one with a control character
  def tracked(clone, rest)
    path = Rack::Utils.unescape_path(rest.to_s).delete_suffix("/")
    return if path.match?(/[[:cntrl:]]/)

    result = rpc.read("anfs.file.show", clone.source ? :source : :repo => clone.repository, path:)
    return if NOT_TRACKED.include?(result.exit_code)

    request.params["raw"] ? tracked_raw(result) : tracked_page(clone, path, result)
  end

  def tracked_page(clone, path, result)
    view = Views::TrackedFile.new(result:, clone:, path:, view: request.params["view"])
    layout(path.empty? ? clone.label : path.split("/").last, "org-file", view, updates: false, org: organization)
  end

  # A tracked file's bytes (nil, a 404: none read, or refused)
  def tracked_raw(result) = (Views::Tracked.raw(response, Views::Tracked.fields(result.rows)) if result.ok?)

  def organization_page?(plugin, key) = plugin.respond_to?(:organization_page?) && plugin.organization_page?(key)

  def remember(org)
    return if request.cookies[Anfs::Organizations::COOKIE] == org.name

    response.set_cookie(Anfs::Organizations::COOKIE, value: org.name, path: "/", same_site: :strict,
                                                     expires: Time.now + (365 * 86_400))
  end

  def org_layout(title, show, content) = layout(title, show, content, org: organization)

  # Its Home is its root space (the space named as it is): what waits on the person in its stores
  # and its running containers, then the root space's page (its repositories, the plugins' sections:
  # its items; its events, its resources), its other spaces and its catalog. An organisation with
  # no root space has its recent events in its place.
  # Its reads at once (Anfs::Concurrent, anfs-z1jkv): what each plugin says waits, the root space
  # (wsm show, then the plugins' sections of it) and the catalog's counts; the page waits for the
  # slowest of them
  def org_home(org)
    events = org_log(org).all
    needs, figures, root, counts = Anfs::Concurrent.all(-> { org_needs(org) }, -> { org_figures(org) },
                                                        -> { root_space(org) }, -> { catalog_counts(org) })
    Views::Org::Home.new(org:, needs:, figures:, spaces: org_space_links(org), counts:, events:, now:, root:,
                         containers: catalog_rows("containers", org), add: add_spaces(org))
  end

  # Its other spaces on this computer, each with its page (the ones it offers are Add a space's)
  def org_space_links(org) = org_rows("spaces", org).select(&:dir).map { [it, space_href(it.space)] }

  # Add a space (hamster, anfs-8ph18): the spaces org's sources offer that are not installed here,
  # at or under space under (the root: every one, its own last), and those just added from here
  def add_spaces(org, under = org.name, page: false)
    rows = store.rows("spaces").select { org.owns?(it.space) && at_or_under?(it.space, under) }
    Views::Org::AddSpaces.new(org:, offered: offered(org, rows), added: added(rows), jobs: space_jobs,
                              list: Anfs.place(under, "/spaces"), page:, now:)
  end

  def added(rows) = rows.select(&:dir).map { [it, space_href(it.space)] }

  # The spaces' latest jobs, nil for a viewer who may not act
  def space_jobs = (jobs.latest("spaces") if may_act?)

  def at_or_under?(space, under) = space == under || space.start_with?("#{under}/")

  # The rows not installed, by id, its own space last
  def offered(org, rows)
    rows.select { it.dir.nil? && it.state == "not installed" }.sort_by { [it.space == org.name ? 1 : 0, it.space] }
  end

  # The page updates' keys of Add a space's page: the spaces, and each install running from here
  def add_keys = ADD_WATCHES + jobs.all.select { it.running? && it.key == "spaces" }.map { "job:#{it.id}" }

  # Each plugin's figures for the organisation (wim's Items: its stats now), the plugins at once
  def org_figures(org) = Anfs::Concurrent.map(plugins) { it.home_figures(org.name) }.flatten(1)

  # What each plugin says waits on the person in the organisation, the plugins at once
  def org_needs(org) = Anfs::Concurrent.map(plugins) { it.needs_you(org.name) }.flatten(1)

  # Each kind's count, the catalog's kinds read at once
  def catalog_counts(org)
    keys = org_catalog_keys
    keys.zip(Anfs::Concurrent.map(keys) { catalog_rows(it, org).size }).to_h
  end

  # The root space's page (wsm show <org>), without its own crumbs; nil when it has none
  def root_space(org)
    result = rpc.cached { it.wsm.space.show(space: org.name) }
    return unless result.ok? && result.rows.respond_to?(:space)

    space_content(org.name, result, org.path, trail: [], list: org.path, extra: [space_events(org, org.name)])
  end

  # The time a page says things against (a test's clock, opts[:now])
  def now = opts[:now]&.call || Time.now

  # The list's way back as it was (Anfs::Back): only that list, else its plain path
  def back_to(list) = Anfs::Back.path(request.params[Anfs::Back::KEY], allowed: [list], fallback: list)

  # A polled kind's rows in the organisation's namespace (Spaces': a space's id is a path under it;
  # its root space, its Home, is not one of its spaces' list)
  def org_rows(key, org)
    kind = Anfs::KINDS.fetch(key)
    rows = store.rows(key).select { org.owns?(it.public_send(kind.id)) }
    key == "spaces" ? rows.reject { it.space == org.name } : rows
  end

  def catalog_rows(key, org) = Anfs::CatalogFilters.rows(key, org.name, store:, catalog:)

  # The kind's snapshot with only the organisation's rows (nil until it is first read; a failure as
  # it is); under: a space's id, only the spaces below it
  def org_snapshot(key, org, under: org.name)
    snapshot = store[key]
    return snapshot unless snapshot&.result&.ok?

    rows = org_rows(key, org)
    rows = rows.select { it.space.start_with?("#{under}/") } unless under == org.name
    result = snapshot.result.with(rows:)
    Anfs::Store::Snapshot.new(result:, changed_at: snapshot.changed_at)
  end

  # Its sub-spaces (the root's: every space of the organisation but the root), and their list's path
  # Add a space: /<space>/spaces/new, the ones it offers at or under it
  def org_spaces(route, org, id)
    route.get(true) do
      org_layout("Spaces", "org-spaces",
                 Views::Spaces.new(snapshot: org_snapshot("spaces", org, under: id),
                                   jobs: (jobs.latest("spaces") if may_act?), query: request.query_string,
                                   path: Anfs.place(id, "/spaces"), org:, add: Anfs.place(id, "/spaces/new")))
    end
    route.get("new") { org_layout("Add a space", "org-add", add_spaces(org, id, page: true)) }
  end

  # One of its spaces: the space's page (wsm show), its events beside what the plugins add. Its
  # crumbs are its path: the organisation, each space above it, then it (the list it was opened
  # from after the organisation, when it was)
  def org_space_page(org, id)
    result = rpc.cached { it.wsm.space.show(space: id) }
    return if missing?(result)

    parent = id.rpartition("/").first
    list = Anfs.place(parent, "/spaces")
    back = back_to(list)
    extra = [*sub_spaces(org, id), space_events(org, id)]
    org_layout(id, "org-space", space_content(id, result, back, trail: space_trail(org, id, back, list), list:, extra:))
  end

  # The spaces right under it, a section of its page (none: no section): [label, component, error]
  def sub_spaces(org, id)
    rows = org_rows("spaces", org).select { it.space.match?(%r{\A#{Regexp.escape(id)}/[^/]+\z}) }
    return [] if rows.empty?

    spaces = rows.map { [it, space_href(it.space)] }
    [["Spaces", Views::Org::SubSpaces.new(spaces:, all: "/#{id}/spaces"), nil]]
  end

  # A skill space id declares, in its organisation: the organisation, the space's path, the skill
  def org_skill_trail(id, name)
    org = organization
    segments = id == org.name ? [] : id.delete_prefix("#{org.name}/").split("/")
    [[org.name, org.path], *segments.each_index.map { |i| [segments[i], "/#{org.name}/#{segments[0..i].join("/")}"] },
     [name, nil]]
  end

  def space_trail(org, id, back, list)
    segments = id.delete_prefix("#{org.name}/").split("/")
    above = segments[0...-1].each_with_index.map { |seg, i| [seg, "/#{org.name}/#{segments[0..i].join("/")}"] }
    [[org.name, org.path], *([["Spaces", back]] unless back == list), *above, [segments.last, nil]]
  end

  # A space's events, a section of its page: [label, component, error]
  def space_events(org, id)
    ["Events", Views::Org::SpaceEvents.new(org:, space: id, events: space_log(org, id).all, now:), nil]
  end

  def space_id_of(space) = store.rows("spaces").find { it.space == space }&.id

  # Its events: the organisation's at the root, a sub-space's about it
  def org_events_routes(route, org, id)
    log = root?(org, id) ? org_log(org) : space_log(org, id)
    route.get(true) do
      org_layout("Events", "org-events", Views::Events.new(log:, params: query_lists, now:))
    end
    route.get(:event_id) do |event|
      next unless (entry = log.find(event))

      org_layout(entry.type, "org-events", Views::EventPage.new(entry:, back: back_to(Anfs.place(id, "/events"))))
    end
  end

  # A sub-space's events: about it (its path, or its id)
  def space_log(org, id)
    ids = [id, space_id_of(id)].compact
    OrgLog.new(entries: org_log(org).all.select { ids.include?(it.space) }, state: opts[:events].state)
  end

  def org_log(org)
    @org_log ||= begin
      ids = store.rows("spaces").select { org.owns?(it.space) }.filter_map(&:id)
      log = opts[:events]
      OrgLog.new(entries: log.all.select { org_event?(org, it, ids) }, state: log.state)
    end
  end

  def org_event?(org, entry, ids)
    space = entry.space.to_s
    return true if ids.include?(space) || (space != "machine" && org.owns?(space))

    entry.subject.to_s.include?("/") && org.owns?(entry.subject)
  end

  # A kind of its catalog; in a sub-space (containers), the ones it declares
  def org_catalog(org, key, id = org.name)
    rows = space_catalog_rows(key, org, id)
    error = (catalog.error(key) if Anfs::CatalogFilters.catalog?(key))
    note = ("Could not be read: #{error}" if error)
    org_layout(Anfs::CatalogFilters.label(key), "org-#{key}",
               Views::Org::Catalog.new(org:, key:, rows:, query: request.query_string, note:,
                                       path: Anfs.place(id, "/#{key}")))
  end

  def org_resource(org, key, name, id = org.name)
    return unless (row = space_catalog_rows(key, org, id).find { it.name == name })

    org_layout(name, "org-#{key}", resource_content(org, key, row, back_to(Anfs.place(id, "/#{key}"))))
  end

  # The catalog's rows of a kind: the organisation's; a sub-space's, those its space.yml names
  def space_catalog_rows(key, org, id)
    rows = catalog_rows(key, org)
    return rows if root?(org, id)

    declared = space_declared(id, key)
    rows.select { declared.include?(it.name) || declared.include?("#{org.name}/#{it.name}") }
  end

  # What space id's space.yml names of a kind (pcm.containers), from wsm show's sections
  def space_declared(id, key)
    return [] unless (block, field = DECLARED[key])

    result = rpc.cached { it.wsm.space.show(space: id) }
    return [] unless result.ok?

    Views::SpacePage.declared(result.rows, block, field)
  end

  def resource_content(org, key, row, back)
    case key
    when "blueprints" then Views::Org::Blueprint.new(org:, resource: row.record, back:)
    when "targets" then Views::Org::Target.new(org:, resource: row.record, back:)
    when "skills" then org_skill(org, row, back)
    when *catalog_keys then Views::Org::CatalogResource.new(org:, resource: row.record, back:)
    else
      action = Views::RowAction.for(kind: Anfs::KINDS.fetch(key), row: row.record, refresh: true,
                                    jobs: (jobs.latest(key) if may_act?))
      Views::Org::Resource.new(org:, key:, row:, back:, action:)
    end
  end

  # A skill's page (psm show), in the organisation
  def org_skill(org, row, back)
    result = psm_show(row.address)
    Views::SkillPage.new(trail: [[org.name, org.path], ["Skills", back], [row.name, nil]],
                         skill: (result.rows if result.ok?), error: (result unless result.ok?),
                         action: Views::RowAction.for(kind: Anfs::KINDS.fetch("skills"), row: row.record,
                                                      refresh: true, jobs: (jobs.latest("skills") if may_act?)))
  end

  # What an organisation's page follows (its page updates refresh it whole when one changes): its
  # Home every kind and plugin, a list its kind
  def org_keys(show)
    return add_keys if show == "org-add"

    ORG_WATCHES.fetch(show) do
      next [*Anfs::KINDS.keys, *plugins.map(&:key)] if show == "org"

      key = show.delete_prefix("org-")
      catalog_keys.include?(key) ? %w[sources] : [key]
    end
  end

  # The top bar's switcher: every organisation the ui can show, the one the page is in
  def switcher(org)
    Views::Org::Switcher.new(orgs: organizations.all, current: org, refused: organizations.refused,
                             admin: request.path == Anfs::ADMIN || request.path.start_with?("#{Anfs::ADMIN}/"))
  end
end
