# frozen_string_literal: true

require "test_helper"

# The app with a store and jobs of the test's own (store_with's rows, FakeJobs), as this machine
class AppPagesTest < AppTest
  def setup = header("Host", "localhost")

  def store = (@store ||= store_with)
  def jobs = (@jobs ||= FakeJobs.new)
  def local_only? = false
  def app_opts = {}

  def app
    @app ||= begin
      store = self.store
      jobs = self.jobs
      local_only = local_only?
      extra = app_opts
      Class.new(App) do
        opts[:store] = store
        opts[:jobs] = jobs
        opts[:local_only] = local_only
        opts.merge!(extra)
      end.app
    end
  end

  def rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
end

class AppHomeAndPlacesTest < AppPagesTest
  test "shows what needs you on Home: broken and behind, each a link to the filtered list, then the counts" do
    get "/admin"

    assert last_response.ok?
    body = last_response.body
    assert_has body, 'id="overview"', "<h1", "Behind", "packages outdated", "/admin/packages?q=status:outdated"
    assert_has body, 'aria-label="Counts"', 'href="/admin/containers"'
    # System is the fleet ui's (anfs-k61py): Home links it only when its address is set
    refute_has body, 'href="/admin/system"', "Fleet ›"
    refute_has body, "1 not created" # the absent are not news
  end

  test "says nothing needs you on a quiet day" do
    Anfs::KINDS.each_key { store.put(it, rows_result(it, [])) }

    get "/admin"

    assert_has last_response.body, "Nothing needs you."
  end

  test "sends System to the fleet ui, when this machine has one, else Admin (anfs-k61py)" do
    get "/admin/system"
    assert_equal [302, "/admin"], [last_response.status, last_response.location]

    with_env("_ANFS_UI_FLEET_URL" => "http://localhost:9393") do
      get "/admin/system"
      assert_equal "http://localhost:9393", last_response.location
      get "/admin"
      assert_match %r{<a href="http://localhost:9393" class="[^"]*">Fleet ›</a>}, last_response.body
    end
    with_env("_ANFS_UI_FLEET_URL" => "javascript:alert(1)") do
      get "/admin/system"
      assert_equal "/admin", last_response.location
    end
  end

  test "has five places: a top bar on a desktop, a tab bar on a phone, Toolkit a menu of every kind" do
    get "/admin/containers"

    body = last_response.body
    top = body[%r{<header class="site-nav.*?</header>}m]
    tabs = body[%r{<nav aria-label="Places" class="tab-bar.*?</nav>}m]
    assert_has top, ">Admin<", ">Toolkit", ">Events<", 'href="/admin/packages"', 'href="/admin/telemetry"'
    refute_has top, "Activity", "Commands", 'href="/admin/system"'
    assert_equal %w[/admin /admin/packages /admin/events], tabs.scan(/<a href="([^"]+)"/).flatten
    assert_match %r{<a href="/admin/packages" class="[^"]*" aria-current="page">}, tabs
    assert_has body, '<a href="#main" class="skip-link">', '<main id="main"'
  end

  test "has the rail: Home, then Work (Spaces), Toolkit (every other kind) and Observe, each top-level entry an " \
       "icon with its tooltip to its right, a menu on hover or focus; never on a phone " \
       "(anfs-wcnh2, anfs-pl69r, anfs-nqwgb, anfs-qen3r)" do
    get "/admin/events"

    body = last_response.body
    assert_has rail, 'class="rail" data-controller="rail"', "mouseenter->rail#enter", "focusin->rail#focus",
               "keydown->rail#key", 'data-controller="tip" data-tip-side-value="right"'
    assert_equal [["/admin", "Admin"], ["/admin/spaces", "Spaces"], ["/admin/packages", "Packages"],
                  ["/admin/containers", "Containers"], ["/admin/images", "Images"], ["/admin/machines", "Machines"],
                  ["/admin/sources", "Sources"], ["/admin/stacks", "Stacks"], ["/admin/repos", "Repositories"],
                  ["/admin/skills", "Skills"], ["/admin/events", "Events"], ["/admin/notifications", "Notifications"],
                  ["/admin/telemetry", "Telemetry"], ["/help", "Help"]],
                 rail.scan(/<a href="([^"]+)" class="rail-link"[^>]* title="([^"]+)"/)
    headings = rail.scan(/<p id="rail-section-[a-z]+" class="rail-heading">([^<]+)</).flatten
    assert_equal %w[Work Toolkit Observe], headings
    assert_match %r{<a href="/admin/events" class="rail-link" aria-current="page"}, rail
    foot = rail[%r{<div class="rail-foot" data-rail-foot="">.*?</div>}m]
    assert_has foot, '<a href="/help" class="rail-link"', 'title="Help"' # the profile, later
    assert_has body, '<body data-controller="keys link-status badge reload"', 'class="md:pl-14">'
    history = body[%r{<div class="app-history".*?</div>}m]
    assert_has history, 'data-controller="history"'
    assert_equal [["Back", "Back (⌘[)", "back"], ["Forward", "Forward (⌘])", "forward"],
                  ["Reload", "Reload (⌘R)", "reload"]],
                 history.scan(/aria-label="(\w+)" title="([^"]+)" data-action="history#(\w+)"/)
    assert_operator body.index("app-history"), :<, body.index('class="brand')
    refute_has body, "rail-toggle", "rail-pin"
  end

  test "keeps the top bar's places only between a phone's width and the rail's (anfs-nqwgb)" do
    get "/admin/events"

    top = last_response.body[%r{<header class="site-nav.*?</header>}m]
    assert_has top, '<nav aria-label="Places" class="ml-3 hidden items-center gap-1 sm:flex md:hidden">', ">Events<"
  end

  test "marks a kind's page on the rail, and Telemetry's on Telemetry; no System (the fleet ui's)" do
    get "/admin/packages"
    assert_match %r{<a href="/admin/packages" class="rail-link" aria-current="page"}, rail

    get "/admin/telemetry"
    assert_match %r{<a href="/admin/telemetry" class="rail-link" aria-current="page"}, rail
    refute_has rail, "/admin/system"
  end

  test "is a web app on a phone's home screen: manifest, icons, theme colour" do
    get "/admin"

    assert_has last_response.body, '<link rel="manifest" href="/manifest.webmanifest">',
               '<link rel="apple-touch-icon" href="/apple-touch-icon.png">',
               '<meta name="theme-color" content="#1f2125" media="(prefers-color-scheme: dark)">',
               "viewport-fit=cover"
    get "/manifest.webmanifest"
    manifest = JSON.parse(last_response.body)
    assert_equal({ "display" => "standalone", "display_override" => ["minimal-ui"], "start_url" => "/" },
                 manifest.slice("display", "display_override", "start_url"))
    get "/apple-touch-icon.png"
    assert last_response.ok?
  end
end

# What it answers, to whom, and what it lets a page load
class AppGuardsAndAssetsTest < AppPagesTest
  test "answers 404 for anything else" do
    get "/nope"
    assert_equal 404, last_response.status

    get "/updates/nope"
    assert_equal 404, last_response.status
    get "/updates", show: "overview" # which page is the path's (anfs-ucuop): no ?show=
    assert_equal 404, last_response.status
  end

  test "refuses a request addressed to another host" do
    header "Host", "evil.example"
    get "/admin"

    assert_equal 403, last_response.status
  end

  test "allows scripts and styles from itself only" do
    get "/admin"

    csp = last_response.headers["content-security-policy"]
    nonce = last_response.body[/name="csp-nonce" content="([^"]+)"/, 1]
    assert_has csp, "default-src 'self'", "style-src 'self' 'nonce-#{nonce}'", "script-src 'self' 'nonce-#{nonce}'"
    # The one inline script: the import map, with the page's nonce
    assert_equal [%(<script type="importmap" nonce="#{nonce}" data-turbo-track="reload">)],
                 last_response.body.scan(/<script(?![^>]*src=)[^>]*>/)
    refute_match(/<[^>]+\sstyle=/, last_response.body) # a style attribute; data-style is no style
  end

  test "links its modules by their content, through an import map, and has them revalidated (anfs-oyg9s)" do
    get "/admin"
    body = last_response.body
    map = JSON.parse(body[%r{<script type="importmap"[^>]*>(.*?)</script>}m, 1])["imports"]
    %w[/app.js /prefs.js /local_time.js /controllers/filter_sidebar_controller.js /vendor/stimulus.js
       /vendor/mermaid.js /controllers/diagram_controller.js].each { assert_includes map, it }
    map.each_value { assert_match(/\?v=\h{10}\z/, it) }
    assert_empty map.keys.grep(/\.mjs\z/) # mermaid's chunks: by their plain paths, not in every page's map
    assert_has body, %(<script type="module" src="#{map.fetch("/app.js")}">), %(<script src="/theme.js?v=)
    assert_operator body.index('type="importmap"'), :<, body.index('type="module"')

    get map.fetch("/local_time.js")
    assert last_response.ok?
    assert_equal "no-cache", last_response.headers["cache-control"]
    assert_has last_response.body, "export function dayStyle"

    get "/vendor/mermaid/13.0.0/mermaid.esm.min.mjs"
    assert last_response.ok?
    assert_match %r{\A(text|application)/javascript}, last_response.headers["content-type"]
  end

  test "versions a path by its content, and leaves one it does not have as it is" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.js"), "one")
      roots = { "/plugins/x" => dir }
      first = Anfs::Assets.path("/plugins/x/a.js", roots)
      assert_match %r{\A/plugins/x/a\.js\?v=\h{10}\z}, first
      File.write(File.join(dir, "a.js"), "two!")
      refute_equal first, Anfs::Assets.path("/plugins/x/a.js", roots)
      assert_equal "/plugins/x/../../etc/passwd", Anfs::Assets.path("/plugins/x/../../etc/passwd", roots)
      assert_equal "/elsewhere.js", Anfs::Assets.path("/elsewhere.js", roots)
    end
  end
end

class AppKindPagesTest < AppPagesTest
  test "lists a kind with filter tokens on each row" do
    get "/admin/containers", all: "1"

    assert_has last_response.body, 'id="panel-containers"', "postgres", "pcm container list --json"
    assert_has last_response.body, 'data-tokens="source:anfs status:not-created"'
  end

  test "puts the rows that need attention first, and leaves the absent ones out until Show all (?all=1)" do
    get "/admin/containers"

    body = last_response.body
    assert_has body, "anfs/postgres", 'data-total="2" data-shown="1" data-absent="1" data-matched="2"'
    refute_has body, "anfs/redis"
    assert_has body, 'data-filter-target="all"', 'aria-label="About this list"', 'id="about-containers"'

    get "/admin/containers", all: "1"
    body = last_response.body
    assert_operator body.index("anfs/postgres"), :<, body.index("anfs/redis") # running before not created
    assert_match(/<tr data-filter-target="row" data-tokens="[^"]*status:not-created" data-absent="true">/, body)
    refute_match(/status:running" data-absent/, body)
    assert_has body, 'data-shown="2"', 'data-all="1"'
  end

  test "filters on the server with the words the filter typed (?q=), each in a row's text or tokens" do
    get "/admin/packages", q: "status:outdated"
    assert_has last_response.body, "acme/ppm", 'data-shown="1"', 'data-query="status:outdated"'
    refute_has last_response.body, "anfs/ruby"

    get "/admin/packages", q: "RUBY category:pde"
    assert_has last_response.body, "anfs/ruby"
    refute_has last_response.body, "acme/ppm"
  end

  test "shortens the home directory and keeps the filter from the address" do
    get "/admin/spaces", q: "source:user"

    assert_has last_response.body, "~/spaces/user/dev/gems", 'value="source:user"'
    refute_has last_response.body, Dir.home
  end

  test "shows each space's coordinator, its holder and status" do
    get "/admin/spaces"

    assert_has last_response.body, 'data-sort-key="coordinator"', "acme-agent (live)"
  end

  test "shows a tool's error in place of its table" do
    store.put("machines", Anfs::Result.new(rows: nil, error: "pmm: <broken>", exit_code: 127))

    get "/admin/machines"

    assert_has last_response.body, "pmm machine list --json failed (exit 127)", "pmm: &lt;broken&gt;"
  end

  test "says Loading for a kind not read yet" do
    get "/admin/skills"

    assert_has last_response.body, "Loading"
  end
end

class AppResourceHubTest < AppPagesTest
  def app_opts = { help: Anfs::Help.new(dir: File.join(__dir__, "fixtures/docs"), store:) }

  def setup
    super
    store.put("sources",
              rows_result("sources",
                          [{ "source" => "anfs/kernel", "url" => "git@github.com:acme/system", "branch" => "main" }]))
  end

  test "is the index: the table of contents, its links the hub's pages, every document by section, no stream" do
    get "/help"

    assert last_response.ok?
    body = last_response.body
    assert_has body, "<h1>Help</h1>", 'href="/help/guides/start"', 'href="/help/reference"',
               "Every document", ">Architecture<", 'href="/help/architecture/overview"',
               'href="https://github.com/acme/system/tree/main/docs"', "On GitHub"
    refute_has body, "turbo-stream-source", "<h1>anfs documentation"
    assert_has body[%r{<div class="rail-foot".*?</div>}m], 'aria-current="page"'
  end

  test "is at /help only: /resources, its old place, is not found (no redirect)" do
    %w[/resources /resources/guides/start].each do |path|
      get path

      assert_equal 404, last_response.status, path
    end
  end

  test "has the contents' sections as Help's children in the rail, one level, the current one marked " \
       "(anfs-a4jut)" do
    get "/help/guides/start"

    foot = last_response.body[%r{<div class="rail-foot".*?</nav>}m]
    link = /<a href="([^"]+)" class="rail-link"[^>]*data-depth="(\d)"[^>]*>.*?"rail-label">([^<]+)/m
    assert_equal [["/help/architecture", "1", "Architecture"], ["/help/guides", "1", "Guides"],
                  ["/help/reference", "1", "Reference"]], foot.scan(link)
    assert_has foot, '<li class="rail-item" data-open="" data-tree="" data-current="branch">',
               '<a href="/help/guides" class="rail-link" aria-current="page" data-depth="1">'
    refute_has foot, "/help/guides/start", "Elsewhere"
  end

  test "renders a section's home page from README.md when its directory has no README.md of its own" do
    get "/help/architecture"

    assert last_response.ok?
    body = last_response.body
    assert_has body, "<h1>Architecture</h1>", "How the pieces fit.", 'href="/help/architecture/overview"',
               "<code>the bus</code>", 'href="https://github.com/acme/system/blob/main/docs/README.md"'
    assert_has body[%r{<nav[^>]*class="crumbs.*?</nav>}m], 'href="/help"', "Help"
    assert_equal 1, body.scan("<h1").size

    get "/help/reference"
    assert_has last_response.body, "<h1>Reference</h1>", "Every tool"
  end

  test "puts a document under its section in the crumbs" do
    get "/help/architecture/overview"

    crumbs = last_response.body[%r{<nav[^>]*class="crumbs.*?</nav>}m]
    assert_has crumbs, 'href="/help/architecture"', ">Architecture<"
  end

  test "renders a document: crumbs, its title, its links rewritten, its anchors, On GitHub, a diagram" do
    get "/help/guides/start"

    assert last_response.ok?
    body = last_response.body
    assert_has body, "<h1>Getting started</h1>", ">Help</a>", 'href="/help"',
               'href="/help/architecture/overview#doc-the-bus"', 'href="#doc-next-steps"',
               'id="doc-next-steps"', 'href="https://github.com/acme/system/blob/main/packages/ppm/README.md"',
               'href="https://github.com/acme/system/blob/main/docs/guides/start.md"',
               'class="language-mermaid"', 'href="https://anfs.io/"'
    assert_has body, '<div class="diagram" data-controller="diagram">'
    assert_equal 1, body.scan("<h1").size
  end

  test "answers 404 for a document it does not hold, and for a path out of docs/" do
    %w[/help/guides/missing /help/elsewhere /help/../app.rb /help/guides/start.md
       /help/%2e%2e/x].each do |path|
      get path
      assert_equal 404, last_response.status, path
    end
  end

  test "is on Home on a phone, and in the Toolkit menu between a phone and the rail" do
    get "/admin"

    body = last_response.body
    assert_has body, 'id="help-link"', '<a href="/help">core&#39;s documentation</a>'
    assert_equal %w[/help /help/architecture /help/guides /help/reference],
                 body[%r{<section id="help-link".*?</section>}m].scan(/href="([^"]+)"/).flatten
    assert_has body[%r{<header class="site-nav.*?</header>}m], 'href="/help"'
  end
end

class AppResourceHubMissingTest < AppPagesTest
  def app_opts = { help: Anfs::Help.new(dir: "/nowhere/docs", store:) }

  test "says where the ui reads core's docs when they are not there: its app's source, never pcm" do
    get "/help"

    help = last_response.body[%r{<section id="help".*?</section>}m]
    assert_has help, "core&#39;s docs are not where the ui reads them (<code>/nowhere/docs</code>)",
               "the docs/ of the source its app is in (anfs ui status: app)"
    refute_has help, "pcm", "compose.yml"
  end
end

class AppEventsPageTest < AppPagesTest
  def events = (@events ||= Anfs::EventLog.new)
  def bus = (@bus ||= Anfs::BusStatus.new(log: ->(_) {}))
  def app_opts = { events:, bus_status: bus }

  test "lists the latest events, newest first: time, type, description; space and by when asked for" do
    events.add({ "type" => "io.anfs.container.died", "subject" => "valkey_valkey_1", "source" => "/anfs/machine",
                 "time" => "2026-10-23T19:22:07.804Z", "actor" => "podman" })
    events.add({ "type" => "io.anfs.report.created", "subject" => "r-20261023-1", "spacepath" => "anfs",
                 "source" => "/anfs/spaces/tkj76y3nfx", "time" => "2026-10-23T19:23:00Z",
                 "actor" => "acme-agent:2e9431a0", "actorrole" => "maintainer" }) # retired: not shown
    events.add({ "type" => "io.cnfs.partitia.report.filed", "subject" => "4182",
                 "source" => "/cnfs/spaces/m2vq7cfr4k/partitia", "time" => "2026-10-23T19:24:00Z",
                 "actor" => "user:u7f3a" })

    get "/admin/events?col=space&col=actor"

    body = last_response.body
    assert_has body, 'id="events"', "report.created", "r-20261023-1", "anfs", "acme-agent:2e9431a0",
               "container.died", "valkey_valkey_1", "machine", "podman", 'src="/updates/events',
               "cnfs.partitia.report.filed", "m2vq7cfr4k"
    refute_has body, "io.cnfs", ">partitia<"
    assert_operator body.index("report r-20261023-1 created"), :<, body.index("container valkey_valkey_1 died")
    assert_has body, "Bus: connecting"
  end

  test "pages the events, newest first, 50 a page, and says when a page is past the last" do
    120.times do |n|
      events.add({ "type" => "io.anfs.package.installed", "subject" => format("s%03d", n),
                   "source" => "/anfs/machine", "time" => "2026-10-23T19:22:07Z" })
    end

    get "/admin/events", page: "2"
    subjects = last_response.body.scan(/ppm installed (s\d{3})/).flatten
    assert_equal (20..69).to_a.reverse.map { format("s%03d", it) }, subjects
    assert_has last_response.body, "51–100 of 120 events", 'src="/updates/events?page=2"'

    get "/admin/events", page: "4"
    assert_has last_response.body, "There is no page 4", 'href="/admin/events?page=3"'
  end

  test "says the bus is unreachable, why, and that lists are only reconciled" do
    bus.unreachable("cannot connect to nats://host.containers.internal:47222: Connection refused; next try in 5s", 5)

    get "/admin/events"

    assert_has last_response.body, "Bus unreachable", "Connection refused; next try in 5s", "every 5 minutes",
               "No events yet"
  end

  test "says the bus is broken and how to put anfs/nats right" do
    bus.broken("no reader password at /run/secrets/anfs-bus-reader: anfs/nats is broken or half-installed: " \
               "#{Anfs::Bus::REINSTALL}", 60)

    get "/admin/events"

    assert_has last_response.body, "Bus broken", "ppm install -r anfs/nats", "every 5 minutes"
    refute_has last_response.body, "Bus off"
  end

  test "shows the bus as the top bar's dot: its state and since when on hover, and in a popover on a click or " \
       "a tap; no line on the page (anfs-kygen)" do
    bus.connected("nats://host.containers.internal:47222")

    get "/admin/events"

    body = last_response.body
    dot = body[/<button[^>]*class="bus-dot[^>]*>/]
    assert_has dot, 'popovertarget="bus-pop"', 'data-action="help#place"', 'title="Bus connected since Today at ',
               "(nats://host.containers.internal:47222): lists change as events come."
    pop = body[%r{<div id="bus-pop" popover.*?</div>}m]
    assert_has pop, "Bus connected", "since <time", 'href="/admin/events"'
    refute_has body[%r{<main.*</main>}m], 'class="bus '
  end

  test "a job's preview (ANFS_UI_PREVIEW, a job's sandbox) says so, neutral: no red dot, no Bus down, no retry" do
    assert_equal("dill-phase-2a", Anfs::BusStatus.preview({ "ANFS_UI_PREVIEW" => "dill-phase-2a" }))
    assert_equal("navy", Anfs::BusStatus.preview({ "ANFS_UI_PREVIEW" => "", "ANFS_AGM_SANDBOX" => "navy" }))
    assert_nil(Anfs::BusStatus.preview({ "ANFS_BUS_URL" => "nats://127.0.0.1:1" })) # a dead port is no preview
    bus.off("dill-phase-2a")

    get "/admin/events"

    body = last_response.body
    dot = body[%r{<button[^>]*class="bus-dot.*?</button>}m]
    assert_has dot, "Preview: not on the live bus", 'title="Preview: not on the live bus (the job dill-phase-2a)'
    refute_has dot, "Bus down", "bg-destructive", "rounded-full"
    pop = body[%r{<div id="bus-pop" popover.*?</div>}m]
    assert_has pop, "Preview", "of the job dill-phase-2a: not on the live bus, deliberately", "every 5 minutes"
    refute_has body, "next try", "tone-bad"
  end

  test "shows the bus's state on the overview" do
    bus.connected("nats://host.containers.internal:47222")

    get "/admin"

    assert_has last_response.body, "Bus connected", 'href="/admin/events"'
  end
end

# As in a container before the toolkit API: every tool unreachable
class AppWithNoToolsTest < AppPagesTest
  # What the SDK says when the pipe to anfs rpc cannot start (no anfs here)
  UNREACHABLE = "exec:/nonexistent/anfs rpc --grant write: No such file or directory"

  def store
    @store ||= Anfs::Store.new.tap do |store|
      none = FakeTools.new(socket: false) { FakeTools.failure(UNREACHABLE, exit: nil) }
      poller = Anfs::Poller.new(store:, hub: Anfs::Hub.new, rpc: none)
      Anfs::KINDS.each_value { poller.refresh(it) }
    end
  end

  test "serves every page, saying the tools are not reachable" do
    Anfs::KINDS.values.map(&:path).each do |path|
      get path

      assert last_response.ok?, "#{path}: #{last_response.status}"
      assert_has last_response.body, UNREACHABLE
    end
  end
end

class AppLongListsTest < AppPagesTest
  def store
    @store ||= begin
      packages = (1..120).map do |n|
        { "package" => "#{n <= 70 ? "anfs" : "acme"}/p#{format("%03d", n)}", "status" => "installed",
          "version" => "0.1.0", "description" => nil, "categories" => n.even? ? %w[even] : [] }
      end
      store_with(ROWS.merge("packages" => packages))
    end
  end

  def names = last_response.body.scan(%r{(?:anfs|acme)/<wbr>(p\d{3})}).flatten

  test "shows 50 rows, groups within the page saying their whole size, and the pages under them" do
    get "/admin/packages"

    assert_equal (1..50).map { format("p%03d", it) }, names
    assert_has last_response.body, "<strong>anfs</strong>", '<span class="muted">70 packages</span>'
    refute_has last_response.body, "<strong>acme</strong>"
    assert_has last_response.body, "1–50 of 120 packages"
    assert_match %r{href="/admin/packages\?page=2"[^>]*rel="next"}, last_response.body
  end

  test "shows page 2's rows, a group carried over, and keeps the filter and per in its links" do
    get "/admin/packages", page: "2"
    assert_equal (51..100).map { format("p%03d", it) }, names
    assert_has last_response.body, "<strong>anfs</strong>", "<strong>acme</strong>",
               '<span class="muted">50 packages</span>'

    get "/admin/packages", q: "category:even", per: "20", page: "2"
    assert_equal (42..80).step(2).map { format("p%03d", it) }, names
    body = last_response.body
    assert_has body, "21–40 of 60 packages"
    assert_match %r{href="/admin/packages\?q=category%3Aeven&per=20"[^>]*rel="prev"}, body
    assert_match %r{href="/admin/packages\?q=category%3Aeven&page=3&per=20"[^>]*rel="next"}, body
    assert_has body, 'name="back" value="q=category%3Aeven&page=2&per=20"',
               'src="/updates/packages?q=category%3Aeven&page=2&per=20"'
  end

  test "says a page past the last is not there, and links the last" do
    get "/admin/packages", page: "9"

    assert last_response.ok?
    assert_empty names
    assert_has last_response.body, "There is no page 9", 'href="/admin/packages?page=3"'
  end

  test "renders the page updates' panel for the page it was opened with" do
    store = self.store
    klass = Class.new(App) { opts[:store] = store }
    watch = klass.new(Rack::MockRequest.env_for("/updates")).send(:watch, "packages", { "page" => "3" })

    assert_has watch.content.call.call, "101–120 of 120 packages"
  end

  test "answers an action with the page it was posted from" do
    get "/admin/packages"
    token = last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
    delete "/admin/packages/acme/p120", { back: "page=3" }, "HTTP_ORIGIN" => "http://localhost",
                                                            "HTTP_X_CSRF_TOKEN" => token

    assert_has last_response.body, "101–120 of 120 packages"
  end
end

# A row's action: what is offered, what it starts, and the app's guard on writes (same origin, the
# session's CSRF token, this machine unless ANFS_UI_REMOTE_ACTIONS): the guard is held here, once
module AppActing
  ORIGIN = { "HTTP_ORIGIN" => "http://localhost" }.freeze

  # The verb on the row (Kind#action_request), with the session's CSRF token as Turbo sends it
  def act(kind, verb, subject, env = ORIGIN, token: csrf_token(env))
    method, path = Anfs::KINDS.fetch(kind).action_request(verb, subject)
    send(method, path, {}, env.merge(token ? { "HTTP_X_CSRF_TOKEN" => token } : {}))
  end

  def csrf_token(env = ORIGIN)
    @csrf_token ||= begin
      get "/admin", {}, env
      last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
    end
  end
end

# What each row offers
class AppActionsTest < AppPagesTest
  include AppActing

  test "offers each row the one thing that can be done to it" do
    get "/admin/packages", all: "1"
    assert_has last_response.body, '<form method="delete" action="/admin/packages/core/ruby"',
               '<form method="post" action="/admin/packages/core/node/install"',
               'data-turbo-confirm="Remove anfs/ruby?"'

    get "/admin/containers", all: "1"
    assert_has last_response.body, 'action="/admin/containers/anfs/postgres/down"',
               'action="/admin/containers/anfs/redis/up"'

    get "/admin/machines"
    assert_has last_response.body, 'action="/admin/machines/local/debian-13/down"', 'action="/admin/machines/web1/up"'
  end

  test "offers install or remove on spaces, build on unbuilt or stale images, " \
       "install on skills partial, missing or replaced" do
    store.put("images", rows_result("images", [{ "image" => "anfs/debian-13", "status" => "built", "arch" => "arm64" },
                                               { "image" => "anfs/fedora-44", "status" => "unbuilt", "arch" => nil },
                                               { "image" => "anfs/alpine", "status" => "stale", "arch" => "arm64" },
                                               { "image" => "user/debian-13", "status" => "shadowed", "arch" => nil },
                                               { "image" => "gone", "status" => "unbuilt", "arch" => nil }]))
    skills = [{ "skill" => "pony/ponytail:ponytail", "status" => "partial", "how" => "npx" },
              { "skill" => "anfs/hello", "status" => "ok", "how" => "link" },
              { "skill" => "anfs/bye", "status" => "replaced", "how" => "link" },
              { "skill" => "o/r", "status" => "waiting", "how" => "npx" }]
    store.put("skills", rows_result("skills", skills))

    get "/admin/spaces", all: "1"
    assert_has last_response.body, '<form method="delete" action="/admin/spaces/user/dev/gems"',
               'action="/admin/spaces/user/dev/old/install"'

    get "/admin/images" # attention (stale) first
    assert_equal [["anfs/alpine"], ["anfs/fedora-44"]],
                 last_response.body.scan(%r{action="/admin/images/([^"]+)/build"})

    get "/admin/skills" # bad (replaced) before warn (partial)
    assert_equal [["anfs/bye"], ["pony/ponytail:ponytail"]],
                 last_response.body.scan(%r{action="/admin/skills/([^"]+)/install"})
  end

  test "offers nothing on kinds without actions, nor on rows whose status offers none" do
    get "/admin/stacks"
    refute_has last_response.body, '<form method="post"', '<form method="delete"'

    get "/admin/sources" # dirty and clean: nothing to push
    refute_has last_response.body, '<form method="post"', '<form method="delete"'
  end

  test "lists the sources with their organisation, layer, priority and resolve (anfs source list's)" do
    get "/admin/sources"
    assert_has last_response.body, ">Organization<", ">Layer<", ">Priority<", ">Resolve<", ">default<", ">machine<",
               "<td>anfs</td>", "<td>rjayroach</td>"
  end
end

# What a row's action starts, and what the app refuses
class AppActionsStartTest < AppPagesTest
  include AppActing

  test "offers push on a source with unpushed commits, dirty or not, and starts anfs source push" do
    rows = [{ "source" => "anfs/extensions", "status" => "unpushed" },
            { "source" => "rjayroach/anfs", "status" => "dirty, unpushed" },
            { "source" => "anfs/kernel", "status" => "dirty" }, { "source" => "lab/anfs", "status" => "no upstream" }]
    store.put("sources", rows_result("sources", rows))

    get "/admin/sources"
    assert_equal [["anfs/extensions"], ["rjayroach/anfs"]],
                 last_response.body.scan(%r{action="/admin/sources/([^"]+)/push"})
    assert_has last_response.body, 'data-turbo-confirm="Push anfs/extensions?"',
               'data-turbo-confirm="Push rjayroach/anfs?"'

    act "sources", "push", "anfs/extensions"
    assert_equal [[Anfs::KINDS.fetch("sources"), "push", "anfs/extensions"]], jobs.started

    act "sources", "push", "anfs/kernel"
    assert_equal 422, last_response.status
  end

  test "offers push on a space's repository with unpushed commits, confirmed, and starts wsm repo push" do
    rows = [{ "repository" => "lgat/next/app", "status" => "unpushed" },
            { "repository" => "lgat/next/spec", "status" => "dirty, unpushed" },
            { "repository" => "lgat/next/docs", "status" => "no upstream" },
            { "repository" => "lgat/next/web", "status" => "missing" }]
    store.put("repos", rows_result("repos", rows))

    get "/admin/repos"
    assert_equal [["lgat/next/app"], ["lgat/next/spec"]],
                 last_response.body.scan(%r{action="/admin/repos/([^"]+)/push"})
    assert_has last_response.body, 'data-turbo-confirm="Push lgat/next/app?"',
               'action="/admin/repos/lgat/next/web/install"'

    act "repos", "push", "lgat/next/app"
    assert_equal [[Anfs::KINDS.fetch("repos"), "push", "lgat/next/app"]], jobs.started

    act "repos", "push", "lgat/next/docs" # no upstream: nothing to push to, so not offered
    assert_equal 422, last_response.status
  end

  test "starts the job and answers with the panel as a Turbo Stream" do
    act "packages", "install", "anfs/node"

    assert_equal [[Anfs::KINDS.fetch("packages"), "install", "anfs/node"]], jobs.started
    assert last_response.headers["content-type"].start_with?("text/vnd.turbo-stream.html")
    assert last_response.body.start_with?('<turbo-stream action="replace" target="panel-packages">')
  end

  test "refuses anything a row does not offer" do
    [%w[packages remove anfs/node], %w[packages install anfs/nope],
     %w[containers up anfs/postgres], %w[containers up postgres],
     %w[sources update stack]].each do |kind, verb, subject|
      act kind, verb, subject
      assert_equal 422, last_response.status, [kind, verb, subject].join(" ")
    end
    # no row is named so; remove is DELETE only
    act "packages", "install", "-f"
    assert_equal 404, last_response.status
    post "/admin/packages/core/ruby/remove", {}, ORIGIN.merge("HTTP_X_CSRF_TOKEN" => csrf_token)
    assert_equal 404, last_response.status
    assert_empty jobs.started
  end

  test "refuses an action without the session's CSRF token, or with another's" do
    act "packages", "install", "anfs/node", token: nil
    assert_equal 403, last_response.status

    act "packages", "install", "anfs/node", token: "x" * 43
    assert_equal 403, last_response.status
    assert_empty jobs.started
  end

  test "refuses a post from another site" do
    act "packages", "install", "anfs/node", { "HTTP_ORIGIN" => "http://evil.example" }
    assert_equal 403, last_response.status

    act "packages", "install", "anfs/node", {}
    assert_equal 403, last_response.status
    assert_empty jobs.started
  end

  test "keeps actions to this machine unless told otherwise" do
    remote = ORIGIN.merge("REMOTE_ADDR" => "192.168.1.20")

    get "/admin/packages", {}, remote
    refute_has last_response.body, '<form method="post"'

    act "packages", "install", "anfs/node", remote
    assert_equal 403, last_response.status
    assert_empty jobs.started
  end
end

class AppActionsOnLoopbackTest < AppPagesTest
  include AppActing

  def local_only? = true

  test "lets the forwarded requests act: only this machine reaches it" do
    forwarded = ORIGIN.merge("REMOTE_ADDR" => "192.168.127.1")

    get "/admin/packages", {}, forwarded
    assert_has last_response.body, "<form"

    act "packages", "install", "anfs/node", forwarded
    refute_empty jobs.started
  end
end

class AppRunningJobTest < AppPagesTest
  def job
    @job ||= Anfs::Jobs::Job.new("ab12", "packages", "anfs/node", "install", [], "running", nil, ["ppm: boom"])
  end

  def jobs = (@jobs ||= FakeJobs.new(latest: { "packages" => { "anfs/node" => job } }))

  test "shows a running job in place of the button, and a failed one beside it" do
    get "/admin/packages", all: "1"
    assert_has last_response.body, '<a href="/commands/ab12" class="busy">install…</a>'
    refute_has last_response.body, 'action="/admin/packages/core/node/install"'

    job.status = "failed"
    get "/admin/packages", all: "1"
    assert_has last_response.body, "install failed", 'action="/admin/packages/core/node/install"',
               '<a href="/commands/ab12" class="reason">ppm: boom</a>'
  end
end

class AppActivityTest < AppPagesTest
  def job
    @job ||= Anfs::Jobs::Job.new("ab12", "packages", "anfs/node", "install", %w[ppm install -y anfs/node],
                                 "failed", 1, ["ppm: <no>"], Time.now)
  end

  def jobs = (@jobs ||= FakeJobs.new(all: [job]))

  test "links today's failed commands from Home to the latest's output" do
    get "/admin"
    assert_has last_response.body, 'href="/commands/ab12"', "commands failed today"
  end

  test "shows a job's output, and 404 for one it does not know" do
    get "/commands/ab12"
    assert_has last_response.body, 'id="job-ab12"', "failed (exit 1)", "ppm: &lt;no&gt;", "/updates/job:ab12"
    assert_match %r{<a href="/admin/events" class="[^"]*" aria-current="page">Events</a>}, last_response.body

    get "/commands/ffff"
    assert_equal 404, last_response.status
  end
end

# A collection's overview (anfs-0ha10): /admin/collections/<key>, its tiles from the toolkit API's
# reads, the rail by collection
class AppCollectionsTest < AppPagesTest
  ROWS = [{ "package" => "anfs/ppm", "status" => "installed" },
          { "package" => "anfs/pcm", "status" => "outdated" }].freeze
  TILES = [{ "label" => "Packages", "read" => "ppm.package.list", "where" => { "status" => %w[installed outdated] },
             "href" => "/packages" },
           { "label" => "Updates", "read" => "ppm.package.list", "where" => { "status" => ["outdated"] },
             "tone" => "warn" }].freeze

  def app_opts
    { collections: Anfs::Collections.new(
      [{ "collection" => "core", "label" => "Core", "order" => 90, "icon" => "system", "dashboard" => TILES }],
      [], { "anfs/ppm" => "core" }
    ), rpc: FakeTools.new(socket: false) { |method, _| method == "ppm.package.list" ? ROWS : FakeTools.failure("no") } }
  end

  test "its overview: its tiles, each a read's count, then what is in it; the rail's section is its" do
    get "/admin/collections/core"

    assert last_response.ok?, last_response.status.to_s
    body = last_response.body
    assert_has body, "<title>Core · anfs</title>", ">Core</h1>", 'data-tile="packages"', 'data-tile="updates"',
               'href="/admin/packages"', "In Core"
    assert_has rail, 'id="rail-section-core"', ">Overview<",
               'href="/admin/collections/core" class="rail-link" aria-current="page"'
  end

  test "a collection that is not installed is not there" do
    get "/admin/collections/fleet"

    assert_equal 404, last_response.status
  end
end

# The sessions' secret (anfs-iwhln): the file anfs-ui __serve names, made at the start, the app's own
class SessionSecretFileTest < UiTest
  test "is the file _ANFS_UI_SESSION_SECRET_FILE names, made 0600 at the start, kept for the next" do
    file = ENV.fetch("_ANFS_UI_SESSION_SECRET_FILE")

    assert_equal file, Anfs::UIKit.config.session_secret_file
    assert_equal 0o600, File.stat(file).mode & 0o777
    assert_equal Anfs::UIKit::SessionSecret::BYTES, File.size(file)
    assert_equal File.binread(file), Anfs::UIKit::SessionSecret.load(file)
  end
end
