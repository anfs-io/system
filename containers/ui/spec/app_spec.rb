# frozen_string_literal: true

RSpec.describe App do
  include Rack::Test::Methods

  let(:store) { store_with }
  let(:jobs) { instance_double(Anfs::Jobs, latest: {}, all: [], start: nil) }
  let(:local_only) { false }
  let(:app) do
    store = self.store
    jobs = self.jobs
    local_only = self.local_only
    Class.new(described_class) do
      opts[:store] = store
      opts[:jobs] = jobs
      opts[:local_only] = local_only
    end.app
  end

  before { header "Host", "localhost" }

  it "shows what needs you on Home: broken and behind, each a link to the filtered list, then the counts" do
    get "/"

    expect(last_response).to be_ok
    body = last_response.body
    expect(body).to include('id="overview"', "<h1", "Behind", "packages outdated", "/packages?q=status:outdated")
    expect(body).to include('aria-label="Counts"', 'href="/containers"', 'href="/system"')
    expect(body).not_to include("1 not created") # the absent are not news
  end

  it "says nothing needs you on a quiet day" do
    ok = ->(rows) { Anfs::Result.new(rows:, error: nil, exit_code: 0) }
    Anfs::KINDS.each_key { store.put(it, ok[[]]) }

    get "/"

    expect(last_response.body).to include("Nothing needs you.")
  end

  it "shows a tile per kind and a row per source on System" do
    get "/system"

    expect(last_response).to be_ok
    expect(last_response.body).to include('id="system"', "1 running", "1 not created", "/containers?q=source:stack")
    expect(last_response.body).to include("local", "not a source")
  end

  it "has five places: a top bar on a desktop, a tab bar on a phone, System a menu of every kind" do
    get "/containers"

    body = last_response.body
    top = body[%r{<header class="site-nav.*?</header>}m]
    tabs = body[%r{<nav aria-label="Places" class="tab-bar.*?</nav>}m]
    expect(top).to include(">Home<", ">System", ">Events<", 'href="/packages"', 'href="/system"')
    expect(top).not_to include("Activity", "Commands")
    expect(tabs.scan(/<a href="([^"]+)"/).flatten).to eq(%w[/ /system /events])
    expect(tabs).to match(%r{<a href="/system" class="[^"]*" aria-current="page">})
    expect(body).to include('<a href="#main" class="skip-link">', '<main id="main"')
  end

  it "has the rail: Home, then Work (Spaces), Toolkit (every other kind) and Observe, each top-level entry an " \
     "icon with its tooltip to its right, a menu on hover or focus; never on a phone " \
     "(anfs-wcnh2, anfs-pl69r, anfs-nqwgb, anfs-qen3r)" do
    get "/events"

    body = last_response.body
    rail = body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    expect(rail).to include('class="rail" data-controller="rail"', "mouseenter->rail#enter", "focusin->rail#focus",
                            "keydown->rail#key", 'data-controller="tip" data-tip-side-value="right"')
    expect(rail.scan(/<a href="([^"]+)" class="rail-link"[^>]* title="([^"]+)"/)).to eq(
      [["/", "Home"], ["/spaces", "Spaces"], ["/packages", "Packages"], ["/containers", "Containers"],
       ["/images", "Images"], ["/machines", "Machines"], ["/sources", "Sources"], ["/stacks", "Stacks"],
       ["/repos", "Repositories"], ["/skills", "Skills"], ["/events", "Events"], ["/system", "System"],
       ["/resources", "Resource hub"]]
    )
    expect(rail.scan(/<p id="rail-section-[a-z]+" class="rail-heading">([^<]+)</).flatten)
      .to eq(%w[Work Toolkit Observe])
    expect(rail).to match(%r{<a href="/events" class="rail-link" aria-current="page"})
    foot = rail[%r{<div class="rail-foot" data-rail-foot="">.*?</div>}m]
    expect(foot).to include('<a href="/resources" class="rail-link"', 'title="Resource hub"') # the profile, later
    expect(body).to include('<body data-controller="keys link-status" class="md:pl-14">')
    history = body[%r{<div class="app-history".*?</div>}m]
    expect(history).to include('data-controller="history"')
    expect(history.scan(/aria-label="(\w+)" title="([^"]+)" data-action="history#(\w+)"/)).to eq(
      [["Back", "Back (⌘[)", "back"], ["Forward", "Forward (⌘])", "forward"], ["Reload", "Reload (⌘R)", "reload"]]
    )
    expect(body.index("app-history")).to be < body.index('class="brand')
    expect(body).not_to include("rail-toggle", "rail-pin")
  end

  describe "the Resource hub (anfs-nqwgb 6)" do
    let(:app) do
      store = self.store
      jobs = self.jobs
      Class.new(described_class) do
        opts[:store] = store
        opts[:jobs] = jobs
        opts[:resources] = Anfs::Resources.new(dir: File.join(__dir__, "fixtures/docs"), store:)
      end.app
    end

    before do
      store.put("sources", Anfs::Result.new(rows: [{ "source" => "core", "url" => "git@github.com:acme/system",
                                                     "branch" => "main" }], error: nil, exit_code: 0))
    end

    it "is the index: the table of contents, its links the hub's pages, every document by section, no stream" do
      get "/resources"

      expect(last_response).to be_ok
      body = last_response.body
      expect(body).to include("<h1>Resource hub</h1>", 'href="/resources/guides/start"', 'href="/resources/reference"',
                              "Every document", ">Architecture<", 'href="/resources/architecture/overview"',
                              'href="https://github.com/acme/system/tree/main/docs"', "On GitHub")
      expect(body).not_to include("turbo-stream-source", "<h1>anfs documentation")
      expect(body[%r{<div class="rail-foot".*?</div>}m]).to include('aria-current="page"')
    end

    it "has the contents' sections as Resource hub's children in the rail, one level, the current one marked " \
       "(anfs-a4jut)" do
      get "/resources/guides/start"

      foot = last_response.body[%r{<div class="rail-foot".*?</nav>}m]
      link = /<a href="([^"]+)" class="rail-link"[^>]*data-depth="(\d)"[^>]*>.*?"rail-label">([^<]+)/m
      expect(foot.scan(link)).to eq([["/resources/architecture", "1", "Architecture"],
                                     ["/resources/guides", "1", "Guides"], ["/resources/reference", "1", "Reference"]])
      expect(foot).to include('<li class="rail-item" data-open="" data-tree="" data-current="branch">',
                              '<a href="/resources/guides" class="rail-link" aria-current="page" data-depth="1">')
      expect(foot).not_to include("/resources/guides/start", "Elsewhere")
    end

    it "renders a section's home page from README.md when its directory has no README.md of its own" do
      get "/resources/architecture"

      expect(last_response).to be_ok
      body = last_response.body
      expect(body).to include("<h1>Architecture</h1>", "How the pieces fit.", 'href="/resources/architecture/overview"',
                              "<code>the bus</code>", 'href="https://github.com/acme/system/blob/main/docs/README.md"')
      expect(body[%r{<nav[^>]*class="crumbs.*?</nav>}m]).to include('href="/resources"', "Resource hub")
      expect(body.scan("<h1").size).to eq(1)

      get "/resources/reference"
      expect(last_response.body).to include("<h1>Reference</h1>", "Every tool")
    end

    it "puts a document under its section in the crumbs" do
      get "/resources/architecture/overview"

      crumbs = last_response.body[%r{<nav[^>]*class="crumbs.*?</nav>}m]
      expect(crumbs).to include('href="/resources/architecture"', ">Architecture<")
    end

    it "renders a document: crumbs, its title, its links rewritten, its anchors, On GitHub, a diagram" do
      get "/resources/guides/start"

      expect(last_response).to be_ok
      body = last_response.body
      expect(body).to include("<h1>Getting started</h1>", ">Resource hub</a>", 'href="/resources"',
                              'href="/resources/architecture/overview#doc-the-bus"', 'href="#doc-next-steps"',
                              'id="doc-next-steps"', 'href="https://github.com/acme/system/blob/main/packages/ppm/README.md"',
                              'href="https://github.com/acme/system/blob/main/docs/guides/start.md"',
                              'class="language-mermaid"', 'href="https://anfs.io/"')
      expect(body).to include('<div class="diagram" data-controller="diagram">')
      expect(body.scan("<h1").size).to eq(1)
    end

    it "answers 404 for a document it does not hold, and for a path out of docs/" do
      %w[/resources/guides/missing /resources/elsewhere /resources/../app.rb /resources/guides/start.md
         /resources/%2e%2e/x].each do |path|
        get path
        expect(last_response.status).to eq(404), path
      end
    end

    it "is in System on a phone, and in the System menu between a phone and the rail" do
      get "/system"

      body = last_response.body
      expect(body).to include('id="resources-link"', '<a href="/resources">core&#39;s documentation</a>')
      expect(body[%r{<section id="resources-link".*?</section>}m].scan(/href="([^"]+)"/).flatten).to eq(
        %w[/resources /resources/architecture /resources/guides /resources/reference]
      )
      expect(body[%r{<header class="site-nav.*?</header>}m]).to include('href="/resources"')
    end
  end

  it "keeps the top bar's places only between a phone's width and the rail's (anfs-nqwgb)" do
    get "/events"

    top = last_response.body[%r{<header class="site-nav.*?</header>}m]
    expect(top).to include('<nav aria-label="Places" class="hidden items-center gap-1 sm:flex md:hidden">', ">Events<")
  end

  it "marks a kind's page on the rail, and opens System's tree on System" do
    get "/packages"
    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    expect(rail).to match(%r{<a href="/packages" class="rail-link" aria-current="page"})
    expect(rail).to include('aria-expanded="false"')

    get "/system"
    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    expect(rail).to match(%r{<li class="rail-item" data-open="" data-tree="">.{0,400}href="/system"}m)
    expect(rail).to include('aria-expanded="true"', 'href="/system#phone"')
  end

  it "is a web app on a phone's home screen: manifest, icons, theme colour" do
    get "/"

    expect(last_response.body).to include('<link rel="manifest" href="/manifest.webmanifest">',
                                          '<link rel="apple-touch-icon" href="/apple-touch-icon.png">',
                                          '<meta name="theme-color" content="#1f2125" ' \
                                          'media="(prefers-color-scheme: dark)">',
                                          "viewport-fit=cover")
    get "/manifest.webmanifest"
    manifest = JSON.parse(last_response.body)
    expect(manifest).to include("display" => "standalone", "display_override" => ["minimal-ui"], "start_url" => "/")
    get "/apple-touch-icon.png"
    expect(last_response).to be_ok
  end

  it "lists a kind with filter tokens on each row" do
    get "/containers", all: "1"

    expect(last_response.body).to include('id="panel-containers"', "postgres", "pcm list --json")
    expect(last_response.body).to include('data-tokens="source:stack status:not-created"')
  end

  it "puts the rows that need attention first, and leaves the absent ones out until Show all (?all=1)" do
    get "/containers"

    body = last_response.body
    expect(body).to include("stack/postgres", 'data-total="2" data-shown="1" data-absent="1" data-matched="2"')
    expect(body).not_to include("stack/redis")
    expect(body).to include('data-filter-target="all"', 'aria-label="About this list"', 'id="about-containers"')

    get "/containers", all: "1"
    body = last_response.body
    expect(body.index("stack/postgres")).to be < body.index("stack/redis") # running before not created
    expect(body).to match(/<tr data-filter-target="row" data-tokens="[^"]*status:not-created" data-absent="true">/)
    expect(body).not_to match(/status:running" data-absent/)
    expect(body).to include('data-shown="2"', 'data-all="1"')
  end

  it "filters on the server with the words the filter typed (?q=), each in a row's text or tokens" do
    get "/packages", q: "status:outdated"
    expect(last_response.body).to include("core/ppm", 'data-shown="1"', 'data-query="status:outdated"')
    expect(last_response.body).not_to include("stack/ruby")

    get "/packages", q: "RUBY category:pde"
    expect(last_response.body).to include("stack/ruby")
    expect(last_response.body).not_to include("core/ppm")
  end

  it "shortens the home directory and keeps the filter from the address" do
    get "/spaces", q: "source:user"

    expect(last_response.body).to include("~/spaces/user/dev/gems", 'value="source:user"')
    expect(last_response.body).not_to include(Dir.home)
  end

  it "shows each space's coordinator, its holder and status" do
    get "/spaces"

    expect(last_response.body).to include('data-sort-key="coordinator"', "claude:5a52b1c0 (listening)")
  end

  it "shows a tool's error in place of its table" do
    store.put("machines", Anfs::Result.new(rows: nil, error: "pmm: <broken>", exit_code: 127))

    get "/machines"

    expect(last_response.body).to include("pmm list --json failed (exit 127)", "pmm: &lt;broken&gt;")
  end

  it "says Loading for a kind not read yet" do
    get "/skills"

    expect(last_response.body).to include("Loading")
  end

  describe "the events page" do
    let(:events) { Anfs::EventLog.new }
    let(:bus) { Anfs::BusStatus.new(log: ->(_) {}) }
    let(:app) do
      store = self.store
      jobs = self.jobs
      events = self.events
      bus = self.bus
      Class.new(described_class) do
        opts.merge!(store:, jobs:, events:, bus_status: bus)
      end.app
    end

    it "lists the latest events, newest first: time, type, description; space and by when asked for" do
      events.add({ "type" => "io.anfs.container.died", "subject" => "valkey_valkey_1", "source" => "/anfs/host",
                   "time" => "2026-10-23T19:22:07.804Z", "actor" => "podman" })
      events.add({ "type" => "io.anfs.report.filed", "subject" => "r-20261023-1", "spacepath" => "anfs-dev",
                   "source" => "/anfs/spaces/tkj76y3nfx", "time" => "2026-10-23T19:23:00Z",
                   "actor" => "claude:2e9431a0", "actorrole" => "maintainer" })
      events.add({ "type" => "io.cnfs.partitia.report.filed", "subject" => "4182",
                   "source" => "/cnfs/spaces/m2vq7cfr4k/partitia", "time" => "2026-10-23T19:24:00Z",
                   "actor" => "user:u7f3a" })

      get "/events?col=space&col=actor"

      body = last_response.body
      expect(body).to include('id="events"', "report.filed", "r-20261023-1", "anfs-dev",
                              "claude:2e9431a0 as maintainer", "container.died", "valkey_valkey_1", "host", "podman",
                              'src="/stream?show=events', "cnfs.partitia.report.filed", "m2vq7cfr4k")
      expect(body).not_to include("io.cnfs", ">partitia<")
      expect(body.index("report.filed")).to be < body.index("container.died")
      expect(body).to include("Bus: connecting")
    end

    it "pages the events, newest first, 50 a page, and says when a page is past the last" do
      120.times do |n|
        events.add({ "type" => "io.anfs.package.installed", "subject" => format("s%03d", n),
                     "source" => "/anfs/host", "time" => "2026-10-23T19:22:07Z" })
      end

      get "/events", page: "2"
      subjects = last_response.body.scan(/ppm installed (s\d{3})/).flatten
      expect(subjects).to eq((20..69).to_a.reverse.map { format("s%03d", it) })
      expect(last_response.body).to include("51–100 of 120 events", 'src="/stream?show=events&page=2"')

      get "/events", page: "4"
      expect(last_response.body).to include("There is no page 4", 'href="/events?page=3"')
    end

    it "says the bus is unreachable, why, and that lists are only reconciled" do
      bus.unreachable("cannot connect to nats://host.containers.internal:47222: Connection refused; next try in 5s", 5)

      get "/events"

      expect(last_response.body).to include("Bus unreachable", "Connection refused; next try in 5s", "every 5 minutes",
                                            "No events yet")
    end

    it "says the bus is broken, how to put core/nats right, and never to install chorus" do
      bus.broken("no reader password at /run/secrets/anfs-bus-reader: core/nats is broken or half-installed: " \
                 "reinstall it (ppm install -r core/nats), then pcm down ui && pcm up ui", 60)

      get "/events"

      expect(last_response.body).to include("Bus broken", "ppm install -r core/nats", "every 5 minutes")
      expect(last_response.body).not_to include("Bus off", "anfs install chorus")
    end

    it "shows the bus as the top bar's dot: its state and since when on hover, and in a popover on a click or " \
       "a tap; no line on the page (anfs-kygen)" do
      bus.connected("nats://host.containers.internal:47222")

      get "/events"

      body = last_response.body
      dot = body[/<button[^>]*class="bus-dot[^>]*>/]
      expect(dot).to include('popovertarget="bus-pop"', 'data-action="help#place"',
                             'title="Bus connected since Today at ',
                             "(nats://host.containers.internal:47222): lists change as events come.")
      pop = body[%r{<div id="bus-pop" popover.*?</div>}m]
      expect(pop).to include("Bus connected", "since <time", 'href="/events"')
      expect(body[%r{<main.*</main>}m]).not_to include('class="bus ')
    end

    it "shows the bus's state on the overview" do
      bus.connected("nats://host.containers.internal:47222")

      get "/"

      expect(last_response.body).to include("Bus connected", 'href="/events"')
    end
  end

  it "answers 404 for anything else" do
    get "/nope"
    expect(last_response.status).to eq(404)

    get "/stream", show: "nope"
    expect(last_response.status).to eq(404)
  end

  context "with no tools, as in a container before the toolkit API" do
    let(:store) do
      Anfs::Store.new.tap do |store|
        poller = Anfs::Poller.new(store:, hub: Anfs::Hub.new, cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
        Anfs::KINDS.each_value { poller.refresh(it) }
      end
    end

    it "serves every page, saying the tools are not reachable" do
      ["/system", *Anfs::KINDS.keys.map { "/#{it}" }].each do |path|
        get path

        expect(last_response).to be_ok, "#{path}: #{last_response.status}"
        expect(last_response.body).to include(Anfs::CLI::UNAVAILABLE)
      end
    end
  end

  it "refuses a request addressed to another host" do
    header "Host", "evil.example"
    get "/"

    expect(last_response.status).to eq(403)
  end

  it "allows scripts and styles from itself only" do
    get "/"

    csp = last_response.headers["content-security-policy"]
    nonce = last_response.body[/name="csp-nonce" content="([^"]+)"/, 1]
    expect(csp).to include("default-src 'self'", "style-src 'self' 'nonce-#{nonce}'",
                           "script-src 'self' 'nonce-#{nonce}'")
    # The one inline script: the import map, with the page's nonce
    expect(last_response.body.scan(/<script(?![^>]*src=)[^>]*>/))
      .to eq([%(<script type="importmap" nonce="#{nonce}" data-turbo-track="reload">)])
    expect(last_response.body).not_to match(/style=/)
  end

  it "links its modules by their content, through an import map, and has them revalidated (anfs-oyg9s)" do
    get "/"
    body = last_response.body
    map = JSON.parse(body[%r{<script type="importmap"[^>]*>(.*?)</script>}m, 1])["imports"]
    expect(map).to include("/app.js", "/prefs.js", "/local_time.js", "/controllers/filter_sidebar_controller.js",
                           "/vendor/stimulus.js", "/vendor/mermaid.js", "/controllers/diagram_controller.js")
    expect(map.values).to all(match(/\?v=\h{10}\z/))
    expect(map.keys.grep(/\.mjs\z/)).to be_empty # mermaid's chunks: by their plain paths, not in every page's map
    expect(body).to include(%(<script type="module" src="#{map.fetch("/app.js")}">), %(<script src="/theme.js?v=))
    expect(body.index('type="importmap"')).to be < body.index('type="module"')

    get map.fetch("/local_time.js")
    expect(last_response).to be_ok
    expect(last_response.headers["cache-control"]).to eq("no-cache")
    expect(last_response.body).to include("export function dayStyle")

    get "/vendor/mermaid/13.0.0/mermaid.esm.min.mjs"
    expect(last_response).to be_ok
    expect(last_response.headers["content-type"]).to match(%r{\A(text|application)/javascript})
  end

  it "versions a path by its content, and leaves one it does not have as it is" do
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.js"), "one")
      roots = { "/plugins/x" => dir }
      first = Anfs::Assets.path("/plugins/x/a.js", roots)
      expect(first).to match(%r{\A/plugins/x/a\.js\?v=\h{10}\z})
      File.write(File.join(dir, "a.js"), "two!")
      expect(Anfs::Assets.path("/plugins/x/a.js", roots)).not_to eq(first)
      expect(Anfs::Assets.path("/plugins/x/../../etc/passwd", roots)).to eq("/plugins/x/../../etc/passwd")
      expect(Anfs::Assets.path("/elsewhere.js", roots)).to eq("/elsewhere.js")
    end
  end

  describe "long lists, a page at a time (anfs-i1rk)" do
    let(:store) do
      packages = (1..120).map do |n|
        { "package" => "#{n <= 70 ? "stack" : "core"}/p#{format("%03d", n)}", "status" => "installed",
          "version" => "0.1.0", "description" => nil, "categories" => n.even? ? %w[even] : [] }
      end
      store_with(ROWS.merge("packages" => packages))
    end

    def names = last_response.body.scan(%r{(?:stack|core)/<wbr>(p\d{3})}).flatten

    it "shows 50 rows, groups within the page saying their whole size, and the pages under them" do
      get "/packages"

      expect(names).to eq((1..50).map { format("p%03d", it) })
      expect(last_response.body).to include("<strong>stack</strong>", '<span class="muted">70 packages</span>')
      expect(last_response.body).not_to include("<strong>core</strong>")
      expect(last_response.body).to include("1–50 of 120 packages")
      expect(last_response.body).to match(%r{href="/packages\?page=2"[^>]*rel="next"})
    end

    it "shows page 2's rows, a group carried over, and keeps the filter and per in its links" do
      get "/packages", page: "2"
      expect(names).to eq((51..100).map { format("p%03d", it) })
      expect(last_response.body).to include("<strong>stack</strong>", "<strong>core</strong>",
                                            '<span class="muted">50 packages</span>')

      get "/packages", q: "category:even", per: "20", page: "2"
      expect(names).to eq((42..80).step(2).map { format("p%03d", it) })
      expect(last_response.body).to include("21–40 of 60 packages")
      expect(last_response.body).to match(%r{href="/packages\?q=category%3Aeven&per=20"[^>]*rel="prev"})
      expect(last_response.body).to match(%r{href="/packages\?q=category%3Aeven&page=3&per=20"[^>]*rel="next"})
      expect(last_response.body).to include('name="back" value="q=category%3Aeven&page=2&per=20"')
      expect(last_response.body)
        .to include('src="/stream?show=packages&q=category%3Aeven&page=2&per=20"')
    end

    it "says a page past the last is not there, and links the last" do
      get "/packages", page: "9"

      expect(last_response).to be_ok
      expect(names).to be_empty
      expect(last_response.body).to include("There is no page 9", 'href="/packages?page=3"')
    end

    it "renders the event stream's panel for the page it was opened with" do
      store = self.store
      klass = Class.new(described_class) { opts[:store] = store }
      watch = klass.new(Rack::MockRequest.env_for("/stream")).send(:watch, "packages", { "page" => "3" })

      expect(watch.content.call.call).to include("101–120 of 120 packages")
    end

    it "answers an action with the page it was posted from" do
      jobs = self.jobs
      allow(jobs).to receive(:start)
      get "/packages"
      token = last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      delete "/packages/core/p120", { back: "page=3" }, "HTTP_ORIGIN" => "http://localhost",
                                                        "HTTP_X_CSRF_TOKEN" => token

      expect(last_response.body).to include("101–120 of 120 packages")
    end
  end

  describe "actions" do
    let(:origin) { { "HTTP_ORIGIN" => "http://localhost" } }

    # The verb on the row (Kind#action_request), with the session's CSRF token as Turbo sends it
    def act(kind, verb, subject, env = origin, token: csrf_token(env))
      method, path = Anfs::KINDS.fetch(kind).action_request(verb, subject)
      send(method, path, {}, env.merge(token ? { "HTTP_X_CSRF_TOKEN" => token } : {}))
    end

    def csrf_token(env = origin)
      @csrf_token ||= begin
        get "/", {}, env
        last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      end
    end

    it "offers each row the one thing that can be done to it" do
      get "/packages", all: "1"
      expect(last_response.body).to include('<form method="delete" action="/packages/stack/ruby"',
                                            '<form method="post" action="/packages/stack/node/install"')
      expect(last_response.body).to include('data-turbo-confirm="Remove stack/ruby?"')

      get "/containers", all: "1"
      expect(last_response.body).to include('action="/containers/stack/postgres/down"',
                                            'action="/containers/stack/redis/up"')

      get "/machines"
      expect(last_response.body).to include('action="/machines/local/debian-13/down"', 'action="/machines/web1/up"')
    end

    it "offers install or remove on spaces, build on unbuilt or stale images, " \
       "install on skills partial, missing or replaced" do
      ok = ->(rows) { Anfs::Result.new(rows:, error: nil, exit_code: 0) }
      store.put("images", ok[[{ "image" => "core/debian-13", "status" => "built", "arch" => "arm64" },
                              { "image" => "core/fedora-44", "status" => "unbuilt", "arch" => nil },
                              { "image" => "core/alpine", "status" => "stale", "arch" => "arm64" },
                              { "image" => "user/debian-13", "status" => "shadowed", "arch" => nil },
                              { "image" => "gone", "status" => "unbuilt", "arch" => nil }]])
      store.put("skills", ok[[{ "skill" => "pony/ponytail:ponytail", "status" => "partial", "how" => "npx" },
                              { "skill" => "stack/hello", "status" => "ok", "how" => "link" },
                              { "skill" => "stack/bye", "status" => "replaced", "how" => "link" },
                              { "skill" => "o/r", "status" => "waiting", "how" => "npx" }]])

      get "/spaces", all: "1"
      expect(last_response.body).to include('<form method="delete" action="/spaces/user/dev/gems"',
                                            'action="/spaces/user/dev/old/install"')

      get "/images"
      expect(last_response.body.scan(%r{action="/images/([^"]+)/build"})).to eq([["core/alpine"], ["core/fedora-44"]])
      # attention (stale) first

      get "/skills"
      expect(last_response.body.scan(%r{action="/skills/([^"]+)/install"}))
        .to eq([["stack/bye"], ["pony/ponytail:ponytail"]]) # bad (replaced) before warn (partial)
    end

    it "offers nothing on kinds without actions, nor on rows whose status offers none" do
      get "/stacks"
      expect(last_response.body).not_to include('<form method="post"', '<form method="delete"')

      get "/sources" # dirty and clean: nothing to push
      expect(last_response.body).not_to include('<form method="post"', '<form method="delete"')
    end

    it "offers push on a source with unpushed commits, dirty or not, and starts anfs src push" do
      rows = [{ "source" => "stack", "status" => "unpushed" }, { "source" => "user", "status" => "dirty, unpushed" },
              { "source" => "core", "status" => "dirty" }, { "source" => "lab", "status" => "no upstream" }]
      store.put("sources", Anfs::Result.new(rows:, error: nil, exit_code: 0))

      get "/sources"
      expect(last_response.body.scan(%r{action="/sources/([^"]+)/push"})).to eq([["stack"], ["user"]])
      expect(last_response.body).to include('data-turbo-confirm="Push stack?"', 'data-turbo-confirm="Push user?"')

      act "sources", "push", "stack"
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("sources"), "push", "stack")

      act "sources", "push", "core"
      expect(last_response.status).to eq(422)

      act "sources", "push", "user", origin.merge("REMOTE_ADDR" => "192.168.1.20")
      expect(last_response.status).to eq(403)
    end

    it "offers push on a space's repository with unpushed commits, confirmed, and starts wsm repo push" do
      rows = [{ "repository" => "lgat/next/app", "status" => "unpushed" },
              { "repository" => "lgat/next/spec", "status" => "dirty, unpushed" },
              { "repository" => "lgat/next/docs", "status" => "no upstream" },
              { "repository" => "lgat/next/web", "status" => "missing" }]
      store.put("repos", Anfs::Result.new(rows:, error: nil, exit_code: 0))

      get "/repos"
      expect(last_response.body.scan(%r{action="/repos/([^"]+)/push"})).to eq([["lgat/next/app"], ["lgat/next/spec"]])
      expect(last_response.body).to include('data-turbo-confirm="Push lgat/next/app?"',
                                            'action="/repos/lgat/next/web/install"')

      act "repos", "push", "lgat/next/app"
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("repos"), "push", "lgat/next/app")

      act "repos", "push", "lgat/next/docs" # no upstream: nothing to push to, so not offered
      expect(last_response.status).to eq(422)
    end

    it "starts the job and answers with the panel as a Turbo Stream" do
      act "packages", "install", "stack/node"

      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("packages"), "install", "stack/node")
      expect(last_response.headers["content-type"]).to start_with("text/vnd.turbo-stream.html")
      expect(last_response.body).to start_with('<turbo-stream action="replace" target="panel-packages">')
    end

    it "shows a running job in place of the button, and a failed one beside it" do
      job = Anfs::Jobs::Job.new("ab12", "packages", "stack/node", "install", [], "running", nil, ["ppm: boom"])
      allow(jobs).to receive(:latest).with("packages").and_return("stack/node" => job)

      get "/packages", all: "1"
      expect(last_response.body).to include('<a href="/commands/ab12" class="busy">install…</a>')
      expect(last_response.body).not_to include('action="/packages/stack/node/install"')

      job.status = "failed"
      get "/packages", all: "1"
      expect(last_response.body).to include("install failed", 'action="/packages/stack/node/install"')
      expect(last_response.body).to include('<a href="/commands/ab12" class="reason">ppm: boom</a>')
    end

    it "refuses anything a row does not offer" do
      [%w[packages remove stack/node], %w[packages install stack/nope],
       %w[containers up stack/postgres], %w[containers up postgres],
       %w[sources update stack]].each do |kind, verb, subject|
        act kind, verb, subject
        expect(last_response.status).to eq(422)
      end
      # no row is named so; remove is DELETE only; the old /action path is gone
      act "packages", "install", "-f"
      expect(last_response.status).to eq(404)
      post "/packages/stack/ruby/remove", {}, origin.merge("HTTP_X_CSRF_TOKEN" => csrf_token)
      expect(last_response.status).to eq(404)
      post "/packages/action", { verb: "install", subject: "stack/node" },
           origin.merge("HTTP_X_CSRF_TOKEN" => csrf_token)
      expect(last_response.status).to eq(404)
      expect(jobs).not_to have_received(:start)
    end

    it "refuses an action without the session's CSRF token, or with another's" do
      act "packages", "install", "stack/node", token: nil
      expect(last_response.status).to eq(403)

      act "packages", "install", "stack/node", token: "x" * 43
      expect(last_response.status).to eq(403)
      expect(jobs).not_to have_received(:start)
    end

    it "refuses a post from another site" do
      act "packages", "install", "stack/node", { "HTTP_ORIGIN" => "http://evil.example" }
      expect(last_response.status).to eq(403)

      act "packages", "install", "stack/node", {}
      expect(last_response.status).to eq(403)
      expect(jobs).not_to have_received(:start)
    end

    it "keeps actions to this machine unless told otherwise" do
      remote = origin.merge("REMOTE_ADDR" => "192.168.1.20")

      get "/packages", {}, remote
      expect(last_response.body).not_to include('<form method="post"')

      act "packages", "install", "stack/node", remote
      expect(last_response.status).to eq(403)
    end

    context "when published on loopback only" do
      let(:local_only) { true }

      it "lets the forwarded requests act: only this machine reaches it" do
        forwarded = origin.merge("REMOTE_ADDR" => "192.168.127.1")

        get "/packages", {}, forwarded
        expect(last_response.body).to include("<form")

        act "packages", "install", "stack/node", forwarded
        expect(jobs).to have_received(:start)
      end
    end
  end

  describe "activity" do
    let(:job) do
      Anfs::Jobs::Job.new("ab12", "packages", "stack/node", "install", %w[ppm install -y stack/node], "failed", 1,
                          ["ppm: <no>"], Time.now)
    end
    let(:jobs) { instance_double(Anfs::Jobs, latest: {}, all: [job]) }

    before { allow(jobs).to receive(:[]) { |id| job if id == "ab12" } }

    it "has no Commands page: /commands and Activity's /jobs go to Events, an old /jobs/<id> to its command " \
       "(anfs-pl69r)" do
      get "/commands", page: "2"
      expect(last_response.status).to eq(301)
      expect(last_response.location).to eq("/events")

      get "/jobs"
      expect(last_response.status).to eq(301)
      expect(last_response.location).to eq("/events")

      get "/jobs/ab12"
      expect(last_response.location).to eq("/commands/ab12")
    end

    it "links today's failed commands from Home to the latest's output" do
      get "/"
      expect(last_response.body).to include('href="/commands/ab12"', "commands failed today")
    end

    it "shows a job's output, and 404 for one it does not know" do
      get "/commands/ab12"
      expect(last_response.body).to include('id="job-ab12"', "failed (exit 1)", "ppm: &lt;no&gt;")
      expect(last_response.body).to match(%r{<a href="/events" class="[^"]*" aria-current="page">Events</a>})
      expect(last_response.body).to include("/stream?show=job:ab12")

      get "/commands/ffff"
      expect(last_response.status).to eq(404)
    end
  end
end
