# frozen_string_literal: true

require "test_helper"

# The ui against a real anfs, under the read grant: its pages over the toolkit API as the SDK
# reaches it, a write refused, a streaming call to a job's page. Skipped when there is none, and with
# ANFS_UI_LIVE=0. Which anfs: ANFS_UI_LIVE_URL (the socket, e.g. from the dev image
# tcp://host.containers.internal:47100) with ANFS_UI_LIVE_TOKEN_FILE (the read token, mounted),
# else the installed anfs (ANFS_BIN_DIR's, or ~/.local/bin's: `anfs rpc --grant read`, on the host).
# README: Test.
class LiveTest < AppTest
  def self.client
    return if ENV["ANFS_UI_LIVE"] == "0"

    url = ENV.fetch("ANFS_UI_LIVE_URL", "")
    return Anfs::SDK::Client.new(url:, token_file: ENV.fetch("ANFS_UI_LIVE_TOKEN_FILE", nil)) unless url.empty?

    anfs = Anfs::SDK::Socket.anfs(ENV)
    Anfs::SDK::Client.new(exec: true, grant: "read") if File.executable?(anfs)
  end

  # One ui for the checks (its lists read once: ppm list takes seconds), or why there is none
  def self.ui = @ui ||= build

  def self.build
    client = self.client or return "no anfs to check against (ANFS_UI_LIVE_URL, or one installed)"
    rpc = Anfs::RPC.new(client:)
    version = rpc.read { it.anfs.version.show }
    return "the toolkit API is not answering: #{version.error}" unless version.ok?

    Live.new(version.rows.release, rpc, app(rpc))
  end

  def self.app(rpc)
    store = Anfs::Store.new
    poller = Anfs::Poller.new(store:, hub: Anfs::Hub.new, rpc:)
    Anfs::KINDS.values_at("packages", "spaces").each { poller.refresh(it) }
    # wim's plugin first (Items, Work's first page), then dsm's (anfs-rp3dk)
    dirs = %w[wim dsm].map { File.join(CORE.to_s, "packages", it, "ui") }.select { File.directory?(it) }
    plugins = Anfs::Plugins.new(dirs, rpc:)
    jobs = Anfs::Jobs.new(hub: Anfs::Hub.new, rpc:)
    Class.new(App) do
      opts.merge!(rpc:, store:, jobs:, plugins:, local_only: true,
                  about: Anfs::About.new(rpc:), restart: Anfs::Restart.new(rpc:), tailnet: Anfs::Tailnet.new(rpc:))
      plugins.mount(self)
    end
  end

  Live = Data.define(:release, :rpc, :app)

  def setup
    live = self.class.ui
    skip live if live.is_a?(String)

    @release = live.release
    @app = live.app
    @jobs = @app.opts[:jobs]
    header "Host", "localhost"
  end

  attr_reader :app

  def finish(job)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 60
    sleep 0.05 while job.running? && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
    job
  end

  test "answers Home, and About says the release anfs.version.show gives" do
    get "/admin"
    assert_predicate last_response, :ok?
    get "/about"
    assert_predicate last_response, :ok?
    assert_includes last_response.body, @release
  end

  test "lists a kind's rows from the real tool (Packages: anfs/anfs is installed)" do
    get "/admin/packages"
    assert_predicate last_response, :ok?
    assert_includes last_response.body, "anfs/anfs"
  end

  test "shows a space's page, and Items with rows when wim's plugin is here" do
    space = app.opts[:store].rows("spaces").find(&:dir)&.space or skip "no space installed"
    get "/admin/spaces/#{space}"
    assert_predicate last_response, :ok?
    assert_includes last_response.body, space

    skip "no wim plugin beside the ui (CORE)" if app.opts[:plugins].none? { it.name == "items" }
    get "/items"
    assert_predicate last_response, :ok?
    assert_match(/data-id="[a-z]+-[a-z0-9]{4,}"/, last_response.body)
  end

  test "is refused a write under the read grant: its job fails and says why" do
    # a dry run, so nothing would change even if the grant were wrong
    request = Anfs::RPC.request { it.ppm.package.install(package_spec: "anfs/anfs", dry_run: true) }
    owner = Struct.new(:key, :back).new("packages", ["/admin/packages", "Back"])
    job = finish(@jobs.start_call(owner:, verb: "install", subject: "anfs/anfs", request:))

    assert_equal "failed", job.status
    assert_includes job.output, Anfs::Jobs::REFUSED
  end

  test "a streaming call's lines go to its job's page" do
    owner = Struct.new(:key, :back).new("packages", ["/admin/packages", "Back"])
    job = finish(@jobs.start_call(owner:, verb: "list", subject: "all", request: Anfs::Request.of("ppm.package.list")))

    assert_equal "ok", job.status
    refute_empty job.output
    get "/commands/#{job.id}"
    assert_predicate last_response, :ok?
    assert_includes last_response.body, "ppm.package.list"
  end
end
