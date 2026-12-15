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

    it "names a plugin that did not load on the overview" do
      plugins = described_class.new([broken])
      overview = Views::Overview.new(store: store_with({}), bus: Anfs::BusStatus.new(log: ->(_) {}).current,
                                     plugin_failures: plugins.failures).call

      expect(overview).to include("Plugin not loaded", broken, "boom")
    end
  end

  it "adds its nav entries after the kinds, before Events, with a count, the current one marked" do
    get "/hello/waiting"

    nav = last_response.body[%r{<nav class="site-nav.*</nav>}m]
    expect(nav).to match(%r{<a href="/hello" class="plugin-nav [^"]*">Hello</a>})
    waiting = %r{<a href="/hello/waiting" class="plugin-nav [^"]*" aria-current="page">Waiting<span class="count }
    expect(nav).to match(waiting).and match(%r{<span class="count [^"]*">2</span>})
    expect(nav.index("/skills")).to be < nav.index("/hello")
    expect(nav.index("/hello")).to be < nav.index("/events")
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

  it "keeps what it read for a while, and forgets it when told something changed" do
    3.times { get "/hello" }
    expect(reads.count(%w[ppm list])).to eq(1)

    ui.opts[:plugins]["hello"].changed!
    get "/hello"
    expect(reads.count(%w[ppm list])).to eq(2)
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
    expect(last_response.body).to include('<link rel="stylesheet" href="/plugins/hello/plugin.css">',
                                          '<script type="module" src="/plugins/hello/index.js">')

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

  describe "an action" do
    it "runs the argv the plugin gives as a job, and says so in place of #plugin-flash" do
      act "/hello/action", verb: "greet", subject: "alpha"

      expect(plugin_jobs.started).to eq([{ argv: %w[ppm install alpha], subject: "alpha", verb: "greet" }])
      expect(last_response.headers["content-type"]).to start_with("text/vnd.turbo-stream.html")
      expect(last_response.body).to include('<turbo-stream action="replace" target="plugin-flash">',
                                            "ppm install alpha")
    end

    it "is refused (422) when the plugin refuses it or has no such action" do
      act "/hello/action", verb: "greet", subject: "Alpha; rm"
      expect(last_response.status).to eq(422)
      act "/hello/action", verb: "nope", subject: "alpha"
      expect(last_response.status).to eq(422)
      expect(plugin_jobs.started).to be_empty
    end

    it "is refused (403) from another site, or another machine without remote actions" do
      post "/hello/action", { verb: "greet", subject: "alpha" }, { "HTTP_ORIGIN" => "http://evil.example" }
      expect(last_response.status).to eq(403)

      ui.opts[:local_only] = false
      post "/hello/action", { verb: "greet", subject: "alpha" },
           { "HTTP_ORIGIN" => "http://localhost", "REMOTE_ADDR" => "192.168.1.20" }
      expect(last_response.status).to eq(403)
      expect(plugin_jobs.started).to be_empty
    end
  end
end
