# frozen_string_literal: true

require "plugin_helper"

# The plugin seam (anfs-skck T005), held with the fixture plugin test/fixtures/plugins/hello.
module HelloPlugin
  HELLO = File.expand_path("fixtures/plugins/hello", __dir__)
  BROKEN = File.expand_path("fixtures/plugins/broken", __dir__)

  def hello = HELLO
  def broken = BROKEN
end

class PluginsTest < UiTest
  include HelloPlugin

  test "loads the plugins _ANFS_UI_PLUGINS lists, colon-separated" do
    assert_equal %w[/plugins/stack/board /plugins/a/b],
                 Anfs::Plugins.dirs({ "_ANFS_UI_PLUGINS" => "/plugins/stack/board:/plugins/a/b" })
    assert_equal [], Anfs::Plugins.dirs({})
  end

  test "skips one that fails to load, keeping its error, and loads the rest" do
    plugins = Anfs::Plugins.new([broken, hello], rpc: NO_TOOLS)

    assert_equal ["hello"], plugins.map(&:name)
    assert_equal [broken], plugins.failures.map(&:dir)
    assert_has plugins.failures.first.error, "RuntimeError: boom"
  end

  test "refuses a name the ui or a kind has, or a second plugin of the same name" do
    plugins = Anfs::Plugins.new([hello, hello], reserved: %w[packages], rpc: NO_TOOLS)
    assert_equal ["Anfs::Plugin::Error: the name hello is taken (the ui's or another plugin's)"],
                 plugins.failures.map(&:error)

    assert_equal 1, Anfs::Plugins.new([hello], reserved: %w[hello], rpc: NO_TOOLS).failures.size
  end

  test "refuses a branch the ui or another plugin answers" do
    plugins = Anfs::Plugins.new([hello], reserved: %w[greetings], rpc: NO_TOOLS)
    assert_equal ["Anfs::Plugin::Error: the branch greetings is taken (the ui's or another plugin's)"],
                 plugins.failures.map(&:error)
  end

  test "finds what answers a top-level segment: its name, or a branch" do
    plugins = Anfs::Plugins.new([hello], rpc: NO_TOOLS)
    assert_equal "hello", plugins.at("hello").first.name
    assert_equal "hello", plugins.at("greetings").first.name
    assert_same plugins["hello"].branches["greetings"], plugins.at("greetings").last
    assert_nil plugins.at("nope")
  end

  test "names a plugin that did not load on the overview" do
    plugins = Anfs::Plugins.new([broken], rpc: NO_TOOLS)
    overview = Views::Overview.new(store: store_with({}), bus: Anfs::BusStatus.new(log: ->(_) {}).current,
                                   plugin_failures: plugins.failures).call

    assert_has overview, "Plugin not loaded", broken, "boom"
  end
end

# The hello plugin loaded, its reads kept (@reads), failing when @failing
module HelloApp
  include HelloPlugin

  def setup
    @rows = [{ "package" => "alpha" }, { "package" => "beta" }]
    @reads = []
    plugin_app(hello) do |method, params|
      @reads << [method, params]
      @on_read&.call(method, params)
      next { "exit" => 2, "error" => "ppm: no such list" } if @failing

      [method, params] == ["ppm.package.list", {}] ? @rows : [{ "package" => "gamma" }]
    end
  end
end

