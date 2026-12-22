# frozen_string_literal: true

# An organisation's pages (anfs-ky0g6), included in App: /<org> its Home, /<org>/spaces and a
# space, /<org>/events and an event, /<org>/<kind> its catalog (packages, containers, images,
# skills, blueprints, targets) and one of them, and a plugin's organisation pages (/<org>/items:
# Anfs::Plugin#organization_pages). Every read is the organisation's: its rows of the kinds the
# poller keeps (its namespace: Anfs::Organizations.owns?), its events (about its spaces and its
# resources), its catalog (anfs catalog list for blueprints and targets); a plugin's routes run with
# organization set and keep to it.
# The last organisation is remembered (a cookie) for /.
module OrganizationRoutes
  # The organisation the request is in, nil outside one (Admin, Help): a plugin's routes and paths
  # read it
  attr_reader :organization

  # Where an organisation's page refresh follows (the hub keys; page updates refresh it whole): by
  # its `show`
  ORG_WATCHES = { "org-spaces" => %w[spaces repos], "org-space" => %w[spaces repos], "org-events" => %w[events],
                  "org-blueprints" => %w[sources], "org-targets" => %w[sources] }.freeze

  # Its events: about one of its spaces (a space's path, or a space's id the Spaces kind has), or a
  # resource in its namespace (lgat/postgres)
  OrgLog = Data.define(:entries, :state) do
    def all = entries
    def find(id) = entries.find { it.id == id }
  end

  def organizations = opts[:organizations]

  # A plugin's path (/items/x) where this request is: its organisation's (/lgat/items/x), else
  # Admin's (/admin/items/x). Its path blocks give theirs so (Anfs::RouteNames::Mount)
  def place_path(path) = Anfs.place(organization, path)
  def catalog = opts[:catalog]

  # Where / goes: the organisation the cookie remembers, else the first, else Admin
  def root_path
    org = organizations.remembered(request.cookies[Anfs::Organizations::COOKIE])
    org ? org.path : Anfs::ADMIN
  end

  # The events list of the page's place (Views::Events.base): the organisation's, else Admin's
  def org_events_base = organization ? organization.path("events") : Views::Events::PATH

  # A space's page: in its organisation's pages when the request is in that organisation (its root
  # space is its Home, /<org>; another at /<org>/spaces/<path>), else Admin's
  def space_href(space)
    org = organization
    return "#{Views::Spaces::PATH}/#{space}" unless org&.owns?(space)
    return org.path if space == org.name

    org.path("spaces", space.delete_prefix("#{org.name}/"))
  end

  private

  def org_route(route, org)
    @organization = org
    remember(org)
    route.is { route.get { org_layout(org.name, "org", org_home(org)) } }
    route.on("spaces") { org_spaces(route, org) }
    route.on("events") { org_events_routes(route, org) }
    route.on(String) { |key| org_kind(route, org, key) }
  end

  # A plugin's organisation page (/<org>/items), else a kind of its catalog: the list, one of it
  def org_kind(route, org, key)
    found = plugins.at(key)
    return plugin_route(route, *found) if found && organization_page?(found.first, key)
    return unless Anfs::CatalogFilters::KINDS.include?(key)

    route.get(true) { org_catalog(org, key) }
    route.get(:org_name) { |name| org_resource(org, key, name) }
  end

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
  def org_home(org)
    spaces = org_rows("spaces", org).map { [it, space_href(it.space)] }
    Views::Org::Home.new(org:, needs: plugins.flat_map { it.needs_you(org.name) }, spaces:, counts: catalog_counts(org),
                         containers: catalog_rows("containers", org), events: org_log(org).all, now:,
                         root: root_space(org))
  end

  def catalog_counts(org) = Anfs::CatalogFilters::KINDS.to_h { [it, catalog_rows(it, org).size] }

  # The root space's page (wsm show <org>), without its own crumbs; nil when it has none
  def root_space(org)
    result = rpc.read { it.wsm.show(space: org.name) }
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

  # The kind's snapshot with only the organisation's rows (nil until it is first read; a failure as it is)
  def org_snapshot(key, org)
    snapshot = store[key]
    return snapshot unless snapshot&.result&.ok?

    result = snapshot.result.with(rows: org_rows(key, org))
    Anfs::Store::Snapshot.new(result:, changed_at: snapshot.changed_at)
  end

  def org_spaces(route, org)
    route.get(true) do
      org_layout("Spaces", "org-spaces",
                 Views::Spaces.new(snapshot: org_snapshot("spaces", org), jobs: (jobs.latest("spaces") if may_act?),
                                   query: request.query_string, path: org.path("spaces")))
    end
    route.get(:space) { |rest| org_space_page(org, "#{org.name}/#{rest}") }
  end

  # One of its spaces: the space's page (wsm show), its events beside what the plugins add
  def org_space_page(org, id)
    result = rpc.read { it.wsm.show(space: id) }
    return if missing?(result)

    back = back_to(list = org.path("spaces"))
    trail = [[org.name, org.path], ["Spaces", back], [id, nil]]
    org_layout(id, "org-space", space_content(id, result, back, trail:, list:, extra: [space_events(org, id)]))
  end

  # A space's events, a section of its page: [label, component, error]
  def space_events(org, id)
    events = org_log(org).all.select { [id, space_id_of(id)].compact.include?(it.space) }
    ["Events", Views::Org::SpaceEvents.new(org:, space: id, events:, now:), nil]
  end

  def space_id_of(space) = store.rows("spaces").find { it.space == space }&.id

  def org_events_routes(route, org)
    route.get(true) do
      org_layout("Events", "org-events", Views::Events.new(log: org_log(org), params: query_lists, now:))
    end
    route.get(:event_id) do |id|
      next unless (entry = org_log(org).find(id))

      org_layout(entry.type, "org-events", Views::EventPage.new(entry:, back: back_to(org.path("events"))))
    end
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

  def org_catalog(org, key)
    rows = catalog_rows(key, org)
    error = (catalog.error(key) if Anfs::Catalog.kind?(key))
    note = ("Could not be read: #{error}" if error)
    org_layout(Anfs::CatalogFilters.label(key), "org-#{key}",
               Views::Org::Catalog.new(org:, key:, rows:, query: request.query_string, note:))
  end

  def org_resource(org, key, name)
    return unless (row = catalog_rows(key, org).find { it.name == name })

    org_layout(name, "org-#{key}", resource_content(org, key, row, back_to(org.path(key))))
  end

  def resource_content(org, key, row, back)
    case key
    when "blueprints" then Views::Org::Blueprint.new(org:, resource: row.record, back:)
    when "targets" then Views::Org::Target.new(org:, resource: row.record, back:)
    when "skills" then org_skill(org, row, back)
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
    ORG_WATCHES.fetch(show) { show == "org" ? [*Anfs::KINDS.keys, *plugins.map(&:key)] : [show.delete_prefix("org-")] }
  end

  # The top bar's switcher: every organisation the ui can show, the one the page is in
  def switcher(org)
    Views::Org::Switcher.new(orgs: organizations.all, current: org, refused: organizations.refused,
                             admin: request.path == Anfs::ADMIN || request.path.start_with?("#{Anfs::ADMIN}/"))
  end
end
