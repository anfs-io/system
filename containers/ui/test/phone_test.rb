# frozen_string_literal: true

require "test_helper"

class PhoneTest < AppTest
  include TailnetAnswering

  def setup
    @hosts = [*App::HOSTS, "box.tail.ts.net"]
    header "Host", "localhost"
  end

  def serve_list = SERVE_LIST

  def app
    tailnet = tailnet_answering { serve_list }
    hosts = @hosts
    store = store_with
    @app ||= Class.new(App) do
      opts[:store] = store
      opts[:tailnet] = tailnet
      opts[:hosts] = hosts
    end.app
  end

  def section = last_response.body[%r{<section id="phone".*?</section>}m]
end

class PhoneServedTest < PhoneTest
  test "shows the ui's tailnet address on System: a link, a QR code, a copy button, the Home Screen steps" do
    get "/admin/system"

    assert last_response.ok?
    assert_has section, "Open on your phone", '<a href="https://box.tail.ts.net/"', 'data-controller="copy"',
               'data-action="copy#copy"', "Add to Home Screen", "Add to Home screen"
    assert_has section, 'role="img"', 'aria-label="QR code for https://box.tail.ts.net/"', "<path d=\"M4 4h7"
    refute_has section, "ANFS_UI_HOSTS", "Funnel"
  end

  test "lists what else this machine serves (a VM's ui) apart, never as this ui's address" do
    get "/admin/system"

    assert_has section, "Also served from this machine (1)", "https://box.tail.ts.net:8443/", "http://127.0.0.1:19292"
    refute_has section, 'aria-label="QR code for https://box.tail.ts.net:8443/"'
  end

  test "says the name must be added to ANFS_UI_HOSTS when the ui would refuse it" do
    @hosts.pop
    get "/admin/system"

    assert_has section, "does not answer to box.tail.ts.net", "ANFS_UI_HOSTS=box.tail.ts.net",
               "pcm down ui &amp;&amp; pcm up ui"
  end

  test "puts a line on Home that links to System's QR code, closed with its ×" do
    get "/admin"

    hint = last_response.body[%r{<div class="phone-hint.*?</div>}m]
    assert_has hint, 'href="/admin/system#phone"', "https://box.tail.ts.net/", 'data-controller="dismiss"',
               'data-dismiss-key-value="anfs-ui:phone-hint"', 'data-action="dismiss#dismiss"'
  end

  test "is in System's menu" do
    get "/admin/containers"

    assert_includes last_response.body[%r{<header class="site-nav.*?</header>}m], 'href="/admin/system#phone"'
  end
end

class PhoneFunnelTest < PhoneTest
  def serve_list = SERVE_LIST.map { it.merge("funnel" => true) }

  test "warns that it is on the public internet" do
    get "/admin/system"

    assert_has section, "On the public internet", "tailscale funnel --https=443 off"
  end
end

class PhoneNotServedTest < PhoneTest
  def serve_list = []

  test "says how to serve it on the tailnet only, and Home says nothing" do
    get "/admin/system"
    assert_has section, "not on your tailnet yet", "tailscale serve --bg 9292", "Never tailscale funnel", "anfs-c0gi"
    refute_has section, "QR code for"

    get "/admin"
    refute_has last_response.body, "phone-hint"
  end
end

class PhoneNoTsmTest < PhoneTest
  def serve_list = FakeTools.failure("refused: tsm is not a toolkit tool", exit: nil, code: -32_601)

  test "says to install anfs/tsm" do
    get "/admin/system"

    assert_has section, "not known", "anfs package install anfs/tsm", "refused: tsm is not a toolkit tool"
  end
end

class QRCodeTest < UiTest
  test "draws each dark module once, inside a 4-module quiet zone" do
    modules = RQRCode::QRCode.new("https://box.tail.ts.net/", level: :m).modules
    path = Views::QRCode.path(modules)
    area = path.scan(/h(\d+)v1/).sum { it.first.to_i }

    assert_equal modules.flatten.count(true), area
    assert_equal 4, path.scan(/M(\d+) (\d+)/).flatten.map(&:to_i).min
  end
end
