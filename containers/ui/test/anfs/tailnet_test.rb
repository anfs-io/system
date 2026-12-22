# frozen_string_literal: true

require "test_helper"

class TailnetTest < UiTest
  include TailnetAnswering

  test "asks the toolkit API for tsm serve list, and keeps the URLs whose target is the ui's port" do
    tools = FakeTools.new({ "tsm.serve.list" => SERVE_LIST })
    snapshot = Anfs::Tailnet.new(rpc: tools).current

    assert_equal [["tsm.serve.list", {}]], tools.reads
    assert_attributes snapshot, known?: true, served?: true, online?: true, funnel?: false,
                                url: "https://box.tail.ts.net/", port: 9292
    assert_equal ["https://box.tail.ts.net:8443/"], snapshot.others.map(&:url)
  end

  test "matches by the port the ui is published on (ANFS_UI_PORT, else PORT)" do
    snapshot = tailnet_answering(port: 19_292) { SERVE_LIST }.current

    assert_equal "https://box.tail.ts.net:8443/", snapshot.url
    assert_equal 19_292, Anfs::Tailnet.port({ "ANFS_UI_PORT" => "19292", "PORT" => "9292" })
    assert_equal 9393, Anfs::Tailnet.port({ "PORT" => "9393" })
    assert_equal 9292, Anfs::Tailnet.port({ "ANFS_UI_PORT" => "", "PORT" => "x" })
  end

  test "is known and not served when nothing is (tsm's empty list), with the other entries kept" do
    assert_attributes tailnet_answering { [] }.current, known?: true, served?: false, others: []
    vm_only = tailnet_answering { SERVE_LIST.drop(1) }.current
    assert_attributes vm_only, served?: false, url: nil
    assert_equal 1, vm_only.others.size
  end

  test "says why when it cannot be known: tsm not installed, or not declared for the API" do
    refusal = "refused: a write method (serve) under the read grant"
    snapshot = tailnet_answering { FakeTools.failure(refusal, exit: nil, code: -32_002) }.current

    assert_attributes snapshot, known?: false, served?: false, error: refusal
    unknown = "no such method: tsm.serve.list"
    missing = tailnet_answering { FakeTools.failure(unknown, exit: nil, code: -32_601) }.current
    assert_attributes missing, known?: false, error: unknown
    away = tailnet_answering { FakeTools.failure("the toolkit API at exec:anfs rpc: ended", exit: nil) }.current
    assert_attributes away, known?: false, error: "the toolkit API at exec:anfs rpc: ended"
  end

  test "flags funnel and a stopped tailscale; skips rows that are not a web URL" do
    rows = [SERVE_LIST.first.merge("funnel" => true, "online" => false),
            { "url" => "tcp://box.tail.ts.net:5432", "target" => "127.0.0.1:5432", "port" => 5432 }, "junk"]
    snapshot = tailnet_answering { rows }.current

    assert_attributes snapshot, served?: true, funnel?: true, online?: false, others: []
  end

  test "reads once within its time, then serves the kept snapshot while it reads again, and says when it changed" do
    hub = Anfs::Hub.new
    queue = hub.follow
    rows = [SERVE_LIST]
    tools = FakeTools.new { rows.last }
    clock = ManualClock.new
    tailnet = Anfs::Tailnet.new(rpc: tools, hub:, ttl: 60, clock:)

    assert tailnet.current.served?
    assert tailnet.current.served?
    assert_equal 1, tools.reads.size

    rows << []
    clock.advance(60)
    assert tailnet.current.served? # the kept one, while the new one is read
    clock.settle
    assert_equal "tailnet", queue.pop(timeout: 0)
    refute tailnet.current.served?
  ensure
    clock&.stop
  end
end