class HelloPluginTest < PluginTest
  include HelloApp

  test "is Work, the second place: its first page, its counts beside it, on a phone the counted page" do
    get "/admin/hello/waiting"

    top = last_response.body[%r{<header class="site-nav.*?</header>}m]
    tabs = last_response.body[%r{<nav aria-label="Places" class="tab-bar.*?</nav>}m]
    assert_match %r{<a href="/admin/hello" class="[^"]*" aria-current="page">Work<span class="count [^"]*" aria-label="2 waiting on you">2</span></a>}, top # rubocop:disable Layout/LineLength
    assert_equal %w[/admin /admin/hello/waiting /admin/packages /admin/events], tabs.scan(/<a href="([^"]+)"/).flatten
  end

  test "reads the page's frame at once: the stale banner beside the plugins' counts (jersey anfs-6deiy)" do
    latch = Latch.new(2)
    met = Queue.new
    stale = Object.new
    stale.define_singleton_method(:message) { (met << [:stale, latch.meet]) && nil }
    stale.define_singleton_method(:started_version) { nil }
    ui.opts[:stale] = stale
    @on_read = ->(method, params) { met << [:count, latch.meet] if [method, params] == ["ppm.package.list", {}] }
    get "/admin/hello/waiting"

    assert_predicate last_response, :ok?
    assert_equal [[:count, true], [:stale, true]], [met.pop(timeout: 5), met.pop(timeout: 5)].sort
  end

  test "reads a browser's page's frame beside its content, not after it (jersey anfs-6deiy)" do
    latch = Latch.new(2)
    met = Queue.new
    @on_read = lambda do |method, params|
      met << [params.empty? ? :count : :content, latch.meet] if method == "ppm.package.list"
    end
    header "Accept", "text/html"
    get "/admin/hello/waiting"

    assert_predicate last_response, :ok?
    assert_equal [[:content, true], [:count, true]], [met.pop(timeout: 5), met.pop(timeout: 5)].sort
  end

  test "is an entry in the rail's Work, its other navs its tree, the page's branch open, its count (anfs-nqwgb)" do
    get "/admin/hello/waiting"

    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_equal [["/admin", "Admin"], ["/admin/spaces", "Spaces"], ["/admin/hello", "Hello"]],
                 rail.scan(/<a href="([^"]+)" class="rail-link"[^>]* title="([^"]+)"/).first(3)
    assert_equal %w[Work Toolkit Observe],
                 rail.scan(/<p id="rail-section-[a-z]+" class="rail-heading">([^<]+)</).flatten
    assert_has rail, '<li class="rail-item" data-open="" data-tree="" data-current="branch">'
    assert_match %r{<a href="/admin/hello/waiting" class="rail-link" aria-current="page" data-depth="1">}, rail
    assert_has rail, 'aria-label="2 waiting on you"', "rail-n-all", 'aria-expanded="true"'
  end

  test "puts its search in the top bar: a GET of the words to its page (anfs-hw0r8)" do
    get "/admin"

    top = last_response.body[%r{<header class="site-nav.*?</header>}m]
    assert_has top, '<form action="/admin/hello" method="get" role="search"'
    assert_match(/<input id="top-search-q" type="search" name="q"[^>]*aria-label="Search the greetings"/, top)
    clear = /data-controller="search-clear".*<input id="top-search-q".*<button[^<]*hidden[^<]*data-search-clear/m
    assert_match clear, top # its ×, hidden while it is empty (anfs-2zvbq)
    assert_nil Views::PluginNav.new.search
  end

  test "puts its attention on Home: a card of its lines, the first three, then how many more" do
    get "/admin"

    body = last_response.body
    assert_has body, ">Waiting on you<", 'href="/admin/hello/w/alpha"', ">alpha<", ">3 days<"
    assert_equal 3, body.scan('href="/admin/hello/w/').size
    assert_has body, ">1 more<"
  end

  test "serves its routes under its prefix, from what it read through the toolkit API" do
    get "/admin/hello"

    assert last_response.ok?
    assert_has last_response.body, '<li data-keys-row="">alpha</li>', "beta", "<title>Hello · anfs</title>"
    assert_includes @reads, ["ppm.package.list", {}]
    get "/admin/hello/waiting"
    assert_has last_response.body, "gamma"
    assert_includes @reads, ["ppm.package.list", { "status" => "outdated" }]

    get "/admin/hello/nope"
    assert_equal 404, last_response.status
  end

  test "serves a branch's routes at its own top-level path, as the plugin's" do
    get "/admin/greetings/alpha"

    assert last_response.ok?
    assert_has last_response.body, "<title>alpha · anfs</title>", "gamma"
    assert_includes @reads, ["ppm.package.show", { "package" => "alpha" }]
  end

  test "keeps what it read for a while, and forgets it when told something changed" do
    3.times { get "/admin/hello" }
    assert_equal 1, @reads.count(["ppm.package.list", {}])

    ui.opts[:plugins]["hello"].changed!
    get "/admin/hello"
    assert_equal 2, @reads.count(["ppm.package.list", {}])
  end
end

# Its pages' own parts: errors, markdown, assets, the refresh after a command
class HelloPluginPagesTest < PluginTest
  include HelloApp

  test "says what broke on a page that raised, and the restart (pcm down ui && pcm up ui)" do
    ui.opts[:render_errors] = true
    get "/admin/hello/boom"

    assert_equal 500, last_response.status
    assert_has last_response.body, "The Hello page failed (the hello plugin)", "areas?",
               "pcm down ui &amp;&amp; pcm up ui", "<nav"
  end

  test "shows a read's failure" do
    @failing = true

    get "/admin/hello"

    assert_has last_response.body, "ppm: no such list"
  end

  test "renders markdown, never the HTML in it" do
    get "/admin/hello"

    assert_has last_response.body, "<strong>hi</strong>", "x"
    refute_has last_response.body, "<script>x"
  end

  test "adds its script and stylesheet to every page, and serves its public/ at /plugins/<name>/" do
    get "/admin"
    assert_match %r{<link rel="stylesheet" href="/plugins/hello/plugin.css\?v=\h{10}" data-turbo-track="reload">},
                 last_response.body
    assert_match %r{<script type="module" src="/plugins/hello/index.js\?v=\h{10}">}, last_response.body
    assert_match %r{"/plugins/hello/index.js":"/plugins/hello/index.js\?v=\h{10}"}, last_response.body

    get "/plugins/hello/index.js"
    assert last_response.ok?
    assert_has last_response.headers["content-type"], "javascript"
    assert_has last_response.body, 'from "/app.js"'

    get "/plugins/hello/../plugin.rb"
    assert_equal 404, last_response.status
    get "/plugins/nope/index.js"
    assert_equal 404, last_response.status
  end

  test "follows its page with a refresh when one of its commands ends, not a render" do
    get "/admin/hello"
    assert_has last_response.body, 'src="/updates/plugin:hello"'
    assert_attributes ui.allocate.send(:watch, "plugin:hello"), target: nil, keys: ["plugin:hello"]
    assert_nil ui.allocate.send(:watch, "plugin:nope")
  end
end

# Its cache on a clock of the test's: past READ_TTL the old answer is served at once while the
# background read (on the clock's thread) brings the new one; past STALE_TTL it is read first.
class PluginCacheTest < AppTest
  include HelloPlugin

  def setup
    @clock = ManualClock.new
    @rows = [{ "package" => "alpha" }]
    tools = FakeTools.new(clock: @clock) { |method, params| [method, params] == ["ppm.package.list", {}] ? @rows : [] }
    plugins = Anfs::Plugins.new([hello], rpc: tools, clock: @clock)
    @app = Class.new(App) do
      opts.merge!(plugins:, rpc: tools, store: store_with({}), local_only: true)
      plugins.mount(self)
    end.app
    header "Host", "localhost"
  end

  def teardown = @clock.stop

  attr_reader :app

  test "serves what it read past its time while it reads again in the background (stale while revalidate)" do
    get "/admin/hello"
    @clock.advance(Anfs::Plugin::READ_TTL + 1)
    @rows = [{ "package" => "delta" }]

    get "/admin/hello"
    assert_has last_response.body, "alpha" # the old answer, at once
    @clock.settle
    get "/admin/hello"
    assert_has last_response.body, "delta"

    @clock.advance(Anfs::Plugin::STALE_TTL + 1)
    @rows = [{ "package" => "epsilon" }]
    get "/admin/hello"
    assert_has last_response.body, "epsilon" # too old to serve: read first
  end
end

class PluginReloadTest < UiTest
  include HelloPlugin

  RELOADER = Class.new { def require(path) = Dir[File.join(path, "**", "*.rb")].each { Kernel.load(it) } }.new

  def setup
    @copy = Dir.mktmpdir
    FileUtils.cp_r("#{hello}/.", @copy)
  end

  def teardown = FileUtils.rm_rf(@copy)

  def later(file, text)
    File.write(file, text)
    File.utime(Time.now + 5, Time.now + 5, file)
  end

  test "loads a plugin's lib/ and plugin.rb again when they change, no restart" do
    plugins = Anfs::Plugins.new([@copy], rpc: NO_TOOLS, reloader: RELOADER)
    assert_equal "Hello", plugins["hello"].label

    later(File.join(@copy, "lib", "hello_words.rb"), "module HelloWords\n  def self.greeting = \"hi again\"\nend\n")
    later(File.join(@copy, "plugin.rb"), File.read(File.join(@copy, "plugin.rb")).sub('label: "Hello"', 'label: "Hi"'))
    plugins.refresh

    assert_equal "Hi", plugins["hello"].label
    assert_equal "hi again", HelloWords.greeting
  ensure
    Kernel.load(File.join(hello, "lib", "hello_words.rb"))
  end

  test "keeps a plugin that no longer loads as a failure, and loads it when it is fixed" do
    plugins = Anfs::Plugins.new([@copy], rpc: NO_TOOLS, reloader: RELOADER)
    original = File.read(File.join(@copy, "plugin.rb"))
    later(File.join(@copy, "plugin.rb"), "raise 'half written'")
    plugins.refresh
    assert_nil plugins["hello"]
    assert_equal ["RuntimeError: half written"], plugins.failures.map(&:error)

    File.write(File.join(@copy, "plugin.rb"), original)
    File.utime(Time.now + 10, Time.now + 10, File.join(@copy, "plugin.rb"))
    plugins.refresh
    refute_nil plugins["hello"]
    assert_empty plugins.failures
  end

  test "does nothing without a reloader (production)" do
    plugins = Anfs::Plugins.new([@copy], rpc: NO_TOOLS)
    later(File.join(@copy, "plugin.rb"), "raise 'never loaded'")
    plugins.refresh
    refute_nil plugins["hello"]
  end
end

class PluginPathsTest < PluginTest
  include HelloPlugin

  def setup = plugin_app(hello) { [] }

  test "are Roda's on the app: a route matches by name, a path is a method, the same outside a request" do
    get "/admin/hello/w/alpha"
    assert_equal "/admin/hello/w/alpha", last_response.body
    get "/admin/hello/w/Alpha1"
    assert_equal 404, last_response.status
    assert_includes ui.symbol_matchers, :word
    assert_equal "/hello/w/beta", ui.opts[:plugins]["hello"].paths.word_path("beta")
  end

  test "refuses a name Roda or another plugin has" do
    plugin = Anfs::Plugin.new("hi", label: "Hi", dir: hello, rpc: NO_TOOLS)
    assert_raises(Anfs::Plugin::Error) { plugin.matcher(:"bad name", /(x)/) }
    assert_match(/capture/, assert_raises(Anfs::Plugin::Error) { plugin.matcher(:x, /x/) }.message)
    assert_match(/block/, assert_raises(Anfs::Plugin::Error) { plugin.path(:x) }.message)

    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "plugin.rb"), <<~RUBY)
        Anfs::Plugin.define("other", label: "Other") { matcher(:word, /([a-z]+)/) }
      RUBY
      rest = File.join(dir, "rest")
      Dir.mkdir(rest)
      File.write(File.join(rest, "plugin.rb"), 'Anfs::Plugin.define("rest", label: "R") { matcher(:rest, /(.*)/) }')
      plugins = Anfs::Plugins.new([hello, dir, rest], rpc: NO_TOOLS)
      assert_equal ["Anfs::Plugin::Error: the matcher word is taken (Roda's or another plugin's)",
                    "Anfs::Plugin::Error: the matcher rest is taken (Roda's or another plugin's)"],
                   plugins.failures.map(&:error)
    end
  end
end

# A write: the guard on a plugin's writes, held here once for every plugin (plugin_helper's write)
class PluginWriteTest < PluginTest
  include HelloPlugin

  REMOTE = { "HTTP_ORIGIN" => "http://localhost", "REMOTE_ADDR" => "192.168.1.20" }.freeze

  def setup = plugin_app(hello) { [] }

  test "runs the request the plugin's action makes as a job, and says so in place of #plugin-flash" do
    write "/admin/hello/w/alpha", {}

    assert_equal [{ request: Anfs::Request.of("ppm.package.install", package_spec: "alpha"), subject: "alpha", verb: "greet" }],
                 plugin_jobs.started
    assert last_response.headers["content-type"].start_with?("text/vnd.turbo-stream.html")
    assert_has last_response.body, '<turbo-stream action="replace" target="plugin-flash">',
               "ppm.package.install package_spec=alpha"
  end

  test "is refused (422) when the plugin has no such action" do
    write "/admin/hello/w/alpha", {}, method: :delete
    assert_equal 422, last_response.status
    assert_empty plugin_jobs.started
  end

  test "is refused (403) without the session's CSRF token, or with another's" do
    token = csrf_token
    clear_cookies
    write "/admin/hello/w/alpha", {}, token: token
    assert_equal 403, last_response.status
    custom_request("PATCH", "/admin/hello/w/alpha", {}, { "HTTP_ORIGIN" => "http://localhost" })
    assert_equal 403, last_response.status
    assert_empty plugin_jobs.started
  end

  test "is refused (403) from another site, or another machine without remote actions" do
    token = csrf_token
    custom_request("PATCH", "/admin/hello/w/alpha", {},
                   { "HTTP_ORIGIN" => "http://evil.example", "HTTP_X_CSRF_TOKEN" => token })
    assert_equal 403, last_response.status

    ui.opts[:local_only] = false
    custom_request("PATCH", "/admin/hello/w/alpha", {}, REMOTE.merge("HTTP_X_CSRF_TOKEN" => token))
    assert_equal 403, last_response.status
    assert_empty plugin_jobs.started
  end

  test "runs for another machine when remote actions are allowed" do
    token = csrf_token
    ui.opts.merge!(local_only: false, remote_actions: true)
    custom_request("PATCH", "/admin/hello/w/alpha", {}, REMOTE.merge("HTTP_X_CSRF_TOKEN" => token))
    assert last_response.ok?
  end
end

# A plugin's pages inside an organisation (Anfs::Plugin#organization_pages, anfs-ky0g6): /<org>/hello
class PluginOrganizationPagesTest < PluginTest
  include HelloPlugin

  def setup
    plugin_app(hello) { [] }
    orgs = [{ "organization" => "lgat", "origin" => nil, "resolve" => "auto", "priority" => 1, "layer" => "machine",
              "ui" => true, "sources" => [] }]
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }))
  end

  test "answers its pages under an organisation, with the organisation's rail" do
    get "/lgat/hello"

    assert last_response.ok?
    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_has rail, 'href="/lgat"', 'href="/lgat/hello"', 'href="/lgat/packages"'
    refute_has rail, 'href="/admin/hello/waiting"'
  end

  test "keeps its pages in Admin as well, and its branch outside the organisation" do
    get "/admin/hello"
    assert last_response.ok?
    get "/lgat/greetings/alpha"
    assert_equal 404, last_response.status
  end

  test "puts its figures on the organisation's Home: a tile each, its own links placed there" do
    get "/lgat"

    figures = last_response.body[%r{<section aria-label="Greetings" class="org-figures.*?</section>}m]
    refute_nil figures
    assert_has figures, 'href="/lgat/hello"', 'href="/lgat/hello/waiting"', "for lgat", ">4<", ">12<", "text-warning"
  end

  test "leaves an unscoped attention off the organisation's Home" do
    get "/lgat"

    refute_has last_response.body, "alpha"
  end

  test "answers its pages in a space of the organisation too: /<org>/<space path>/<page>" do
    ui.opts[:store] = store_with("spaces" => [{ "space" => "lgat/web", "status" => "ok", "dir" => "/s/lgat/web",
                                                "note" => nil, "id" => "aaaaaaaaaa", "holder" => nil }])
    get "/lgat/web/hello"
    assert last_response.ok?
    # its rail's entry is the space's page (anfs-r569a), its own links placed there
    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_includes rail, 'href="/lgat/web/hello"'
    refute_includes rail, 'href="/lgat/hello"'
    get "/lgat/nope/hello"
    assert_equal 404, last_response.status
  end

  test "a kind of the register its plugin offers is its page, not the catalog's" do
    hello_kind = { "kind" => "hello", "type" => "resource", "noun" => "hello", "tool" => "hello",
                   "manifest" => "hello.yml", "package" => "hello", "flags" => [] }
    tools = FakeTools.new({ "anfs.kind.list" => [*FakeTools::CATALOG_KINDS, hello_kind] })
    ui.opts[:catalog] = Anfs::Catalog.new(rpc: tools)
    get "/lgat/hello"

    assert last_response.ok?
    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_equal 1, rail.scan('href="/lgat/hello"').size
    assert_has rail, 'href="/lgat/people"'
  end

  test "refuses an organisation page that is not a space's resource: a kind of the register, or reserved-names'" do
    words = Anfs::ReservedNames.resources
    Anfs::ReservedNames.instance_variable_set(:@resources, words.except("hello"))
    plugins = Anfs::Plugins.new([hello], rpc: NO_TOOLS)
    assert_has plugins.failures.first.error, "organization_pages hello: not a space's resource", "hello resource"
  ensure
    Anfs::ReservedNames.instance_variable_set(:@resources, words) if words
  end

  test "takes a kind of the register for an organisation page, and checks none when the register cannot be read" do
    words = Anfs::ReservedNames.resources
    assert_equal "wim", words["items"]
    assert_equal "agm", words["agents"]
    Anfs::ReservedNames.instance_variable_set(:@resources, nil)
    plugins = Anfs::Plugins.new([hello], rpc: NO_TOOLS) # the register cannot be read: no check
    assert_empty plugins.failures
  ensure
    Anfs::ReservedNames.instance_variable_set(:@resources, words) if words
  end

  test "refuses an organisation page that is not its name or a branch" do
    plugin = Anfs::Plugin.new("odd", label: "Odd", dir: hello, rpc: NO_TOOLS)
    error = assert_raises(Anfs::Plugin::Error) { plugin.organization_pages "elsewhere" }
    assert_has error.message, "organization_pages elsewhere: not its name or a branch"
  end
end
