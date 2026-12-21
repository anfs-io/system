# frozen_string_literal: true

RSpec.describe Anfs::Tailnet do
  let(:requests) { Queue.new }

  def ok(rows) = rpc_ok(rows)

  it "asks the toolkit API for tsm serve list, and keeps the URLs whose target is the ui's port" do
    tailnet = tailnet_answering do |run|
      requests << run
      ok(SERVE_LIST)
    end
    answer = tailnet.current

    expect(requests.pop).to eq(%w[tsm serve list])
    expect(answer).to have_attributes(known?: true, served?: true, online?: true, funnel?: false,
                                      url: "https://box.tail.ts.net/", port: 9292)
    expect(answer.others.map(&:url)).to eq(["https://box.tail.ts.net:8443/"])
  end

  it "matches by the port the ui is published on (ANFS_UI_PORT, else PORT)" do
    answer = tailnet_answering(port: 19_292) { ok(SERVE_LIST) }.current

    expect(answer.url).to eq("https://box.tail.ts.net:8443/")
    expect(described_class.port({ "ANFS_UI_PORT" => "19292", "PORT" => "9292" })).to eq(19_292)
    expect(described_class.port({ "PORT" => "9393" })).to eq(9393)
    expect(described_class.port({ "ANFS_UI_PORT" => "", "PORT" => "x" })).to eq(9292)
  end

  it "is known and not served when nothing is (tsm's empty list), with the other entries kept" do
    expect(tailnet_answering { ok([]) }.current).to have_attributes(known?: true, served?: false, others: [])
    vm_only = tailnet_answering { ok(SERVE_LIST.drop(1)) }.current
    expect(vm_only).to have_attributes(served?: false, url: nil)
    expect(vm_only.others.size).to eq(1)
  end

  it "says why when it cannot be known: tsm not installed, or not declared for the API" do
    refused = rpc_error(-32_002, "refused: a write request (serve) under --grant read")
    answer = tailnet_answering { refused }.current

    expect(answer).to have_attributes(known?: false, served?: false, error: refused.dig("error", "message"))
    missing = described_class.new(cli: Anfs::CLI.new(bin_dir: "/nonexistent", rpc: nil)).current
    expect(missing.error).to include("tsm: the tools are not reachable")
  end

  it "flags funnel and a stopped tailscale; skips rows that are not a web URL" do
    rows = [SERVE_LIST.first.merge("funnel" => true, "online" => false),
            { "url" => "tcp://box.tail.ts.net:5432", "target" => "127.0.0.1:5432", "port" => 5432 }, "junk"]
    answer = tailnet_answering { ok(rows) }.current

    expect(answer).to have_attributes(served?: true, funnel?: true, online?: false, others: [])
  end

  it "reads once within its time, then serves the kept answer while it reads again, and says when it changed" do
    hub = Anfs::Hub.new
    queue = hub.subscribe
    rows = [SERVE_LIST]
    api = FakeAPI.new do |_, reply|
      requests << 1
      reply.call(ok(rows.last))
    end
    tailnet = described_class.new(cli: Anfs::CLI.new(rpc: Anfs::RPC.new(api.url, timeout: 2)), hub:, ttl: 0.2)

    expect(tailnet.current.served?).to be(true)
    expect(tailnet.current.served?).to be(true)
    expect(requests.size).to eq(1)

    rows << []
    sleep 0.25
    expect(tailnet.current.served?).to be(true) # the kept one, while the new one is read
    expect(queue.pop(timeout: 2)).to eq("tailnet")
    expect(tailnet.current.served?).to be(false)
  ensure
    api&.close
  end
end
