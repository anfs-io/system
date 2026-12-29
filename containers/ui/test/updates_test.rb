# frozen_string_literal: true

require "test_helper"

# The host's updates as the ui shows them (anfs-x3638): Anfs::Updates (anfs updates show's state),
# the banner on every page (Views::UpdateBanner), the logo's dot, the settings group (core's Settings
# page draws its rows with it), and the poller's upgrade.* events. The page itself is core's
# plugin's (packages/core/ui, its own tests).
class UpdatesTest < UiTest
  SHOW = { "host" => "node2", "version" => "0.52.0", "available" => nil, "check" => "daily", "download" => false,
           "install" => "ask", "window" => "03:00",
           "notify" => false, "development" => true, "ref" => nil, "leaves_main" => false,
           "layers" => { "check" => "default", "development" => "ref" }, "checked" => "2026-12-29T01:00:00Z",
           "scheduled" => nil, "put_off" => 0, "last" => nil, "last_at" => nil, "ready" => 0 }.freeze

  def state(**over) = Anfs::Updates::State.of(SHOW.merge(over.transform_keys(&:to_s)))

  # A CloudEvent as anfsd ships it
  def event(type, subject, data)
    { "specversion" => "1.0", "id" => SecureRandom.uuid, "source" => "/anfs/machine", "type" => "io.anfs.#{type}",
      "subject" => subject, "time" => "2026-12-29T03:00:00.000Z", "anfsv" => 1, "data" => data }
  end

  test "a state is anfs updates show's fields, whatever their keys' type; a set is its count" do
    typed = Anfs::Updates::State.of(SHOW.transform_keys(&:to_sym).merge(ready: 3))

    assert_predicate typed, :ready?
    assert_equal "node2", typed.host
    assert_equal "ref", typed.layer(:development)
    assert_equal "ready-3", typed.set_id
    refute_predicate state, :ready?
    assert typed.on?(:development)
    refute typed.on?(:notify)
  end

  test "a release found names the banner and is the set Later puts off; without one, the count" do
    found = state(ready: 3, available: "0.53.0")

    assert_equal "anfs-0.53.0", found.set_id
    assert_equal "anfs 0.53.0 is available", Views::UpdateBanner.text(found)
    assert_equal "3 updates are ready", Views::UpdateBanner.text(state(ready: 3))
    refute Anfs::Updates.banner?(found, "anfs-0.53.0"), "Later hides this release"
    assert Anfs::Updates.banner?(state(ready: 3, available: "0.54.0"), "anfs-0.53.0"), "a newer one shows again"
  end

  test "the banner shows while a set is ready, none is scheduled and this browser has not put it off" do
    ready = state(ready: 2)

    assert Anfs::Updates.banner?(ready, nil)
    refute Anfs::Updates.banner?(ready, "ready-2"), "Later hides this set"
    assert Anfs::Updates.banner?(ready, "ready-1"), "another set shows again"
    refute Anfs::Updates.banner?(state(ready: 2, scheduled: "2026-12-30T03:00:00Z"), nil)
    refute Anfs::Updates.banner?(state, nil)
    refute Anfs::Updates.banner?(nil, nil)
  end

  test "the banner offers Install now and Tonight to a viewer who may act, Later to any, as forms" do
    html = Views::UpdateBanner.new(state: state(ready: 3), later: nil, may_act: true, csrf: "tok").call

    assert_has html, 'id="update-banner"', "3 updates are ready for this host", ">Install now<", ">Tonight<",
               ">Later<", 'action="/admin/settings/upgrade"', 'action="/admin/settings/upgrade/tonight"',
               'action="/admin/settings/upgrade/later"', 'name="_csrf" value="tok"'

    read_only = Views::UpdateBanner.new(state: state(ready: 1), later: nil, may_act: false, csrf: "tok").call
    assert_has read_only, "An update is ready", ">Later<"
    refute_has read_only, ">Install now<", ">Tonight<"
  end

  test "the banner's frame is there, empty, when nothing is ready: its page updates fill it" do
    html = Views::UpdateBanner.new(state: state, later: nil, may_act: true, csrf: "tok").call

    assert_equal '<div id="update-banner"></div>', html
  end

  test "the logo carries a dot when a set is ready, and its popover links Settings" do
    ready = Views::About::Logo.new(ready: true).call

    assert_has ready, "about-logo-dot", "An update is ready: Settings", 'href="/admin/settings"',
               "About anfs: an update is ready"
    refute_has Views::About::Logo.new.call, "about-logo-dot", "An update is ready"
  end

  test "Settings is the Toolkit's place, as the host's other pages, not Work's" do
    assert_equal :system, Views::Layout.place_of("plugin:settings")
    assert_equal :work, Views::Layout.place_of("plugin:items")
  end

  test "a settings group is a titled card of rows: a label for its switch, a hint, an error line" do
    html = Views::SettingsGroup.new(title: "Software Update", id: "software-update", footer: "Fine print").call do |g|
      g.row("Download ahead", id: "download", input: "updates-download", hint: "Fetched when you install") do
        g.switch(name: "value", id: "updates-download", checked: true, checked_value: "true", unchecked_value: "false")
      end
      g.row("Host", id: "host", error: "Could not be read") { g.value("node2") }
    end

    assert_has html, 'aria-labelledby="software-update-title"', ">Software Update<", "Fine print",
               '<label for="updates-download"', "Fetched when you install", 'role="switch"',
               'type="hidden" name="value" value="false"', 'id="updates-download" checked', "Could not be read",
               'role="alert"', ">node2<"
    refute_has html, 'class="hidden peer"', "a switch's checkbox is reachable by keyboard"
  end

  test "an upgrade.* event forgets what was read of the updates and redraws the banner, reading nothing itself" do
    @store = Anfs::Store.new
    @hub = Anfs::Hub.new
    forgot = 0
    rpc = FakeTools.new { |method, _| flunk "no read expected: #{method}" }
    poller = Anfs::Poller.new(store: @store, hub: @hub, rpc:, bus: nil, on_upgrade: -> { forgot += 1 })
    queue = @hub.follow

    poller.apply(event("upgrade.available", "node2", { "ready" => 3 }))

    assert_equal 1, forgot
    assert_includes Array.new(queue.size) { queue.pop }, Anfs::Updates::KEY
  end
end
