# frozen_string_literal: true

require "test_helper"

# Notifications (anfs-k8nhl): anfs notify's web-push channel in the ui. The toolkit API is
# FakeTools, which records what it was asked: nothing is subscribed, sent or removed.
class NotificationsTest < AppTest
  ORIGIN = { "HTTP_ORIGIN" => "http://localhost" }.freeze
  KEY = "BEl62iUYgUivxIkv69yViEuiBIa-Ib9-SkvMeAtA3LFgDzkrxZJjSgSnfckjBJuBkr3qBUYIHBQFLXYp5Nksh8U"
  READY = { "notifier" => "terminal-notifier", "web_push" => "ready", "public_key" => KEY, "subscriptions" => 1 }.freeze
  SUBS = [{ "id" => "0123456789ab", "service" => "web.push.apple.com", "label" => "Safari on iPhone",
            "created" => "2026-12-24T10:00:00+0800" }].freeze
  ENDPOINT = "https://web.push.apple.com/QGuQyavXutnMH6F2Fa6E"

  def setup
    @show = READY
    @answer = { "id" => Views::Notifications.id_of(ENDPOINT), "status" => "created" }
    @tools = FakeTools.new do |method, _params|
      case method
      when "anfs.notify.show" then @show
      when "anfs.notify.subscription.list" then SUBS
      else @answer
      end
    end
    tools = @tools
    @app = Class.new(App) do
      opts[:rpc] = tools
      opts[:remote_actions] = false
      opts[:local_only] = false
    end.app
    header "Host", "localhost"
  end

  attr_reader :app

  def token
    get Views::Notifications::PATH, {}, ORIGIN
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
  end

  def writes = @tools.calls.reject { %w[anfs.notify.show anfs.notify.subscription.list].include?(it.first) }

  def send_json(verb, path, body, env = {})
    custom_request(verb, path, JSON.generate(body),
                   ORIGIN.merge("CONTENT_TYPE" => "application/json", "HTTP_X_CSRF_TOKEN" => token).merge(env))
  end

  test "offers Notify me here with the host's key, and lists what is notified, each with Remove" do
    get Views::Notifications::PATH

    assert last_response.ok?, last_response.status.to_s
    assert_has last_response.body, "<title>Notifications · anfs</title>", 'data-controller="push"',
               %(data-push-key-value="#{KEY}"), 'data-push-url-value="/admin/notifications/subscriptions"',
               'data-action="push#toggle"', "Safari on iPhone", "web.push.apple.com",
               '<form method="delete" action="/admin/notifications/subscriptions/0123456789ab"',
               'href="/help/guides/dashboard-app"'
  end

  test "says why push is not ready, with the guide, and offers nothing to turn on" do
    @show = READY.merge("web_push" => "no key: ANFS_NOTIFY_VAPID_PRIVATE_KEY is not in the secrets manager",
                        "public_key" => "")
    get Views::Notifications::PATH

    assert_has last_response.body, "Push is not set up on this host", "No key: ANFS_NOTIFY_VAPID_PRIVATE_KEY"
    refute_has last_response.body, 'data-controller="push"'
  end

  test "a viewer who may not act sees the list, and nothing to turn on or remove" do
    get Views::Notifications::PATH, {}, "REMOTE_ADDR" => "192.168.1.20"

    assert_has last_response.body, "Only a writer turns notifications on", "Safari on iPhone"
    refute_has last_response.body, 'data-controller="push"', 'method="delete"'
  end

  test "is in the rail's Observe, beside Events" do
    get Views::Notifications::PATH

    assert_has last_response.body, 'href="/admin/notifications"', ">Notifications<"
  end

  test "writes the push controller's subscription through anfs notify subscription create" do
    send_json("POST", Views::Notifications::SUBSCRIPTIONS,
              { endpoint: ENDPOINT, p256dh: "BNcR", auth: "tBHI", label: "Safari on iPhone", extra: "x" })

    assert_equal 201, last_response.status
    assert_equal({ "ok" => true }, JSON.parse(last_response.body))
    assert_equal [["anfs.notify.subscription.create",
                   { "endpoint" => ENDPOINT, "p256dh" => "BNcR", "auth" => "tBHI", "label" => "Safari on iPhone",
                     "yes" => true }]], writes
  end

  test "says why a subscription was refused" do
    @answer = FakeTools.failure("anfs: notify: the endpoint's host is not a push service: evil.example")
    send_json("POST", Views::Notifications::SUBSCRIPTIONS,
              { endpoint: "https://evil.example/x", p256dh: "B", auth: "A" })

    assert_equal 422, last_response.status
    assert_includes JSON.parse(last_response.body)["error"], "not a push service"
  end

  test "stops one by its endpoint (the push controller) or its id (a row's Remove: the page refreshed)" do
    send_json("DELETE", Views::Notifications::SUBSCRIPTIONS, { endpoint: ENDPOINT })
    assert_equal 200, last_response.status

    send_json("DELETE", Views::Notifications.subscription_path("0123456789ab"), {})
    assert_equal PageUpdates::REFRESH, last_response.body

    assert_equal [["anfs.notify.subscription.remove", { "id" => Views::Notifications.id_of(ENDPOINT), "yes" => true }],
                  ["anfs.notify.subscription.remove", { "id" => "0123456789ab", "yes" => true }]], writes
  end

  test "refuses a write from another origin, without the token, by a viewer who may not act, or empty" do
    body = JSON.generate(endpoint: ENDPOINT, p256dh: "B", auth: "A")
    post Views::Notifications::SUBSCRIPTIONS, body, { "HTTP_ORIGIN" => "http://evil.example" }
    assert_equal 403, last_response.status
    post Views::Notifications::SUBSCRIPTIONS, body, ORIGIN
    assert_equal 403, last_response.status
    send_json("POST", Views::Notifications::SUBSCRIPTIONS, { endpoint: ENDPOINT, p256dh: "B", auth: "A" },
              "REMOTE_ADDR" => "192.168.1.20")
    assert_equal 403, last_response.status
    send_json("POST", Views::Notifications::SUBSCRIPTIONS, { endpoint: ENDPOINT })
    assert_equal 400, last_response.status
    assert_empty writes
  end

  test "an id is the first 12 hex of the endpoint's SHA-256, as anfs notify names it" do
    assert_equal Digest::SHA256.hexdigest(ENDPOINT)[0, 12], Views::Notifications.id_of(ENDPOINT)
  end
end

# The installed web app's parts in anfs's pages (anfs-k8nhl): the badge, the reload, the offline
# page, the manifest's shortcuts
class InstalledAppTest < AppTest
  def setup = header("Host", "localhost")

  test "puts what waits on you on <body> for the badge, and the serving process for the reload" do
    get "/admin"

    assert_has last_response.body, 'data-controller="keys link-status badge reload"', "data-badge-count-value=",
               %(data-reload-served-value="#{Anfs::UIKit.boot}"), 'id="anfs-served"'
  end

  test "its offline page says the command that starts the ui; the worker is the toolkit's" do
    get "/offline.html"
    assert_has last_response.body, "The ui is not answering", "<code>anfs ui start</code>", "anfs ui status"
    get "/sw.js"
    assert last_response.ok?
  end

  test "the manifest's shortcuts: Waiting on you and Messages" do
    get "/manifest.webmanifest"
    shortcuts = JSON.parse(last_response.body)["shortcuts"].to_h { [it["name"], it["url"]] }

    assert_equal({ "Waiting on you" => "/admin/items/waiting", "Messages" => "/admin/items/waiting#messages" },
                 shortcuts)
  end
end
