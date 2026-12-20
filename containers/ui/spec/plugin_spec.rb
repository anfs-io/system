# frozen_string_literal: true

require_relative "plugin_helper"

# The plugin seam (anfs-skck T005), held with the fixture plugin spec/fixtures/plugins/hello.
RSpec.describe "a ui plugin" do
  include PluginHelper

  let(:hello) { File.expand_path("fixtures/plugins/hello", __dir__) }
  let(:broken) { File.expand_path("fixtures/plugins/broken", __dir__) }
  let(:rows) { [{ "name" => "alpha" }, { "name" => "beta" }] }
  let(:reads) { [] }

  before do
    plugin_app(hello) do |argv|
      reads << argv
      next { "exit" => 2, "error" => "ppm: no such list" } if @failing

      argv == %w[ppm list] ? rows : [{ "name" => "gamma" }]
    end
  end

  describe Anfs::Plugins do
    it "loads the plugins ANFS_UI_PLUGINS lists, colon-separated" do
      expect(described_class.dirs({ "ANFS_UI_PLUGINS" => "/plugins/stack/chorus:/plugins/a/b" }))
        .to eq(%w[/plugins/stack/chorus /plugins/a/b])
      expect(described_class.dirs({})).to eq([])
    end

    it "skips one that fails to load, keeping its error, and loads the rest" do
      plugins = described_class.new([broken, hello], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))

      expect(plugins.map(&:name)).to eq(["hello"])
      expect(plugins.failures.map(&:dir)).to eq([broken])
      expect(plugins.failures.first.error).to include("RuntimeError: boom")
    end

    it "refuses a name the ui or a kind has, or a second plugin of the same name" do
      plugins = described_class.new([hello, hello], reserved: %w[packages], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
      expect(plugins.failures.map(&:error))
        .to eq(["Anfs::Plugin::Error: the name hello is taken (the ui's or another plugin's)"])

      plugins = described_class.new([hello], reserved: %w[hello])
      expect(plugins.failures.size).to eq(1)
    end

    it "refuses a branch the ui or another plugin answers" do
      plugins = described_class.new([hello], reserved: %w[greetings], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
      expect(plugins.failures.map(&:error))
        .to eq(["Anfs::Plugin::Error: the branch greetings is taken (the ui's or another plugin's)"])
    end

    it "finds what answers a top-level segment: its name, or a branch" do
      plugins = described_class.new([hello], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
      expect(plugins.at("hello").first.name).to eq("hello")
      expect(plugins.at("greetings").first.name).to eq("hello")
      expect(plugins.at("greetings").last).to equal(plugins["hello"].branches["greetings"])
      expect(plugins.at("nope")).to be_nil
    end

    it "names a plugin that did not load on the overview" do
      plugins = described_class.new([broken])
      overview = Views::Overview.new(store: store_with({}), bus: Anfs::BusStatus.new(log: ->(_) {}).current,
                                     plugin_failures: plugins.failures).call

      expect(overview).to include("Plugin not loaded", broken, "boom")
    end
  end

  it "is Work, the second place: its first page, its counts beside it, on a phone the counted page" do
    get "/hello/waiting"

    top = last_response.body[%r{<header class="site-nav.*?</header>}m]
    tabs = last_response.body[%r{<nav aria-label="Places" class="tab-bar.*?</nav>}m]
    expect(top).to match(%r{<a href="/hello" class="[^"]*" aria-current="page">Work<span class="count [^"]*" aria-label="2 waiting on you">2</span></a>}) # rubocop:disable Layout/LineLength
    expect(tabs.scan(/<a href="([^"]+)"/).flatten).to eq(%w[/ /hello/waiting /system /events])
  end

  it "is an entry in the rail's Work, its other navs its tree, the page's branch open, its count (anfs-nqwgb)" do
    get "/hello/waiting"

    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    expect(rail.scan(/<a href="([^"]+)" class="rail-link"[^>]* title="([^"]+)"/).first(3))
      .to eq([["/", "Home"], ["/spaces", "Spaces"], ["/hello", "Hello"]])
    expect(rail.scan(/<p id="rail-section-[a-z]+" class="rail-heading">([^<]+)</).flatten)
      .to eq(%w[Work Toolkit Observe])
    expect(rail).to include('<li class="rail-item" data-open="" data-tree="" data-current="branch">')
    expect(rail).to match(%r{<a href="/hello/waiting" class="rail-link" aria-current="page" data-depth="1">})
    expect(rail).to include('aria-label="2 waiting on you"', "rail-n-all", 'aria-expanded="true"')
  end

  it "puts its search in the top bar: a GET of the words to its page (anfs-hw0r8)" do
    get "/"

    top = last_response.body[%r{<header class="site-nav.*?</header>}m]
    expect(top).to include('<form action="/hello" method="get" role="search"')
    expect(top).to match(/<input id="top-search-q" type="search" name="q"[^>]*aria-label="Search the greetings"/)
    clear = /data-controller="search-clear".*<input id="top-search-q".*<button[^<]*hidden[^<]*data-search-clear/m
    expect(top).to match(clear) # its ×, hidden while it is empty (anfs-2zvbq)
    expect(Views::PluginNav.new.search).to be_nil
  end

  it "puts its attention on Home: a card of its lines, the first three, then how many more" do
    get "/"

    body = last_response.body
    expect(body).to include(">Waiting on you<", 'href="/hello/w/alpha"', ">alpha<", ">3 days<")
    expect(body.scan('href="/hello/w/').size).to eq(3)
    expect(body).to include(">1 more<")
  end

  it "serves its routes under its prefix, from what it read through the toolkit API" do
    get "/hello"

    expect(last_response).to be_ok
    expect(last_response.body).to include('<li data-keys-row="">alpha</li>', "beta", "<title>Hello · anfs</title>")
    expect(reads).to include(%w[ppm list])
    get "/hello/waiting"
    expect(last_response.body).to include("gamma")
    expect(reads).to include(%w[ppm list --status outdated])

    get "/hello/nope"
    expect(last_response.status).to eq(404)
  end

  it "serves a branch's routes at its own top-level path, as the plugin's, with no action there" do
    get "/greetings/alpha"

    expect(last_response).to be_ok
    expect(last_response.body).to include("<title>alpha · anfs</title>", "gamma")
    expect(reads).to include(%w[ppm show alpha])
    expect(write("/greetings/action", { "verb" => "greet", "subject" => "x" }, method: :post).status).to eq(404)
  end

  it "keeps what it read for a while, and forgets it when told something changed" do
    3.times { get "/hello" }
    expect(reads.count(%w[ppm list])).to eq(1)

    ui.opts[:plugins]["hello"].changed!
    get "/hello"
    expect(reads.count(%w[ppm list])).to eq(2)
  end

  it "serves what it read past its time while it reads again in the background (stale while revalidate)" do
    plugin = ui.opts[:plugins]["hello"]
    clock = 1000.0
    allow(plugin).to receive(:now) { clock }
    get "/hello"
    clock += Anfs::Plugin::READ_TTL + 1
    rows.replace([{ "name" => "delta" }])

    get "/hello"
    expect(last_response.body).to include("alpha") # the old answer, at once
    Thread.list.each { it.join(2) unless it == Thread.current || it.name }
    get "/hello"
    expect(last_response.body).to include("delta")

    clock += Anfs::Plugin::STALE_TTL + 1
    rows.replace([{ "name" => "epsilon" }])
    get "/hello"
    expect(last_response.body).to include("epsilon") # too old to serve: read first
  end

  it "says what broke on a page that raised, and the restart (pcm down ui && pcm up ui)" do
    ui.opts[:render_errors] = true
    get "/hello/boom"

    expect(last_response.status).to eq(500)
    expect(last_response.body).to include("The Hello page failed (the hello plugin)", "areas?",
                                          "pcm down ui &amp;&amp; pcm up ui", "<nav")
  end

  describe "in development (a reloader)" do
    let(:copy) { Dir.mktmpdir }
    let(:reloader) { Class.new { def require(path) = Dir[File.join(path, "**", "*.rb")].each { Kernel.load(it) } }.new }

    before { FileUtils.cp_r("#{hello}/.", copy) }
    after { FileUtils.rm_rf(copy) }

    def later(file, text)
      File.write(file, text)
      File.utime(Time.now + 5, Time.now + 5, file)
    end

    it "loads a plugin's lib/ and plugin.rb again when they change, no restart" do
      plugins = Anfs::Plugins.new([copy], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir), reloader:)
      expect(plugins["hello"].label).to eq("Hello")

      later(File.join(copy, "lib", "hello_words.rb"), "module HelloWords\n  def self.greeting = \"hi again\"\nend\n")
      later(File.join(copy, "plugin.rb"), File.read(File.join(copy, "plugin.rb")).sub('label: "Hello"', 'label: "Hi"'))
      plugins.refresh

      expect(plugins["hello"].label).to eq("Hi")
      expect(HelloWords.greeting).to eq("hi again")
    ensure
      Kernel.load(File.join(hello, "lib", "hello_words.rb"))
    end

    it "keeps a plugin that no longer loads as a failure, and loads it when it is fixed" do
      plugins = Anfs::Plugins.new([copy], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir), reloader:)
      original = File.read(File.join(copy, "plugin.rb"))
      later(File.join(copy, "plugin.rb"), "raise 'half written'")
      plugins.refresh
      expect(plugins["hello"]).to be_nil
      expect(plugins.failures.map(&:error)).to eq(["RuntimeError: half written"])

      File.write(File.join(copy, "plugin.rb"), original)
      File.utime(Time.now + 10, Time.now + 10, File.join(copy, "plugin.rb"))
      plugins.refresh
      expect(plugins["hello"]).not_to be_nil
      expect(plugins.failures).to be_empty
    end

    it "does nothing without a reloader (production)" do
      plugins = Anfs::Plugins.new([copy], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
      later(File.join(copy, "plugin.rb"), "raise 'never loaded'")
      plugins.refresh
      expect(plugins["hello"]).not_to be_nil
    end
  end

  it "shows a read's failure" do
    @failing = true

    get "/hello"

    expect(last_response.body).to include("ppm: no such list")
  end

  it "renders markdown, never the HTML in it" do
    get "/hello"

    expect(last_response.body).to include("<strong>hi</strong>", "x")
    expect(last_response.body).not_to include("<script>x")
  end

  it "adds its script and stylesheet to every page, and serves its public/ at /plugins/<name>/" do
    get "/"
    plugin_css = %r{<link rel="stylesheet" href="/plugins/hello/plugin.css\?v=\h{10}" data-turbo-track="reload">}
    expect(last_response.body).to match(plugin_css)
    expect(last_response.body).to match(%r{<script type="module" src="/plugins/hello/index.js\?v=\h{10}">})
    expect(last_response.body).to match(%r{"/plugins/hello/index.js":"/plugins/hello/index.js\?v=\h{10}"})

    get "/plugins/hello/index.js"
    expect(last_response).to be_ok
    expect(last_response.headers["content-type"]).to include("javascript")
    expect(last_response.body).to include('from "/app.js"')

    get "/plugins/hello/../plugin.rb"
    expect(last_response.status).to eq(404)
    get "/plugins/nope/index.js"
    expect(last_response.status).to eq(404)
  end

  it "follows its page with a refresh when one of its commands ends, not a render" do
    get "/hello"
    expect(last_response.body).to include('src="/stream?show=plugin:hello"')
    expect(ui.allocate.send(:watch, "plugin:hello")).to have_attributes(target: nil, keys: ["plugin:hello"])
    expect(ui.allocate.send(:watch, "plugin:nope")).to be_nil
  end

  describe "its matchers and paths" do
    it "are Roda's on the app: a route matches by name, a path is a method, the same outside a request" do
      get "/hello/w/alpha"
      expect(last_response.body).to eq("/hello/w/alpha")
      get "/hello/w/Alpha1"
      expect(last_response.status).to eq(404)
      expect(ui.symbol_matchers).to include(:word)
      expect(ui.opts[:plugins]["hello"].paths.word_path("beta")).to eq("/hello/w/beta")
    end

    it "refuses a name Roda or another plugin has" do
      plugin = Anfs::Plugin.new("hi", label: "Hi", dir: hello)
      expect { plugin.matcher(:"bad name", /(x)/) }.to raise_error(Anfs::Plugin::Error)
      expect { plugin.matcher(:x, /x/) }.to raise_error(Anfs::Plugin::Error, /capture/)
      expect { plugin.path(:x) }.to raise_error(Anfs::Plugin::Error, /block/)

      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "plugin.rb"), <<~RUBY)
          Anfs::Plugin.define("other", label: "Other") { matcher(:word, /([a-z]+)/) }
        RUBY
        rest = File.join(dir, "rest")
        Dir.mkdir(rest)
        File.write(File.join(rest, "plugin.rb"), 'Anfs::Plugin.define("rest", label: "R") { matcher(:rest, /(.*)/) }')
        plugins = Anfs::Plugins.new([hello, dir, rest], cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
        expect(plugins.failures.map(&:error))
          .to eq(["Anfs::Plugin::Error: the matcher word is taken (Roda's or another plugin's)",
                  "Anfs::Plugin::Error: the matcher rest is taken (Roda's or another plugin's)"])
      end
    end
  end

  describe "a write" do
    let(:remote) { { "HTTP_ORIGIN" => "http://localhost", "REMOTE_ADDR" => "192.168.1.20" } }

    it "runs the argv the plugin's action gives as a job, and says so in place of #plugin-flash" do
      write "/hello/w/alpha", {}

      expect(plugin_jobs.started).to eq([{ argv: %w[ppm install alpha], subject: "alpha", verb: "greet" }])
      expect(last_response.headers["content-type"]).to start_with("text/vnd.turbo-stream.html")
      expect(last_response.body).to include('<turbo-stream action="replace" target="plugin-flash">',
                                            "ppm install alpha")
    end

    it "is refused (422) when the plugin has no such action" do
      write "/hello/w/alpha", {}, method: :delete
      expect(last_response.status).to eq(422)
      expect(plugin_jobs.started).to be_empty
    end

    it "is refused (403) without the session's CSRF token, or with another's" do
      token = csrf_token
      clear_cookies
      write "/hello/w/alpha", {}, token: token
      expect(last_response.status).to eq(403)
      custom_request("PATCH", "/hello/w/alpha", {}, { "HTTP_ORIGIN" => "http://localhost" })
      expect(last_response.status).to eq(403)
      expect(plugin_jobs.started).to be_empty
    end

    it "is refused (403) from another site, or another machine without remote actions" do
      token = csrf_token
      custom_request("PATCH", "/hello/w/alpha", {},
                     { "HTTP_ORIGIN" => "http://evil.example", "HTTP_X_CSRF_TOKEN" => token })
      expect(last_response.status).to eq(403)

      ui.opts[:local_only] = false
      custom_request("PATCH", "/hello/w/alpha", {},
                     remote.merge("HTTP_X_CSRF_TOKEN" => token))
      expect(last_response.status).to eq(403)
      expect(plugin_jobs.started).to be_empty
    end

    it "runs for another machine when remote actions are allowed" do
      token = csrf_token
      ui.opts.merge!(local_only: false, remote_actions: true)
      custom_request("PATCH", "/hello/w/alpha", {},
                     remote.merge("HTTP_X_CSRF_TOKEN" => token))
      expect(last_response).to be_ok
    end

    it "has no /<name>/action any more" do
      write "/hello/action", { verb: "greet", subject: "alpha" }, method: :post
      expect(last_response.status).to eq(404)
    end
  end
end
