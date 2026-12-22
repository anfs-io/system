# frozen_string_literal: true

require "plugin_helper"

# Home's banner (anfs-nqwgb point 4): one at a time from the toolkit's state, by priority, a button
# to where it is dealt with, dismissed for the browser's session (public/banner.js; the cookie).
class BannersTest < UiTest
  def setup
    @store = store_with
    @bus = Anfs::BusStatus::State.new(state: :unreachable, since: Time.now, detail: "nats", retry_at: nil)
    @failed = Anfs::Jobs::Job.new("ab12", "packages", "x", "install", %w[ppm install x], Anfs::Jobs::FAILED, 1, [],
                                  Time.now)
  end

  test "orders the failing checks first, then what waits, then a newer version" do
    waiting = Anfs::Banner.new(key: "items-waiting", text: "Waiting on you: 2 in Items", href: "/items", tone: :warn)
    banners = Anfs::Banners.ordered(Anfs::Banners.core(store: @store, bus: @bus, jobs: [@failed]) + [waiting])

    assert_equal %w[bus-down commands-failed items-waiting packages-outdated], banners.map(&:key)
    assert_attributes banners[1], text: "A command failed today: ppm install x", href: "/commands/ab12",
                                  button: "See the output", icon: :alert
    assert_attributes banners.last, text: "A newer version of acme/ppm is in its source",
                                    href: "/admin/packages?q=status:outdated", icon: :update
  end

  test "gives a banner a new id when it changes, so a dismissed one comes back" do
    one = Anfs::Banner.new(key: "Commands failed!", text: "1 failed", href: "/x")
    assert_match(/\Acommands-failed--[0-9a-f]{8}\z/, one.id)
    assert_equal Anfs::Banner.new(key: "Commands failed!", text: "1 failed", href: "/x").id, one.id
    refute_equal Anfs::Banner.new(key: "Commands failed!", text: "2 failed", href: "/x").id, one.id
  end

  test "reads the dismissed ids from the cookie, and picks the first not dismissed" do
    banners = Anfs::Banners.ordered(Anfs::Banners.core(store: @store, bus: @bus))
    dismissed = Anfs::Banners.dismissed("#{banners.first.id}.<bad>")

    assert_equal [banners.first.id], dismissed
    assert_equal banners[1], Anfs::Banners.pick(banners, dismissed)
    assert_nil Anfs::Banners.pick(banners, banners.map(&:id))
  end
end

class BannersOnHomeTest < PluginTest
  def setup = plugin_app(File.expand_path("fixtures/plugins/hello", __dir__)) { [] }

  def banner_ids = last_response.body.scan(/data-banner-id="([^"]+)"/).flatten

  def shown = last_response.body[/<div role="status" class="banner [^>]*data-banner-id="([^"]+)"/, 1]

  test "shows the first, its button and its dismiss; a plugin's attention and its own banner follow" do
    get "/admin"

    body = last_response.body
    assert_has body, 'id="banner"', 'data-controller="banner"', 'data-action="banner#dismiss"'
    assert_has body, "Waiting on you: 4 in Hello", ">Open<", "A new greeting is ready", ">Read it<"
    assert_equal 2, banner_ids.size
    assert_equal banner_ids.first, shown
    assert_equal 1, body.scan('<div role="status" hidden').size
    # the attribute wins over the flex utility only by a utility of its own (app.css is the lowest layer)
    assert_equal 2, body.scan(/class="banner flex [^"]*\[&(?:amp;)?\[hidden\]\]:hidden/).size
  end

  test "shows the next when the first is dismissed in the session, and none when all are" do
    get "/admin"
    first, second = banner_ids

    set_cookie "#{Anfs::Banners::COOKIE}=#{first}"
    get "/admin"
    assert_equal second, shown

    set_cookie "#{Anfs::Banners::COOKIE}=#{first}.#{second}"
    get "/admin"
    assert_nil shown
    assert_match(/<div id="banner" class="banners[^"]*" hidden/, last_response.body)
  end
end
