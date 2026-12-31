# frozen_string_literal: true

require "roda"
require "phlex"
require "securerandom"

require_relative "lib/anfs"
require_relative "views/anfs_menu"
require_relative "views/about"
require_relative "views/layout"
require_relative "views/overview"
require_relative "views/events"
require_relative "views/help_pages"
require_relative "views/skills"
require_relative "views/tracked_file"
require_relative "views/spaces"
require_relative "views/organization"
require_relative "views/organization_home"
require_relative "views/organization_spaces"
require_relative "views/notifications"
require_relative "views/settings_group"
require_relative "views/update_banner"
require_relative "views/recordings"
require_relative "views/recording_consent"
require_relative "organization_routes"
require_relative "recording_routes"

class App < Roda
  include OrganizationRoutes
  include RecordingRoutes

  # The toolkit (anfs-ui-kit): the Roda conventions, the guards, the static files, the page updates,
  # the plugins' routes, the restart, Telemetry (lib/anfs/ui_kit/roda.rb in vendor/anfs-ui-kit)
  plugin :anfs_ui_kit
  HOSTS = Anfs::UIKit.hosts
  TURBO_STREAM = Anfs::UIKit::TURBO_STREAM
  Watch = Anfs::UIKit::Watch

  opts[:store] = Anfs::Store.new
  opts[:hub] = Anfs::Hub.new
  # Reads a page makes beyond the polled lists (a skill's page: psm show), through the toolkit API;
  # the models' (rpc.models: wim's items list and an item's page) too. What anfsd keeps by store
  # version is never kept here (Anfs::KeptByVersion)
  opts[:rpc] = Anfs::KeptByVersion.install(Anfs::RPC.new)
  kept = Anfs::KeptByVersion.of(opts[:rpc])
  opts[:jobs] = Anfs::Jobs.new(hub: opts[:hub])
  # What the bus delivered lately (the poller's, from config.ru), and whether it is reachable.
  opts[:events] = Anfs::EventLog.new
  opts[:bus_status] = Anfs::BusStatus.new(hub: opts[:hub])
  # Other packages' pages (_ANFS_UI_PLUGINS, pcm's plugins: ui.plugin), their views reloaded in
  # development as the ui's are
  opts[:plugins] = Anfs::Plugins.new(reloader: defined?(Unreloader) ? Unreloader : nil,
                                     rpc: Anfs::KeptByVersion.install(Anfs::RPC.new, kept:))
  # The collections (anfs-0ha10): Admin's menu by the layers' door packages, each with its
  # overview; what `anfs ui` told it at its start (none in the container: the menu as it was)
  opts[:collections] = Anfs::Collections.from_env
  # The organisations declared on this machine (anfs organization list): the first level of the
  # pages (/<org>/..., anfs-ky0g6)
  opts[:organizations] = Anfs::Organizations.new(rpc: opts[:rpc])
  # The document stores' rules, as dsm declares them (dsm store list --json's rules): an event's
  # values that are ids (sagebrush, anfs-89xei, Q5 d)
  opts[:stores] = Anfs::Stores.new(rpc: opts[:rpc])
  # The kinds register and the resources of the kinds the ui has no page of its own for, read in
  # place (anfs kind list, anfs catalog list <kind>: blueprints, targets, people, ...)
  opts[:catalog] = Anfs::Catalog.new(rpc: opts[:rpc])
  # Whether app.rb and lib/ on disk are still what this process started with: if not, every page
  # says to restart it (the views reload; those do not)
  opts[:stale] = Anfs::Stale.new
  # The banner's Restart (anfs-zpilh): pcm down ui, then pcm up ui, detached on the host
  opts[:restart] = Anfs::Restart.new
  # Help (anfs-nqwgb 6): core's docs as installed (compose.yml mounts them read-only),
  # their pages' links to the source's origin from the Sources row
  opts[:help] = Anfs::Help.new(store: opts[:store])
  # Recordings (stencil, anfs-60csf): a consenting browser's sessions, in the ui's state
  # (ANFS_UI_RECORDING=0: none, and no page)
  opts[:recordings] = Anfs::Recordings.new
  symbol_matcher(:recording_id, /(#{Anfs::Recordings::ID})/)
  # About anfs (the top bar's logo): the release, the docs', the ui's and anfsd's versions
  opts[:about] = Anfs::About.new(help: opts[:help], ui_version: -> { opts[:stale]&.started_version })
  # An event's id (a UUIDv7, any UUID read), a kind's row (its subject, and with its verb after it):
  # the routes' matchers, and their paths
  symbol_matcher(:event_id, /([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/)
  symbol_matcher(:row, /(#{Anfs::ROW_SUBJECT})/)
  symbol_matcher(:row_verb, %r{(#{Anfs::ROW_SUBJECT})/(#{Anfs::ROW_VERB})})
  # Events, the list of the page's place (an organisation's, else Admin's), and an event's page, with
  # the list it was opened from (Anfs::Back)
  path(:events) { org_events_base }
  path(:event) { |id, back: nil| Anfs::Back.link("#{org_events_base}/#{id}", back) }
  # A document of Help (word segments only: no dot, so no way out of docs/), its page
  symbol_matcher(:doc, /(#{Anfs::Help::SLUG})/)
  path(:help_doc) { |slug = nil| Anfs::Help.path(slug) }
  # A skill's page (its address: psm's skill), with the list it was opened from
  path(:skill) { |address, back: nil| Anfs::Back.link("#{Anfs::ADMIN}/skills/#{address}", back) }
  # A space's page (its id: wsm's space, a path of any depth; no segment of it is skills, which
  # starts its skills' paths), and a skill it declares (its name), with the list it was opened from
  SPACE_ID = %r{[a-z0-9][\w.-]*(?:/(?!skills(?:/|\z))[\w.-]+)*}
  symbol_matcher(:space, /(#{SPACE_ID})/)
  symbol_matcher(:space_skill, /([\w.@+-]+)/)
  # (in the organisation's pages when the request is in it: OrganizationRoutes#space_href)
  path(:space) { |space, back: nil| Anfs::Back.link(space_href(space), back) }
  path(:space_skill) { |space, skill, back: nil| Anfs::Back.link("#{space_href(space)}/skills/#{skill}", back) }
  # A source's or a space's repository's tracked path (anfs-sgokm): /<org>/sources/<label>/<path>,
  # /<org>/<space path>/repos/<repo>/<path>: the clone's name (one segment), then the path in it, as
  # sent (percent-encoded: OrganizationRoutes#tracked unescapes it; what is served is anfs file show's)
  symbol_matcher(:tracked, %r{([A-Za-z0-9][\w.-]*)(?:/(.*))?})
  # A resource's name in an organisation's catalog (/<org>/packages/ruby)
  symbol_matcher(:org_name, /([a-z0-9][\w.@+-]*)/)

  # The kinds whose page is the shared list page (Views::ListPage, anfs-ewljy), not a Panel: the
  # page is refreshed whole as its list changes, and a row's action answers with that refresh
  LIST_PAGES = %w[skills spaces].freeze
  # The most a push controller's JSON body may be (an endpoint, two keys, a label: Notifications)
  JSON_MAX = 8192
  # The pages refreshed whole, and the hub keys each follows: the list pages, and a space's page
  # (its repositories are another kind's)
  WHOLE_PAGES = LIST_PAGES.to_h { [it, [it]] }.merge("space" => %w[spaces repos]).freeze

  # A command's page is under Events (anfs-pl69r: commands are events)
  Views::JobPanel.list = ["Events", Views::Events::PATH]

  # The plugins' matchers and paths, Roda's from here on (and a plugin's again when it reloads)
  opts[:plugins].mount(self)

  # Every kind's path, from one loop over the kinds register (anfs-54g1f; Anfs::RecordPaths):
  # <noun>_path(param) and path(record), placed where the request is; a name a plugin declares is
  # its own. At boot (config.ru), before the app is frozen; the tests give the fake register's
  def self.record_paths!(kinds = nil)
    unless kinds
      kinds, error = Anfs::Register.read(opts[:rpc])
      warn "anfs-ui: the kinds register could not be read (#{error}): no kind's path" if error
    end
    Anfs::RecordPaths.mount(self, kinds)
  end

  route do |r|
    check_host_authorization!
    # Development: a plugin whose plugin.rb or lib/ changed is loaded again
    plugins.refresh
    # The styles, the static files, a plugin's assets, the page updates, the restart, Telemetry
    # (/admin/telemetry): the toolkit's
    kit_routes(r)
    # A page's frame read beside its content, not after it (App#layout_reads)
    @layout_reads = layout_reads_started if page_request?

    # The organisation last visited (a cookie), else the first; with none, Admin
    r.root { r.redirect(root_path) }
    # New organization: anfs-fdmwe's form, to come
    r.get("new") { layout("New organization", "new", Views::Org::New.new, updates: false) }
    # About anfs's lazy frame (Views::About): the versions, read when the popover first opens
    r.get "about" do
      response["cache-control"] = "no-store"
      Views::About.new(versions: opts[:about].current)
    end

    # Help: core's docs (anfs-nqwgb 6); nil, a 404, for a document docs/ does not hold
    r.on "help" do
      r.get(true) { layout(Views::HelpPages::TITLE, "help", Views::HelpPages::Index.new(help:), updates: false) }
      # a document, else a section of the contents (its home page: anfs-a4jut)
      r.get(:doc) do |slug|
        if (doc = help[slug])
          layout(doc.title, "help", Views::HelpPages::Page.new(help:, doc:), updates: false)
        elsif (section = help.section(slug))
          layout(section.title, "help", Views::HelpPages::SectionPage.new(help:, section:), updates: false)
        end
      end
    end

    # A command run from here and its output, linked from its row, Home and a plugin's flash. The
    # list of them is gone (anfs-pl69r: commands are events): /commands goes to Events. /jobs is
    # agm's (its plugin's Jobs, anfs-61j5z): Activity's old /jobs redirect is gone
    r.on "commands" do
      r.get(true) { r.redirect(Views::Events::PATH, 301) }
      r.get(String) { |id| page("Command", "job:#{id}") }
    end

    # Admin (anfs-ky0g6), what belongs to no organisation: its Home (every kind at a glance: what
    # needs you), the event log (anfs-krb5q) and one event, Skills (anfs-ewljy), Spaces
    # (anfs-iaonu: a space's page, a skill it declares, not psm's: its own, in the space's
    # directory), the plugins' pages over every organisation (/admin/items), and every other kind's page
    r.on "admin" do
      r.is { r.get { page("Admin", "overview") } }
      # System was the machine's page (the node, Tailscale, packages): the fleet ui's now
      # (anfs-k61py), at _ANFS_UI_FLEET_URL when it is set, else Admin; its Telemetry is Admin's
      # again (/admin/telemetry: a page 301, a trial's post 308, still a post)
      r.on "system" do
        r.get(true) { r.redirect(fleet_url || Anfs::ADMIN) }
        r.on "telemetry" do
          r.get(true) { r.redirect(Views::Telemetry.path, 301) }
          r.post(%w[test-error test-slow]) { |trial| r.redirect("#{Views::Telemetry.path}/#{trial}", 308) }
        end
      end
      # A collection's overview (anfs-0ha10): its tiles, from its door package's reads, and what is in it
      r.get "collections", String do |key|
        next unless (collection = collections[key])

        layout(collection.label, "collection-#{key}", collection_page(collection), updates: false)
      end
      # Notifications (anfs-k8nhl): this host's push, anfs notification send's web-push channel; the push
      # controller's JSON writes (POST its subscription, DELETE its endpoint), a row's Remove
      r.on "notifications" do
        r.get(true) { layout(Views::Notifications::TITLE, "notifications", notifications_page, updates: false) }
        r.on "subscriptions" do
          r.post(true) { subscribe! }
          r.delete(true) { unsubscribe!(Views::Notifications.id_of(json_body["endpoint"])) }
          r.delete(/(\h{12})/) { |id| unsubscribe!(id, refresh: true) }
        end
      end
      r.on "recordings" do
        recording_routes(r) if recordings.enabled?
      end
      r.on "events" do
        r.get(true) { layout("Events", "events", events_page) }
        r.get(:event_id) { |id| event_page(id) }
      end
      r.on "skills" do
        r.get(true) { layout("Skills", "skills", skills_page) }
        r.get(:row) { |address| skill_page(address) }
        kind_writes(r, Anfs::KINDS.fetch("skills"))
      end
      r.on "spaces" do
        r.get(true) { layout("Spaces", "spaces", spaces_page) }
        r.get(:space, "skills", :space_skill) { |space, name| space_skill_page(space, name) }
        r.get(:space) { |space| space_page(space) }
        kind_writes(r, Anfs::KINDS.fetch("spaces"))
      end
      # A plugin's pages over every organisation's (Items, Documents: /admin/items), else a kind's
      r.on String do |key|
        route_segment(key) if plugins.at(key) || Anfs::KINDS[key]
        next plugin_route(r, *plugins.at(key)) if plugins.at(key)
        next unless (kind = Anfs::KINDS[key])

        r.get(true) { page(kind.label, key) }
        kind_writes(r, kind)
      end
    end

    # An organisation's pages
    r.on String do |key|
      next unless (org = organizations[key])

      org_route(r, org)
    end
  end

  private

  # The fleet ui's address (its System page), when this machine has one
  # The fleet's ui (_ANFS_UI_FLEET_URL), an http(s) URL only; else nil
  def fleet_url = ENV.fetch("_ANFS_UI_FLEET_URL", "").then { it.match?(%r{\Ahttps?://\S+\z}) ? it : nil }

  def help = opts[:help]
  def collections = opts[:collections]

  # A collection's page: its dashboard's figures (each a read of the toolkit API, at once), its
  # section's entries but its overview
  def collection_page(collection)
    nav = plugin_nav
    figures = Anfs::Dashboard.new(collection:, rpc:, plugins: nav.plugins_in(collections, collection.key)).figures
    Views::CollectionPage.new(collection:, figures:, entries: collection_entries(nav, collection))
  end

  def collection_entries(nav, collection)
    menu = Views::AnfsMenu.new(nav:, show: "collection-#{collection.key}", collections:)
    menu.sections.find { it.key == collection.key.to_sym }&.entries.to_a.drop(1)
  end

  def rpc = opts[:rpc]
  def bus = opts[:bus_status].current

  # Notifications: anfs notification show (push ready, the host's public key) and its subscriptions, at once
  def notifications_page
    show, list = Anfs::Concurrent.map(%w[anfs.notification.show anfs.subscription.list]) { rpc.call(it) }
    Views::Notifications.new(show:, list:, may_act: may_act?)
  end

  # The request's JSON object, {} for none or anything else
  def json_body
    @json_body ||= begin
      text = request.body.read(JSON_MAX + 1).to_s
      parsed = text.bytesize > JSON_MAX ? {} : JSON.parse(text)
      parsed.is_a?(Hash) ? parsed : {}
    rescue JSON::ParserError
      {}
    end
  end

  # The push controller's subscription, written through the toolkit API (anfs subscription
  # create): guarded as every write (may act, same origin, the CSRF token); its id, else why not
  def subscribe!
    refuse(403) unless may_act? && same_origin?
    check_csrf!
    params = %w[endpoint p256dh auth label].to_h { [it, json_body[it].to_s] }
    refuse(400) if params.values_at("endpoint", "p256dh", "auth").any?(&:empty?)

    answer(rpc.call("anfs.subscription.create", params.merge("yes" => true)), 201)
  end

  # Stop notifying one (anfs subscription remove): the push controller's (JSON) or a row's
  # Remove (refresh: the page, morphed)
  def unsubscribe!(id, refresh: false)
    refuse(403) unless may_act? && same_origin?
    check_csrf!
    result = rpc.call("anfs.subscription.remove", { "id" => id, "yes" => true })
    return answer(result, 200) unless refresh

    response["content-type"] = TURBO_STREAM
    PageUpdates::REFRESH
  end

  # A JSON answer: {"ok": true} with the status, else {"error": ...} and 422
  def answer(result, status)
    response["content-type"] = "application/json"
    response.status = result.ok? ? status : 422
    JSON.generate(result.ok? ? { ok: true } : { error: result.error.to_s })
  end

  # params: the page's query (a long list's page, per, filter: Anfs::Pager), the same from the page
  # and from its page updates (the layout puts the page's query on the updates' address)
  def watch(show, params = {})
    case show
    when "overview" then watch_overview
    when "events" then watch_events(params)
    when /\Ajob:(\h+)\z/ then watch_job(show, Regexp.last_match(1), params)
    when /\Aplugin:([a-z0-9-]+)\z/ then watch_plugin(show, Regexp.last_match(1))
    when Views::UpdateBanner::ID then watch_update_banner(params["back"])
    when *WHOLE_PAGES.keys, "org", /\Aorg-[a-z][a-z-]*\z/ then whole_page(show) # org-report-definitions
    else watch_kind(Anfs::KINDS[show], params)
    end
  end

  # The banner over every page when a set of updates is ready (anfs-x3638): drawn again on an
  # upgrade.* event (the poller's Anfs::Updates::KEY) and when a command run from Settings ends
  # (back: the page's path, its Later's way back)
  def watch_update_banner(back)
    return unless (settings = Anfs::Updates.plugin(plugins))

    Watch.new(Views::UpdateBanner::ID, [Anfs::Updates::KEY, settings.key],
              -> { update_banner(Anfs::Updates.state(plugins), back) })
  end

  def update_banner(state, back = request.path)
    back = nil unless back.to_s.match?(%r{\A/(?![/\\])})
    Views::UpdateBanner.new(state:, later: request.cookies[Anfs::Updates::LATER_COOKIE], may_act: may_act?,
                            csrf: csrf_token, back:)
  end

  # A page refreshed whole (a morph at its own address) when what it follows changes: a list page, a
  # space's, an organisation's (OrganizationRoutes#org_keys)
  def whole_page(show) = Watch.new(nil, WHOLE_PAGES[show] || org_keys(show), nil)

  # Every kind, the bus, the commands' ends and the plugins' (what waits on you); not the events or
  # the jobs' output, which change far more often. (Where the ui is on the tailnet is the fleet
  # ui's now: anfs-k61py.)
  def watch_overview
    dismissed = Anfs::Banners.dismissed(request.cookies[Anfs::Banners::COOKIE])
    Watch.new("overview", [*Anfs::KINDS.keys, "bus", "jobs", *plugins.map(&:key)],
              -> { overview(dismissed) })
  end

  # Home; dismissed: the banner ids this browser dismissed (Views::Banner)
  def overview(dismissed)
    Views::Overview.new(store:, bus:, plugin_failures: plugins.failures, jobs: jobs.all, fleet: fleet_url,
                        hub: help.contents,
                        needs: Anfs::Concurrent.map(plugins, &:needs_you).flatten(1),
                        banners: plugins.flat_map(&:banners), dismissed:)
  end

  # Refreshed whole (a morph at its own address, as a plugin's page): its filters are in its frame's
  # URL, which the updates' address does not follow
  def watch_events(_params) = Watch.new(nil, %w[events], nil)

  # now: opts[:now] (a spec's clock), else the time
  def events_page
    Views::Events.new(log: opts[:events], params: query_lists, now: opts[:now]&.call || Time.now)
  end

  # The query with a repeated key's values as one comma list (domain=a&domain=b: "a,b"), as the
  # sidebar's checkboxes send them: Rack's request.GET keeps only the last (anfs-wcnh2)
  def query_lists
    Rack::Utils.parse_query(request.query_string).transform_values { it.is_a?(Array) ? it.join(",") : it.to_s }
  end

  # Nil, and so a 404, for an event the log does not hold
  def event_page(id)
    return unless (entry = opts[:events].find(id))

    list = Views::Events::PATH
    back = Anfs::Back.path(request.params[Anfs::Back::KEY], allowed: [list], fallback: list)
    layout(entry.type, "events", Views::EventPage.new(entry:, back:))
  end

  # Skills' list: the kind's rows; its actions when this viewer may act
  def skills_page
    Views::Skills.new(snapshot: store["skills"], jobs: (jobs.latest("skills") if may_act?),
                      query: request.query_string)
  end

  # One skill: psm show (through the toolkit API), the way back to the list it was opened from.
  # Nil, and so a 404, for one psm has no record of.
  def skill_page(address)
    result = psm_show(address)
    return if !result.ok? && result.error.to_s.include?("not installed")

    skill = result.rows if result.ok?
    name = skill&.name || address
    content = Views::SkillPage.new(trail: [["Skills", list_back(Views::Skills::PATH)], [name, nil]], skill:,
                                   error: (result unless result.ok?), action: row_action("skills", address))
    layout(name, "skills", content)
  end

  def psm_show(address) = rpc.cached { it.psm.skill.show(skill: address) }

  # Spaces' list: the kind's rows (with their coordinator); its actions when this viewer may act
  def spaces_page
    Views::Spaces.new(snapshot: store["spaces"], jobs: (jobs.latest("spaces") if may_act?),
                      query: request.query_string)
  end

  # One space: wsm show (through the toolkit API), its row's coordinator and action, the way back
  # to the list it was opened from. Nil, and so a 404, for one wsm does not define.
  def space_page(id)
    result = rpc.cached { it.wsm.space.show(space: id) }
    return if missing?(result)

    layout(id, "space", space_content(id, result, list_back(Views::Spaces::PATH)))
  end

  # A space's page: wsm show's object (or its failure), its row's coordinator, action and fix, its
  # repositories as the Repositories kind has them, the plugins' sections
  # page: trail (the crumbs: an organisation's start with it), list (the list's plain path) and extra
  # (sections of the ui's own after the plugins': an organisation's, the space's events)
  def space_content(id, result, back, **page)
    space = (result.rows if result.ok?)
    Views::SpacePage.new(trail: page.fetch(:trail) { [["Spaces", back], [id, nil]] }, space:,
                         row: store.rows("spaces").find { it.space == id }, error: (result unless result.ok?),
                         action: row_action("spaces", id), fix: row_action("spaces", id, fix: true),
                         repos: space_repos, sections: space_sections(space, page.fetch(:extra, [])),
                         back: (back unless back == page.fetch(:list, Views::Spaces::PATH)))
  end

  # What the plugins add to a space's page, then extra (none for a space that could not be read):
  # each plugin's read at once (Anfs::Concurrent)
  def space_sections(space, extra)
    space ? Anfs::Concurrent.map(plugins) { it.space_sections(space) }.flatten(1) + extra : []
  end

  # The Repositories kind's rows by id and their latest jobs (nil for a viewer who may not act): a
  # space's repositories with the Repositories page's status and action
  def space_repos
    { rows: store.rows("repos").to_h { [it.repository, it] }, jobs: (jobs.latest("repos") if may_act?) }
  end

  # A skill a space declares: wsm skill show, on the skill's page (Spaces › space › skill). Nil, and
  # so a 404, for one the space does not declare.
  def space_skill_page(space, name)
    result = rpc.cached { it.wsm.skill.show(skill: "#{space}/#{name}") }
    return if missing?(result)

    # in its organisation: the space's crumbs (its path), then the skill
    trail = organization ? org_skill_trail(space, name) : admin_skill_trail(space, name)
    content = Views::SkillPage.new(trail:, skill: (result.rows if result.ok?), error: (result unless result.ok?),
                                   command: "wsm skill show")
    layout(name, organization ? "org-space" : "spaces", content)
  end

  def admin_skill_trail(space, name)
    back = list_back(Views::Spaces::PATH)
    [["Spaces", back], [space, space_path(space, back: (back unless back == Views::Spaces::PATH))], [name, nil]]
  end

  # A read that found nothing (the tools' exit 1, EX_NOTFOUND): a 404, not a failure to show
  def missing?(result) = !result.ok? && result.exit_code == 1

  # The list a show page was opened from, as it was (Anfs::Back): only that list, else its plain path
  def list_back(path) = Anfs::Back.path(request.params[Anfs::Back::KEY], allowed: [path], fallback: path)

  # A show page's action, as its kind's list offers it for the row (none for a viewer who may not
  # act); fix: true, the kind's fix instead (Kind#fix: what puts its status right)
  def row_action(key, id, fix: false)
    kind = Anfs::KINDS.fetch(key)
    row = store.rows(key).find { it.public_send(kind.id) == id }
    Views::RowAction.for(kind:, row:, jobs: (jobs.latest(key) if may_act?), fix:)
  end

  def watch_job(show, id, _params = {})
    Watch.new("job-#{id}", [show], -> { Views::JobPanel.new(job: jobs[id]) }) if jobs[id]
  end

  def watch_kind(kind, params = {})
    return unless kind

    latest = -> { jobs.latest(kind.key) if may_act? }
    Watch.new("panel-#{kind.key}", [kind.key],
              -> { Views::Panel.new(kind:, snapshot: store[kind.key], jobs: latest.call, params:) })
  end

  # Nil, and so a 404, for something that cannot be shown.
  def page(title, show)
    return unless (watch = watch(show, request.GET))

    content = watch.content.call
    if (kind = Anfs::KINDS[show])
      content = Views::KindPage.new(kind:, panel: content, query: request.params["q"].to_s)
    end
    layout(title, show, content)
  end

  # updates: false for a page nothing changes (Help's): no page updates; org: the organisation it
  # is in (its rail and places). The recording's consent, its ask and a full load for Recordings'
  # pages: RecordingRoutes
  def layout(title, show, content, updates: true, org: organization)
    update, stale = layout_reads
    content = with_recording_ask(show, with_update_banner(show, content, update))
    Views::Layout.new(title:, show:, nonce: page_nonce, content:, bus:,
                      nav: plugin_nav, query: request.query_string, stale:, updates:,
                      hub: help.contents, org:, switcher: switcher(org), space: sub_space(org),
                      catalog: (org_catalog_keys if org), collections:, update:, recording: page_recording,
                      reload: @full_load)
  end

  # What every page's frame reads, at once (one after another, 6-9 s of a cold page: jersey
  # anfs-6deiy): the updates' state, the stale banner (the versions, a restart's record) and each
  # plugin's count in the rail (Anfs::Plugin#count keeps it, so the rail drawn after reads none).
  # A page asked for by a browser has them read from its start, beside its content
  # (layout_reads_started). [update, stale]
  def layout_reads = @layout_reads ? @layout_reads.value : layout_reads_now

  # A GET of a whole page (a browser's: text/html, not a Turbo frame's part)
  def page_request?
    request.get? && request.get_header("HTTP_ACCEPT").to_s.include?("text/html") &&
      !request.get_header("HTTP_TURBO_FRAME")
  end

  # layout_reads_now in a thread of the request's trace; its value raises what it raised
  def layout_reads_started
    context = Anfs::Concurrent.trace_context
    Thread.new { Anfs::Concurrent.in_context(context) { layout_reads_now } }.tap { it.report_on_exception = false }
  end

  def layout_reads_now
    counted = plugins.flat_map { |plugin| plugin.navs.select(&:count).map { [plugin, it] } }
    update, stale, = Anfs::Concurrent.all(-> { Anfs::Updates.state(plugins) }, -> { stale_banner },
                                          -> { Anfs::Concurrent.map(counted) { |plugin, nav| plugin.count(nav) } })
    [update, stale]
  end

  # Every page's content under the updates banner (and its page updates), but Settings' own, which
  # says it in its Status row; none when the settings plugin is not loaded
  def with_update_banner(show, content, update)
    settings = Anfs::Updates.plugin(plugins)
    return content if settings.nil? || show == settings.key

    Views::UpdateBanner::Around.new(banner: update_banner(update), content:)
  end

  # The space under org's root the request is in (anfs/technical), nil at the root or outside one
  def sub_space(org) = (space if org && space != org.name)

  def plugin_nav = Views::PluginNav.new(plugins:, path: request.path)

  # What a row's action answers: its panel, rendered as the page it was posted from showed it; a list
  # page's, the page refreshed (a morph, at its own address), as its page updates do
  def acted(kind)
    return PageUpdates::REFRESH if LIST_PAGES.include?(kind.key) || request.params["refresh"] == "1"

    Views::PageUpdate.new(target: "panel-#{kind.key}", content: watch_kind(kind, back_params).content.call)
  end

  # The page an action was posted from (a form's refresh=1: a page that is refreshed whole, as a
  # space's, whatever the kind): its query (the page and filter it showed), which the row's
  # form sends as back= (no referer: the policy is no-referrer)
  def back_params = Rack::Utils.parse_query(request.params["back"].to_s)
end
