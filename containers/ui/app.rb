# frozen_string_literal: true

require "roda"
require "phlex"
require "securerandom"
require "socket"

require_relative "lib/anfs"
require_relative "views/components"
require_relative "views/pager"
require_relative "views/sorting"
require_relative "views/filter_sidebar"
require_relative "views/list_page"
require_relative "views/crumbs"
require_relative "views/markdown"
require_relative "views/failure"
require_relative "views/plugin_nav"
require_relative "views/rail"
require_relative "views/stale_banner"
require_relative "views/about"
require_relative "views/telemetry"
require_relative "views/layout"
require_relative "views/phone"
require_relative "views/banner"
require_relative "views/overview"
require_relative "views/panel"
require_relative "views/jobs"
require_relative "views/events"
require_relative "views/help_pages"
require_relative "views/row_action"
require_relative "views/skills"
require_relative "views/spaces"
require_relative "views/organization"
require_relative "views/organization_home"
require_relative "page_updates"
require_relative "plugin_routes"
require_relative "organization_routes"

class App < Roda
  include PluginRoutes
  include OrganizationRoutes

  # A page on any website can make the browser call localhost. Answering only
  # to our own names stops it reading the inventory through DNS rebinding.
  HOSTS = [
    "localhost", "127.0.0.1", "[::1]", Socket.gethostname, "#{Socket.gethostname.delete_suffix(".local")}.local",
    *Socket.ip_address_list.reject(&:ipv6?).map(&:ip_address), *ENV.fetch("ANFS_UI_HOSTS", "").split(",")
  ].uniq.freeze

  LOOPBACK = ["127.0.0.1", "::1"].freeze
  TURBO_STREAM = "text/vnd.turbo-stream.html; charset=utf-8"

  # What one page shows and the page updates keep current: the DOM id, the
  # hub keys it depends on (nil for all), and how to build it.
  Watch = Data.define(:target, :keys, :content)

  opts[:store] = Anfs::Store.new
  opts[:hub] = Anfs::Hub.new
  # Reads a page makes beyond the polled lists (a skill's page: psm show), through the toolkit API
  opts[:rpc] = Anfs::RPC.new
  opts[:jobs] = Anfs::Jobs.new(hub: opts[:hub])
  # What the bus delivered lately (the poller's, from config.ru), and whether it is reachable.
  opts[:events] = Anfs::EventLog.new
  opts[:bus_status] = Anfs::BusStatus.new(hub: opts[:hub])
  # Other packages' pages (ANFS_UI_PLUGINS, pcm's plugins: ui.plugin), their views reloaded in
  # development as the ui's are
  opts[:plugins] = Anfs::Plugins.new(reloader: defined?(Unreloader) ? Unreloader : nil)
  # The organisations declared on this machine (anfs organization list): the first level of the
  # pages (/<org>/..., anfs-ky0g6)
  opts[:organizations] = Anfs::Organizations.new(rpc: opts[:rpc])
  # The kinds register and the resources of the kinds the ui has no page of its own for, read in
  # place (anfs catalog kinds, anfs catalog list <kind>: blueprints, targets, people, ...)
  opts[:catalog] = Anfs::Catalog.new(rpc: opts[:rpc])
  # Where this ui is on the tailnet (tsm serve list, through the toolkit API): System's "Open on
  # your phone", and a line on Home
  opts[:tailnet] = Anfs::Tailnet.new(hub: opts[:hub])
  # Whether app.rb and lib/ on disk are still what this process started with: if not, every page
  # says to restart it (the views reload; those do not)
  opts[:stale] = Anfs::Stale.new
  # The banner's Restart (anfs-zpilh): pcm down ui, then pcm up ui, detached on the host
  opts[:restart] = Anfs::Restart.new
  # Help (anfs-nqwgb 6): core's docs as installed (compose.yml mounts them read-only),
  # their pages' links to the source's origin from the Sources row
  opts[:help] = Anfs::Help.new(store: opts[:store])
  # About anfs (the top bar's logo): the release, the docs', the ui's and anfsd's versions
  opts[:about] = Anfs::About.new(help: opts[:help], ui_version: -> { opts[:stale]&.started_version })
  # There is no login. Running commands is for whoever is sitting at this
  # machine, unless this says other machines may too.
  opts[:remote_actions] = ENV["ANFS_UI_REMOTE_ACTIONS"] == "1"
  # In the container every request comes from podman's forwarder, never loopback, so the
  # address it is published on decides instead: published on loopback, only this machine
  # reaches it. Unset on the host (bundle exec puma), where REMOTE_ADDR is real.
  opts[:local_only] = LOOPBACK.include?(ENV.fetch("ANFS_UI_BIND", nil))

  plugin :heartbeat, path: "/up"
  # The request log, with telemetry on (Anfs::Telemetry: a line per request, to stdout and through
  # OpenTelemetry's logger bridge to VictoriaLogs, with the request's trace id); not the heartbeat
  # nor the page updates, as the traces
  # (the filter first: it loads common_logger again without arguments, which would drop method:)
  def self.request_log(logger)
    plugin(:filter_common_logger) { |_| !Anfs::Telemetry::UNTRACED.include?(request.path) }
    plugin :common_logger, logger, method: :info
  end
  (request_logger = Anfs::Telemetry.request_logger) && request_log(request_logger)
  # The Roda conventions (anfs's standard "Roda apps"): PATCH and DELETE on a resource, ids by name
  # (symbol_matchers), URLs from one definition (path), params typed and checked (typecast_params). A
  # plugin's matchers and paths are registered here (Anfs::Plugins#mount, below).
  plugin :all_verbs
  plugin :symbol_matchers
  plugin :path
  plugin :typecast_params
  # Each match names the request's span by its route's pattern (Anfs::Telemetry::Route, anfs-d0ple)
  plugin :match_hook_args
  include Anfs::Telemetry::Route

  add_match_hook { |matchers, captures| route_matched(matchers, captures) }
  # A write a plugin's route maps onto a job carries a CSRF token (Turbo sends the page's
  # <meta name="csrf-token"> as X-CSRF-Token). One token per session, not per path and method: a
  # list's menus write to whichever item is selected. The session's secret is this process's: a
  # page open across a restart gets 403 on its next write, and a reload mends it.
  plugin :sessions, secret: SecureRandom.random_bytes(64), key: "anfs_ui.session"
  # The token from the _csrf param, else the X-CSRF-Token header (check_header: off by default)
  plugin :route_csrf, require_request_specific_tokens: false, check_header: true,
                      csrf_failure: :empty_403 # rubocop:disable Naming/VariableNumber
  plugin :host_authorization, HOSTS
  # The static files: revalidated on every use (anfs-oyg9s). A browser's heuristic freshness (no
  # cache-control, an old Last-Modified) kept a module from an earlier ui for hours, beside new ones
  # it does not fit; the page links them by content as well (Anfs::Assets).
  NO_CACHE = { "cache-control" => "no-cache" }.freeze
  plugin :public, headers: NO_CACHE
  plugin :default_headers, "content-type" => "text/html; charset=utf-8", "x-content-type-options" => "nosniff",
                           "x-frame-options" => "deny", "referrer-policy" => "no-referrer"
  plugin :content_security_policy do |csp|
    csp.default_src :self
    csp.base_uri :none
    csp.form_action :self
    csp.frame_ancestors :none
  end
  # response.set_cookie: a plugin's setting kept per browser (the Items plugin's project)
  plugin :cookies, same_site: :strict, http_only: true
  plugin :custom_block_results
  # A view is rendered with the app as its context (context[:app]): its path helpers (Roda's path
  # plugin, a plugin's own) and the CSRF token
  handle_block_result(Phlex::SGML) { |view| render_view(view) }
  plugin :not_found do
    "Not found"
  end
  # A page that raised says what broke and what to do (Views::Failure: a plugin's names it, and the
  # restart), in the ui's frame when that still renders
  plugin :error_handler do |error|
    # A parameter missing or of the wrong type (typecast_params): the request's fault
    if error.is_a?(Roda::RodaPlugins::TypecastParams::Error)
      response.status = 400
      next "Bad request: #{error.param_name}"
    end
    Anfs::Telemetry.record(error)
    Anfs::ErrorReports.capture(error)
    raise error if ENV["RACK_ENV"] == "test" && !opts[:render_errors]

    failure_page(error)
  end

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
  # A resource's name in an organisation's catalog (/<org>/packages/ruby)
  symbol_matcher(:org_name, /([a-z0-9][\w.@+-]*)/)

  # The kinds whose page is the shared list page (Views::ListPage, anfs-ewljy), not a Panel: the
  # page is refreshed whole as its list changes, and a row's action answers with that refresh
  LIST_PAGES = %w[skills spaces].freeze
  # The pages refreshed whole, and the hub keys each follows: the list pages, and a space's page
  # (its repositories are another kind's)
  WHOLE_PAGES = LIST_PAGES.to_h { [it, [it]] }.merge("space" => %w[spaces repos]).freeze

  # The plugins' matchers and paths, Roda's from here on (and a plugin's again when it reloads)
  opts[:plugins].mount(self)

  route do |r|
    check_host_authorization!
    # Development: a plugin whose plugin.rb or lib/ changed is loaded again
    plugins.refresh
    # The Tailwind CSS bin/tailwind built (Anfs::Styles: at start, and on change in development)
    r.get "tailwind.css" do
      next unless (file = Anfs::Styles.file)

      response["content-type"] = "text/css; charset=utf-8"
      response["cache-control"] = "no-cache"
      File.read(file)
    end
    # styles.css with its @import of app.css at app.css's versioned URL (anfs-5w57c): a browser that
    # kept /app.css (it revalidated to a 304 under 0.25) is handed a URL it has never seen
    r.get "styles.css" do
      response["content-type"] = "text/css; charset=utf-8"
      response["cache-control"] = "no-cache"
      File.read(File.join(Anfs::Assets::UI_PUBLIC, "styles.css"))
          .sub('url("/app.css")', %(url("#{Anfs::Assets.path("/app.css")}")))
    end
    r.public

    # The organisation last visited (a cookie), else the first; with none, Admin
    r.root { r.redirect(root_path) }
    # New organization: anfs-fdmwe's form, to come
    r.get("new") { layout("New organization", "new", Views::Org::New.new, updates: false) }
    # The stale banner's Restart (anfs-zpilh): POST starts it; GET is the page's poll, this process
    # and the restart's status, until another process answers
    r.is "restart" do
      r.post { restart! }
      r.get do
        response["content-type"] = "application/json"
        response["cache-control"] = "no-store"
        JSON.generate(opts[:restart].to_h)
      end
    end
    # About anfs's lazy frame (Views::About): the versions, read when the popover first opens
    r.get "about" do
      response["cache-control"] = "no-store"
      Views::About.new(versions: opts[:about].current)
    end

    r.get "updates" do
      next unless (watch = watch(r.params["show"].to_s, r.GET))

      # A plugin's page: a refresh when its command ends, nothing to render here
      content = watch.content || -> {}

      r.halt [200, PageUpdates::HEADERS.dup,
              PageUpdates.new(hub: opts[:hub], target: watch.target, keys: watch.keys, &content)]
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
    # list of them is gone (anfs-pl69r: commands are events): /commands and Activity's /jobs go to
    # Events, an old /jobs/<id> to its command
    r.on "commands" do
      r.get(true) { r.redirect(Views::Events::PATH, 301) }
      r.get(String) { |id| page("Command", "job:#{id}") }
    end
    r.get("jobs", [String, true]) { |id = nil| r.redirect(id ? "/commands/#{id}" : Views::Events::PATH, 301) }

    # A plugin's assets: its public/, same origin (the CSP holds)
    r.on "plugins", String do |name|
      next unless (plugin = plugins[name]) && File.directory?(plugin.public_dir)

      r.run Rack::Files.new(plugin.public_dir, NO_CACHE)
    end

    # Admin (anfs-ky0g6), what belongs to no organisation: its Home (every kind at a glance: what
    # needs you), System, the event log (anfs-krb5q) and one event, Skills (anfs-ewljy), Spaces
    # (anfs-iaonu: a space's page, a skill it declares, not psm's: its own, in the space's
    # directory), the plugins' pages over every organisation (/admin/items), and every other kind's page
    r.on "admin" do
      r.is { r.get { page("Admin", "overview") } }
      r.on "system" do
        r.get(true) { page("System", "system") }
        # Where this ui's traces, request log and errors go (anfs-mszto), and a test error to prove it
        r.on "telemetry" do
          r.get(true) { layout("Telemetry", "telemetry", telemetry_page, updates: false) }
          r.post("test-error") { test_error! }
          r.post("test-slow") { test_slow! }
        end
      end
      # Telemetry was Admin's (/admin/telemetry): a page 301, a trial's post 308 (still a post)
      r.on "telemetry" do
        r.get(true) { r.redirect(Views::Telemetry::PATH, 301) }
        r.post(%w[test-error test-slow]) { |trial| r.redirect("#{Views::Telemetry::PATH}/#{trial}", 308) }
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

  def render_view(view) = view.call(context: { app: self })

  private

  # A row's action, the verb on the row (Kind#action_request, anfs-1kqgu)
  def kind_writes(branch, kind)
    branch.post(:row_verb) { |subject, verb| act(kind, verb, subject) unless verb == Anfs::REMOVE }
    branch.delete(:row) { |subject| act(kind, Anfs::REMOVE, subject) }
  end

  def store = opts[:store]
  def jobs = opts[:jobs]
  def plugins = opts[:plugins]
  def tailnet = opts[:tailnet]
  def help = opts[:help]
  def rpc = opts[:rpc]
  def bus = opts[:bus_status].current

  # params: the page's query (a long list's page, per, filter: Anfs::Pager), the same from the page
  # and from its page updates (the layout puts the page's query on the updates' address)
  def watch(show, params = {})
    case show
    when "overview" then watch_overview
    when "system" then watch_system
    when "events" then watch_events(params)
    when /\Ajob:(\h+)\z/ then watch_job(show, Regexp.last_match(1), params)
    when /\Aplugin:([a-z0-9-]+)\z/ then watch_plugin(show, Regexp.last_match(1))
    when *WHOLE_PAGES.keys, "org", /\Aorg-[a-z]+\z/ then whole_page(show)
    else watch_kind(Anfs::KINDS[show], params)
    end
  end

  # A page refreshed whole (a morph at its own address) when what it follows changes: a list page, a
  # space's, an organisation's (OrganizationRoutes#org_keys)
  def whole_page(show) = Watch.new(nil, WHOLE_PAGES[show] || org_keys(show), nil)

  # Every kind, the bus, the commands' ends and the plugins' (what waits on you); not the events or
  # the jobs' output, which change far more often.
  def watch_overview
    dismissed = Anfs::Banners.dismissed(request.cookies[Anfs::Banners::COOKIE])
    Watch.new("overview", [*Anfs::KINDS.keys, "bus", "jobs", Anfs::Tailnet::KEY, *plugins.map(&:key)],
              -> { overview(dismissed) })
  end

  # Home; dismissed: the banner ids this browser dismissed (Views::Banner)
  def overview(dismissed)
    Views::Overview.new(store:, bus:, plugin_failures: plugins.failures, jobs: jobs.all, tailnet: tailnet.current,
                        needs: Anfs::Concurrent.map(plugins, &:needs_you).flatten(1),
                        banners: plugins.flat_map(&:banners), dismissed:)
  end

  def watch_system
    Watch.new("system", [*Anfs::KINDS.keys, Anfs::Tailnet::KEY],
              lambda {
                Views::System.new(store:, plugin_failures: plugins.failures, tailnet: tailnet.current,
                                  hosts: opts.fetch(:hosts, HOSTS), hub: help.contents, tiles: telemetry_tiles)
              })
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

  def psm_show(address) = rpc.cached { it.psm.show(skill: address) }

  # Spaces' list: the kind's rows (with their coordinator); its actions when this viewer may act
  def spaces_page
    Views::Spaces.new(snapshot: store["spaces"], jobs: (jobs.latest("spaces") if may_act?),
                      query: request.query_string)
  end

  # One space: wsm show (through the toolkit API), its row's coordinator and action, the way back
  # to the list it was opened from. Nil, and so a 404, for one wsm does not define.
  def space_page(id)
    result = rpc.cached { it.wsm.show(space: id) }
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
  # is in (its rail and places)
  def layout(title, show, content, updates: true, org: organization)
    nonce = SecureRandom.base64(16)
    content_security_policy.add_style_src(:self, [:nonce, nonce])
    content_security_policy.add_script_src(:self, [:nonce, nonce]) # the import map (Anfs::Assets)
    Views::Layout.new(title:, show:, nonce:, content:, bus:, nav: plugin_nav, query: request.query_string,
                      stale: stale_banner, updates:, hub: help.contents, org:, switcher: switcher(org),
                      space: sub_space(org), catalog: (org_catalog_keys if org))
  end

  # The space under org's root the request is in (anfs/technical), nil at the root or outside one
  def sub_space(org) = (space if org && space != org.name)

  # The stale banner: Anfs::Stale's message, the restart's state, its button for a viewer who may act
  def stale_banner
    message = opts[:stale]&.message
    restart = opts[:restart]
    state = restart&.state
    return unless message || state

    Views::StaleBanner.new(message:, restart: state, offer: !message.nil? && restart_offered?, boot: restart&.boot)
  end

  def restart_offered? = opts[:restart]&.available? && may_act?

  # POST /restart: as a row's action is guarded (local or remote actions allowed, same origin, the
  # CSRF token), and only while the banner offers it; answered with the page refreshed, which shows
  # "Restarting…" (or why it could not start)
  def restart!
    refuse(403) unless may_act? && same_origin?
    check_csrf!
    refuse(422) unless opts[:stale]&.message && restart_offered?

    opts[:restart].start
    response["content-type"] = TURBO_STREAM
    PageUpdates::REFRESH
  end

  # System's tiles to Grafana and GlitchTip (ANFS_UI_GRAFANA_URL, ANFS_UI_GLITCHTIP_URL; opts[:env], a test's)
  def telemetry_tiles = Anfs::TelemetryStatus.from_env(opts.fetch(:env, ENV)).tiles

  # System's Telemetry: what is configured (never the DSN's key), the links, the test error's button
  def telemetry_page
    Views::Telemetry.new(status: Anfs::TelemetryStatus.from_env(ENV, version: opts[:stale]&.started_version),
                         offer: may_act?)
  end

  # POST /admin/system/telemetry/test-error: guarded as a row's action (local or remote actions allowed, same
  # origin, the CSRF token), then raises Anfs::TelemetryTestError, which the error_handler records on
  # the request's span and reports to GlitchTip as any other, and answers with the failure page
  def test_error!
    refuse(403) unless may_act? && same_origin?
    check_csrf!

    raise Anfs::TelemetryTestError, "A test error, raised on purpose from System's Telemetry " \
                                    "(anfs-ui #{opts[:stale]&.started_version || "unknown"})"
  end

  # POST /admin/system/telemetry/test-slow: guarded as the test error, then answers after
  # Views::Telemetry::SLOW_SECONDS (opts[:slow_seconds], the tests'), back to the page: a request
  # over the alert rules' threshold
  def test_slow!
    refuse(403) unless may_act? && same_origin?
    check_csrf!

    sleep(opts.fetch(:slow_seconds, Views::Telemetry::SLOW_SECONDS))
    r = request
    r.redirect "#{Views::Telemetry::PATH}#test-slow", 303
  end

  def plugin_nav = Views::PluginNav.new(plugins:, path: request.path)

  # Runs the action a row offers, and only that: the verb and subject must be
  # what the kind says can be done to a row it currently lists. Same origin, local (or remote actions
  # allowed) and the session's CSRF token (route_csrf), as a plugin's write: else 403.
  def act(kind, verb, subject)
    refuse(403) unless may_act? && same_origin?
    check_csrf!
    refuse(422) unless offered?(kind, verb, subject)

    jobs.start(kind, verb, subject)
    response["content-type"] = TURBO_STREAM
    acted(kind)
  end

  # What a row's action answers: its panel, rendered as the page it was posted from showed it; a list
  # page's, the page refreshed (a morph, at its own address), as its page updates do
  def acted(kind)
    return PageUpdates::REFRESH if LIST_PAGES.include?(kind.key) || request.params["refresh"] == "1"

    Views::PageUpdate.new(target: "panel-#{kind.key}", content: watch_kind(kind, back_params).content.call)
  end

  def offered?(kind, verb, subject) = store.rows(kind.key).any? { kind.offers?(it, verb, subject) }

  def failure_page(error)
    response.status = 500
    # a plugin's page: /admin/<prefix>, /<org>/<prefix>
    plugin = plugins.at(request.path.split("/")[2].to_s)&.first
    content = Views::Failure.new(error:, plugin:)
    render_view(layout("Failed", plugin ? plugin.key : "failed", content))
  rescue StandardError
    render_view(content)
  end

  # The page an action was posted from (a form's refresh=1: a page that is refreshed whole, as a
  # space's, whatever the kind): its query (the page and filter it showed), which the row's
  # form sends as back= (no referer: the policy is no-referrer)
  def back_params = Rack::Utils.parse_query(request.params["back"].to_s)

  def refuse(status)
    response.status = status
    request.halt
  end

  def may_act? = opts[:remote_actions] || opts[:local_only] || LOOPBACK.include?(env["REMOTE_ADDR"])

  # A form on another site can post here too; the browser says where from.
  def same_origin? = env["HTTP_ORIGIN"] == "#{request.scheme}://#{env["HTTP_HOST"]}"
end
