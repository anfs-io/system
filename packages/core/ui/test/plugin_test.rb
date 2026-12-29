# frozen_string_literal: true

require "plugin_helper"

# Core's Settings (anfs-x3638): the host's page, its rows from anfs updates show, its writes as the
# ui's jobs through the toolkit API (anfs updates set, anfs upgrade), Install now detached, every
# form without script, and the ui's banner and logo dot while a set is ready. Run with the ui's
# bundle: containers/ui/bin/plugin-test packages/core/ui. The fixtures are the CLI's real --json
# (anfs updates show, anfs version show, anfs upgrade -n).
class SettingsPluginTest < PluginTest
  PAGE = "/admin/settings"

  # The ui's jobs as the plugin's page reads them: the latest per subject, as given
  class SeededJobs < PluginTest::RecordingJobs
    attr_writer :seeded

    def latest(_key) = @seeded || {}
  end

  def plugin_jobs = (@plugin_jobs ||= SeededJobs.new)

  def setup
    @show = fixture("updates_show.json")
    @run = nil
    plugin_app(File.expand_path("..", __dir__)) do |method, params|
      case method
      when "anfs.updates.show" then @show
      when "anfs.version.show" then fixture("version_show.json")
      when "anfs.call.show" then @run || { "exit" => 1, "error" => "no call named #{params["name"]}" }
      when "anfs.call.create" then { "name" => params["name"], "status" => "running" }
      else []
      end
    end
  end

  # anfs updates show answers so from now on (the plugin's reads forgotten, as a job's end does)
  def show(**over)
    @show.merge!(over.transform_keys(&:to_s))
    ui.opts[:plugins]["settings"].changed!
  end

  def job(subject, status: "ok", output: [], exit_code: 0, request: nil)
    Anfs::Jobs::Job.new("j#{subject}", "plugin:settings", subject, subject, [subject], status, exit_code, output,
                        Time.now, nil, request)
  end

  def seed(**jobs) = (plugin_jobs.seeded = jobs.transform_keys(&:to_s))

  def check_lines = File.readlines(File.join(__dir__, "fixtures", "upgrade_check.jsonl"), chomp: true)

  def page
    get PAGE
    assert last_response.ok?, "#{last_response.status}: #{last_response.body[0, 400]}"
    last_response.body
  end

  def started = plugin_jobs.started.last
  def request_of(entry = started) = [entry[:request].method, entry[:request].params]

  test "About: the release, edge on main, the host; Software Update: each row from anfs updates show" do
    body = page

    assert_has body, ">About<", "0.52.0-dev.3 · edge", ">node2<", ">Software Update<", ">Status<",
               "Up to date · not checked yet", ">Automatic updates<", "Checks daily", ">Download ahead<",
               ">Install automatically (tonight)<", ">Quiet hours<", "03:00–05:00", ">Notify me<",
               ">Development branch (main)<", "Follows main: each commit as it lands", ">Check now<"
    assert_has body, 'id="updates-check" checked', 'id="updates-development" checked'
    refute_has body, 'id="updates-download" checked', 'id="updates-notify" checked', 'id="updates-install" checked'
    assert_equal %w[anfs.updates.show anfs.version.show], plugin_reads.map(&:first).uniq - ["anfs.call.show"]
  end

  test "is in the rail as Settings, and needs no script: each switch has its Save in a noscript" do
    body = page

    assert_has body, 'href="/admin/settings"', "Settings", "<noscript>", ">Save<", 'name="_csrf"',
               'data-controller="settings--toggle"', 'action="/admin/settings/updates/download"'
  end

  test "a switch's form starts anfs updates set KEY=VALUE as a job, and without script comes back to Settings" do
    token = csrf_token(PAGE)
    write("#{PAGE}/updates/download", { "value" => "true" }, method: :post, token:)

    assert_equal 303, last_response.status
    assert_equal PAGE, URI(last_response.location).path
    assert_equal ["anfs.updates.update", { "assignment" => ["download=true"] }], request_of
    assert_equal "download", started[:subject]
  end

  test "with Turbo it answers the job's flash, a Turbo Stream" do
    token = csrf_token(PAGE)
    header "Accept", "text/vnd.turbo-stream.html, text/html"
    write("#{PAGE}/updates/check", { "value" => "never" }, method: :post, token:)

    assert last_response.ok?, last_response.status.to_s
    assert_includes last_response.content_type, "turbo-stream"
    assert_equal ["anfs.updates.update", { "assignment" => ["check=never"] }], request_of
  end

  test "a value not of the key's is refused (422), a key there is not is not found, without the token 403" do
    token = csrf_token(PAGE)
    write("#{PAGE}/updates/install", { "value" => "now" }, method: :post, token:)
    assert_equal 422, last_response.status

    write("#{PAGE}/updates/colour", { "value" => "blue" }, method: :post, token:)
    assert_equal 404, last_response.status

    write("#{PAGE}/updates/notify", { "value" => "true" }, method: :post, token: "not-the-token")
    assert_equal 403, last_response.status
    assert_empty plugin_jobs.started
  end

  test "Quiet hours: the two times, one alone for two hours, or the default again" do
    token = csrf_token(PAGE)
    write("#{PAGE}/updates/window", { "from" => "02:00", "until" => "04:30" }, method: :post, token:)
    assert_equal ["anfs.updates.update", { "assignment" => ["window=02:00-04:30"] }], request_of

    write("#{PAGE}/updates/window", { "from" => "01:15", "until" => "" }, method: :post, token:)
    assert_equal ["anfs.updates.update", { "assignment" => ["window=01:15"] }], request_of

    write("#{PAGE}/updates/window", { "default" => "1", "from" => "01:15" }, method: :post, token:)
    assert_equal ["anfs.updates.update", { "assignment" => ["window="] }], request_of

    write("#{PAGE}/updates/window", { "from" => "25:00" }, method: :post, token:)
    assert_equal 422, last_response.status
  end

  test "Quiet hours the host set read as they are" do
    show(window: "22:30-01:00", layers: { "window" => "machine" })

    assert_has page, "22:30–01:00", 'value="22:30"', 'value="01:00"'
  end

  test "Check now, Tonight and Cancel run anfs upgrade's as jobs and come back to Settings" do
    token = csrf_token(PAGE)
    { "check" => { "dry_run" => true, "fetch" => true }, "tonight" => { "tonight" => true },
      "cancel" => { "cancel" => true } }.each do |verb, params|
      write("#{PAGE}/upgrade/#{verb}", {}, method: :post, token:)

      assert_equal 303, last_response.status, verb
      assert_equal ["anfs.upgrade", params], request_of
    end
  end

  test "Install now is anfs upgrade -y as a detached call, then Settings, which follows it" do
    token = csrf_token(PAGE)
    calls = []
    ui.opts[:rpc].define_singleton_method(:read) do |*args, &block|
      calls << Anfs::RPC.request(*args, &block)
      super(*args, &block)
    end
    write("#{PAGE}/upgrade", {}, method: :post, token:)

    assert_equal 303, last_response.status
    create = calls.find { it.method == "anfs.call.create" }
    assert_equal({ "calls" => [{ method: "anfs.upgrade", params: { yes: true } }], "name" => "upgrade", "yes" => true },
                 create.params)
    assert_empty plugin_jobs.started, "not a job: it outlives the request and the ui"
  end

  test "while Install now runs, Status says so and polls until the run ends or the ui comes back" do
    @run = { "name" => "upgrade", "status" => "running" }
    show(ready: 3)
    body = page

    assert_has body, "Installing… this page reloads when it is done", 'data-controller="restart"',
               'data-restart-url-value="/admin/settings/upgrade"'
    refute_has body, ">Install now<"

    get "#{PAGE}/upgrade"
    assert_equal({ "boot" => Anfs::UIKit.boot, "status" => "running" }, JSON.parse(last_response.body))
  end

  test "a viewer who may not act reads only: no buttons, the switches off limits, its writes 403" do
    ui.opts[:local_only] = false
    show(ready: 2)
    get PAGE, {}, { "REMOTE_ADDR" => "192.0.2.7" }
    body = last_response.body

    assert_has body, "Only this computer", 'id="updates-download" disabled'
    refute_has body, ">Install now<", ">Check now<"
  end

  test "a set ready: Status says it with Install now and Tonight; with a check's result, the version" do
    show(ready: 3, checked: "2026-12-29T01:00:00Z")
    assert_has page, "3 updates are ready", ">Install now<", ">Tonight<", ">Check now<"

    lines = check_lines.map { it.sub('"available":null', '"available":"0.53.0"') }
    seed(check: job("check", output: lines))
    assert_has page, "anfs 0.53.0 is available"
  end

  test "a scheduled upgrade: Installs tonight, with Cancel" do
    show(ready: 3, scheduled: "2026-12-30T03:00:00Z")
    body = page

    assert_has body, "Installs tonight, from", 'datetime="2026-12-30T03:00:00.000Z"', ">Cancel<"
    refute_has body, ">Install now<"
  end

  test "the updater missing (the check's refused row) is Status's error, with what to install" do
    seed(check: job("check", output: check_lines))
    body = page

    assert_has body, "Nothing would run the steps: ppm install anfs/updater", "What the check found (15)",
               "anfs/bash", "0.3.2 → 0.3.3 (package)"
  end

  test "put off three nights or more says why on Status" do
    show(ready: 3, scheduled: "2026-12-30T03:00:00Z", put_off: 3)

    assert_has page, "Put off 3 nights: the host was busy in quiet hours"
    show(put_off: 2)
    refute_has page, "Put off"
  end

  test "a row whose command failed shows the tool's message under it; a terminal's command for 77" do
    seed(window: job("window", status: "failed", exit_code: 64,
                               output: ["anfs: window: 99:99 is not HH:MM or HH:MM-HH:MM",
                                        "anfs: usage: anfs updates update [-n] <assignment>...", "exit 64"]),
         notify: job("notify", status: "needs a terminal", exit_code: 77,
                               output: ["Run this in a terminal: anfs updates update notify=true"]),
         download: job("download", status: "running",
                                   request: Anfs::Request.of("anfs.updates.update", assignment: ["download=true"])))
    body = page

    assert_has body, "window: 99:99 is not HH:MM or HH:MM-HH:MM",
               "Run this in a terminal: anfs updates update notify=true", "Saving…"
    refute_has body, "usage:"
    assert_includes body, 'id="updates-download" checked', "while it saves, the switch says what was asked"
  end

  test "Development branch off: Leaves main at the next release, then releases only; Homebrew's not its to set" do
    show(development: false, leaves_main: true)
    assert_has page, "Leaves main at the next release", "· edge"

    show(leaves_main: false, ref: "v0.52.0")
    assert_has page, "Releases only", "· stable", "Runs v0.52.0"

    show(layers: { "development" => "brew" })
    assert_has page, "its formula follows releases", 'id="updates-development" disabled'
  end

  test "settings that could not be read say so, and nothing else" do
    @show = { "exit" => 1, "error" => "anfs: machine.yml is not YAML" }

    assert_has page, "could not be read", "machine.yml is not YAML"
    refute_has last_response.body, ">Software Update<"
  end

  test "the ui's banner on every other page and the logo's dot while a set is ready; Later puts it off here" do
    show(ready: 2)
    get "/admin/events"
    assert last_response.ok?, last_response.status.to_s
    assert_has last_response.body, "2 updates are ready for this host", "about-logo-dot",
               'src="/updates/update-banner?back=%2Fadmin%2Fevents"', 'name="back" value="/admin/events"'
    refute_has page, "updates are ready for this host"

    token = csrf_token(PAGE)
    write("#{PAGE}/upgrade/later", { "back" => "/admin/events" }, method: :post, token:)
    assert_equal 303, last_response.status
    assert_equal "/admin/events", URI(last_response.location).path
    assert_includes last_response.headers["set-cookie"], "#{Anfs::Updates::LATER_COOKIE}=ready-2"

    get "/admin/events"
    refute_has last_response.body, "updates are ready for this host"
    assert_has last_response.body, "about-logo-dot"

    show(ready: 3)
    get "/admin/events"
    assert_has last_response.body, "3 updates are ready for this host"
  end

  test "Later goes back only to a path of this app" do
    token = csrf_token(PAGE)
    write("#{PAGE}/upgrade/later", { "back" => "//evil.example/x" }, method: :post, token:)

    assert_equal PAGE, URI(last_response.location).path
  end
end
