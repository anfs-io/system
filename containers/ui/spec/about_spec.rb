# frozen_string_literal: true

require_relative "spec_helper"

# About anfs (anfs-dcp1f): the top bar's logo, its popover, and the versions its lazy frame reads
RSpec.describe Anfs::About do
  def docs_with(files)
    Dir.mktmpdir.tap do |root|
      files.each do |file, text|
        path = File.join(root, file)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, text)
      end
    end
  end

  let(:sources) { Dir.mktmpdir }
  let(:bin) { Dir.mktmpdir }

  def release_yml(dir, version)
    FileUtils.mkdir_p(File.join(dir, "releases", "anfs"))
    File.write(File.join(dir, "releases", "anfs", "release.yml"), "# the release\nversion: #{version}\n")
  end

  def anfsd_says(version)
    File.write(File.join(bin, "anfsd"), "#!/bin/sh\necho #{version}\n")
    File.chmod(0o755, File.join(bin, "anfsd"))
  end

  describe ".whats_new" do
    let(:slugs) { %w[guides/dsm releases/0-50 releases/0-52 releases/1-0] }

    it "is the release's own page, by its major.minor (a pre-release's too)" do
      expect(described_class.whats_new("0.50.0", slugs)).to eq(["releases/0-50", "0.50"])
      expect(described_class.whats_new("0.52.0-dev.4", slugs)).to eq(["releases/0-52", "0.52"])
    end

    it "is the newest below it when the release has none yet (main's 0.51.0-dev.N); nil with none at all" do
      expect(described_class.whats_new("0.51.0-dev.3", slugs)).to eq(["releases/0-50", "0.50"])
      expect(described_class.whats_new(nil, slugs)).to eq(["releases/1-0", "1.0"])
      expect(described_class.whats_new("0.50.0", %w[guides/dsm])).to be_nil
    end
  end

  it "on the host: the release from the installed core's release definition, anfsd's own version, the ui's" do
    release_yml(File.join(sources, "core"), "0.51.0-dev.3")
    anfsd_says("v0.50.0")
    about = described_class.new(rpc: nil, sources:, bin_dir: bin, ui_version: -> { "0.51.0-dev.2" })

    versions = about.current

    expect(versions.to_h.slice(:release, :docs, :ui, :anfsd))
      .to eq(release: "0.51.0-dev.3", docs: "0.51.0-dev.3", ui: "0.51.0-dev.2", anfsd: "v0.50.0")
    expect(versions.docs_differ?).to be(false)
  end

  it "through the toolkit API: anfs.version's release and tools.anfsd" do
    answer = { "anfs" => "0.50.0", "release" => "0.50.0", "tools" => { "anfsd" => "v0.50.0" } }
    api = FakeAPI.new { |_request, reply| reply.call(rpc_ok(answer)) }
    about = described_class.new(rpc: Anfs::RPC.new(api.url, timeout: 2), ui_version: "0.50.0", sources:)

    versions = about.current

    expect([versions.release, versions.anfsd]).to eq(%w[0.50.0 v0.50.0])
    expect(api.connections(1).first.last)
      .to eq("jsonrpc" => "2.0", "id" => 1, "method" => "anfs.version", "params" => {})
  ensure
    api&.close
  end

  it "says unknown, never raises, when the toolkit API is not there" do
    about = described_class.new(rpc: Anfs::RPC.new("tcp://127.0.0.1:1", timeout: 1), ui_version: nil, sources:)

    expect(about.current.to_h.slice(:release, :anfsd, :ui)).to eq(release: nil, anfsd: nil, ui: nil)
  end

  it "the docs: the release definition beside them (a checkout's), a difference said; the What's new" do
    root = docs_with("docs/README.md" => "# Docs\n\n## What's new\n\n- [What's new in 0.50](releases/0-50.md): it\n",
                     "docs/releases/0-50.md" => "# What's new in 0.50\n")
    release_yml(root, "0.50.0")
    release_yml(File.join(sources, "core"), "0.51.0-dev.1")
    resources = Anfs::Resources.new(dir: File.join(root, "docs"))
    about = described_class.new(rpc: nil, sources:, bin_dir: bin, resources:)

    versions = about.current

    expect([versions.release, versions.docs, versions.docs_differ?]).to eq(["0.51.0-dev.1", "0.50.0", true])
    expect(versions.whats_new).to eq(["releases/0-50", "0.50"])
  end

  it "is read again only after `every` seconds" do
    now = 0
    release_yml(File.join(sources, "core"), "0.50.0")
    about = described_class.new(rpc: nil, sources:, bin_dir: bin, every: 60, clock: -> { now })
    about.current
    release_yml(File.join(sources, "core"), "0.51.0-dev.1")

    expect(about.current.release).to eq("0.50.0")
    now = 61
    expect(about.current.release).to eq("0.51.0-dev.1")
  end
end

RSpec.describe App do
  include Rack::Test::Methods

  let(:about) do
    versions = Anfs::About::Versions.new(release: "0.50.0", docs: "0.50.0", ui: "0.50.0", anfsd: "v0.50.0",
                                         whats_new: ["releases/0-50", "0.50"])
    instance_double(Anfs::About, current: versions)
  end
  let(:app) do
    about = self.about
    store = store_with
    Class.new(described_class) do
      opts[:store] = store
      opts[:about] = about
    end.app
  end

  before { header "Host", "localhost" }

  it "every page has the logo in the top bar: a button that opens About anfs, whose frame loads lazily" do
    %w[/ /events /system /resources].each do |path|
      get path

      body = last_response.body
      logo = body[%r{<button[^>]*class="about-logo"[^>]*>.*?</button>}m]
      expect(logo).to include('popovertarget="about-pop"', 'aria-label="About anfs"', 'data-action="help#place"',
                              'src="/apple-touch-icon.png"'), path
      pop = body[%r{<div id="about-pop" popover.*?</turbo-frame></div>}m]
      expect(pop).to include('role="dialog"', "About anfs", '<turbo-frame id="about" src="/about" loading="lazy"')
      # the first thing in the top bar
      expect(body[%r{<header.*?</header>}m].index("about-logo")).to be < body[%r{<header.*?</header>}m].index("brand")
    end
  end

  it "GET /about: the frame with anfs's, the docs', the ui's and anfsd's versions and What's new" do
    get "/about"

    expect(last_response).to be_ok
    expect(last_response["cache-control"]).to eq("no-store")
    body = last_response.body
    expect(body).to start_with('<turbo-frame id="about" target="_top">')
    expect(body).to include("<dt>anfs</dt>", "<dt>Docs</dt>", "<dt>anfs-ui</dt>", "<dt>anfsd</dt>", "v0.50.0",
                            "always the running version", 'href="/resources/releases/0-50"', "What&#39;s new in 0.50")
    expect(body).not_to include("<html")
  end

  context "when the docs are not the running version's" do
    let(:about) do
      versions = Anfs::About::Versions.new(release: "0.51.0-dev.1", docs: "0.50.0", ui: nil, anfsd: nil, whats_new: nil)
      instance_double(Anfs::About, current: versions)
    end

    it "says so, and unknown for what it could not read; no What's new without a page" do
      get "/about"

      expect(last_response.body).to include("Not the running version", "unknown")
      expect(last_response.body).not_to include("What&#39;s new")
    end
  end
end
