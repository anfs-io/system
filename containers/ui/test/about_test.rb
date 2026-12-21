# frozen_string_literal: true

require "test_helper"

# About anfs (anfs-dcp1f): the top bar's logo, its popover, and the versions its lazy frame reads
class AboutTest < UiTest
  def setup
    @sources = Dir.mktmpdir
    @bin = Dir.mktmpdir
  end

  def teardown = [@sources, @bin].each { FileUtils.rm_rf(it) }

  def docs_with(files)
    Dir.mktmpdir.tap do |root|
      files.each do |file, text|
        path = File.join(root, file)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, text)
      end
    end
  end

  def release_yml(dir, version)
    FileUtils.mkdir_p(File.join(dir, "releases", "anfs"))
    File.write(File.join(dir, "releases", "anfs", "release.yml"), "# the release\nversion: #{version}\n")
  end

  def anfsd_says(version)
    File.write(File.join(@bin, "anfsd"), "#!/bin/sh\necho #{version}\n")
    File.chmod(0o755, File.join(@bin, "anfsd"))
  end

  # The host's tools: no toolkit API
  def host = FakeTools.new(listener: false) { FakeTools.failure("no tools") }

  test "on the host: the release from the installed core's release definition, anfsd's own version, the ui's" do
    release_yml(File.join(@sources, "core"), "0.51.0-dev.3")
    anfsd_says("v0.50.0")
    about = Anfs::About.new(cli: host, sources: @sources, bin_dir: @bin, ui_version: -> { "0.51.0-dev.2" })

    versions = about.current

    assert_equal({ release: "0.51.0-dev.3", docs: "0.51.0-dev.3", ui: "0.51.0-dev.2", anfsd: "v0.50.0" },
                 versions.to_h.slice(:release, :docs, :ui, :anfsd))
    refute versions.docs_differ?
  end

  test "through the toolkit API: anfs.version's release and tools.anfsd" do
    answer = { "anfs" => "0.50.0", "release" => "0.50.0", "tools" => { "anfsd" => "v0.50.0" } }
    tools = FakeTools.new({ ["anfs.version", {}] => answer })
    about = Anfs::About.new(cli: tools, ui_version: "0.50.0", sources: @sources)

    versions = about.current

    assert_equal %w[0.50.0 v0.50.0], [versions.release, versions.anfsd]
    assert_equal [["anfs.version", {}]], tools.calls
  end

  test "says unknown, never raises, when the toolkit API is not there" do
    down = FakeTools.new { FakeTools.failure("the toolkit API at tcp://127.0.0.1:1: Connection refused", exit: nil) }
    about = Anfs::About.new(cli: down, ui_version: nil, sources: @sources)

    assert_equal({ release: nil, anfsd: nil, ui: nil }, about.current.to_h.slice(:release, :anfsd, :ui))
  end

  test "the docs: the release definition beside them (a checkout's), a difference said; the What's new" do
    root = docs_with("docs/README.md" => "# Docs\n\n## What's new\n\n- [What's new in 0.50](releases/0-50.md): it\n",
                     "docs/releases/0-50.md" => "# What's new in 0.50\n")
    release_yml(root, "0.50.0")
    release_yml(File.join(@sources, "core"), "0.51.0-dev.1")
    resources = Anfs::Resources.new(dir: File.join(root, "docs"))
    about = Anfs::About.new(cli: host, sources: @sources, bin_dir: @bin, resources:)

    versions = about.current

    assert_equal ["0.51.0-dev.1", "0.50.0", true], [versions.release, versions.docs, versions.docs_differ?]
    assert_equal ["releases/0-50", "0.50"], versions.whats_new
  ensure
    FileUtils.rm_rf(root) if root
  end

  test "is read again only after `every` seconds" do
    now = 0
    release_yml(File.join(@sources, "core"), "0.50.0")
    about = Anfs::About.new(cli: host, sources: @sources, bin_dir: @bin, every: 60, clock: -> { now })
    about.current
    release_yml(File.join(@sources, "core"), "0.51.0-dev.1")

    assert_equal "0.50.0", about.current.release
    now = 61
    assert_equal "0.51.0-dev.1", about.current.release
  end
end

class AboutWhatsNewTest < UiTest
  SLUGS = %w[guides/dsm releases/0-50 releases/0-52 releases/1-0].freeze

  test "is the release's own page, by its major.minor (a pre-release's too)" do
    assert_equal ["releases/0-50", "0.50"], Anfs::About.whats_new("0.50.0", SLUGS)
    assert_equal ["releases/0-52", "0.52"], Anfs::About.whats_new("0.52.0-dev.4", SLUGS)
  end

  test "is the newest below it when the release has none yet (main's 0.51.0-dev.N); nil with none at all" do
    assert_equal ["releases/0-50", "0.50"], Anfs::About.whats_new("0.51.0-dev.3", SLUGS)
    assert_equal ["releases/1-0", "1.0"], Anfs::About.whats_new(nil, SLUGS)
    assert_nil Anfs::About.whats_new("0.50.0", %w[guides/dsm])
  end
end

# The app with an About whose versions are the test's
class AboutPage < AppTest
  # Anfs::About's current, fixed
  FixedAbout = Data.define(:current)

  def versions
    Anfs::About::Versions.new(release: "0.50.0", docs: "0.50.0", ui: "0.50.0", anfsd: "v0.50.0",
                              whats_new: ["releases/0-50", "0.50"])
  end

  def setup = header("Host", "localhost")

  def app
    about = FixedAbout.new(current: versions)
    store = store_with
    @app ||= Class.new(App) do
      opts[:store] = store
      opts[:about] = about
    end.app
  end
end

class AboutPageTest < AboutPage
  test "every page has the logo in the top bar: a button that opens About anfs, whose frame loads lazily" do
    %w[/ /events /system /resources].each do |path|
      get path

      body = last_response.body
      logo = body[%r{<button[^>]*class="about-logo"[^>]*>.*?</button>}m]
      assert_has logo, 'popovertarget="about-pop"', 'aria-label="About anfs"', 'data-action="help#place"',
                 'src="/apple-touch-icon.png"'
      pop = body[%r{<div id="about-pop" popover.*?</turbo-frame></div>}m]
      assert_has pop, 'role="dialog"', "About anfs", '<turbo-frame id="about" src="/about" loading="lazy"'
      # the first thing in the top bar
      header = body[%r{<header.*?</header>}m]
      assert_operator header.index("about-logo"), :<, header.index("brand"), path
    end
  end

  test "GET /about: the frame with anfs's, the docs', the ui's and anfsd's versions and What's new" do
    get "/about"

    assert last_response.ok?
    assert_equal "no-store", last_response["cache-control"]
    body = last_response.body
    assert body.start_with?('<turbo-frame id="about" target="_top">')
    assert_has body, "<dt>anfs</dt>", "<dt>Docs</dt>", "<dt>anfs-ui</dt>", "<dt>anfsd</dt>", "v0.50.0",
               "always the running version", 'href="/resources/releases/0-50"', "What&#39;s new in 0.50"
    refute_has body, "<html"
  end
end

class AboutPageOtherDocsTest < AboutPage
  def versions = Anfs::About::Versions.new(release: "0.51.0-dev.1", docs: "0.50.0", ui: nil, anfsd: nil, whats_new: nil)

  test "says so, and unknown for what it could not read; no What's new without a page" do
    get "/about"

    assert_has last_response.body, "Not the running version", "unknown"
    refute_has last_response.body, "What&#39;s new"
  end
end
