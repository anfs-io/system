# frozen_string_literal: true

require "test_helper"

# Anfs::RPC, the ui's one seam to the tools, on the Ruby SDK: its client's results and errors (the
# SDK's classes, by code) as the ui's Results, a job's streaming call as the lines a person reads, and the
# typed calls it records. The API is FakeTools' in-process transport under the SDK's real client.
class RPCTest < UiTest
  def tools(results = {}) = FakeTools.new(results)

  test "returns a list as its rows, and anything else from a list as a failure" do
    rpc = tools({ "pmm.list" => [{ "machine" => "web1" }], "pcm.list" => { "not" => "a list" } })

    web = Anfs::SDK::Tools::Pmm::ListResult.from("machine" => "web1")

    assert_attributes rpc.list { it.pmm.list }, ok?: true, rows: [web], exit_code: 0
    assert_attributes rpc.list("pcm.list"), ok?: false, error: "pcm: expected a JSON list", exit_code: 0
  end

  test "reads any shape but a text result, and calls any method by name (a stack tool's) as it returns" do
    rpc = tools({ ["psm.show", { "skill" => "anfs/hi" }] => { "skill" => "anfs/hi" },
                  ["dsm.show", { "ref" => "notes/a.md" }] => "# A\n", "kit.serve.list" => [] })

    assert_equal "anfs/hi", rpc.read { it.psm.show(skill: "anfs/hi") }.rows.skill
    assert_equal "dsm: output was not JSON", rpc.read { it.dsm.show(ref: "notes/a.md") }.error
    assert_equal "# A\n", rpc.call("dsm.show", ref: "notes/a.md").rows
    assert_equal [], rpc.call("kit.serve.list").rows
  end

  test "gives a failed run's error, exit and command; a 77's command is what a person runs" do
    rpc = tools({ "wsm.list" => FakeTools.failure("wsm: no such source", exit: 3, command: %w[wsm list --json]),
                  "pmm.list" => FakeTools.failure("sudo", exit: 77, command: %w[pmm list --json]) })

    assert_attributes rpc.list("wsm.list"), ok?: false, error: "wsm: no such source", exit_code: 3,
                                            command: %w[wsm list --json], code: 3
    assert_attributes rpc.list("pmm.list"), needs_terminal?: true, command: %w[pmm list --json], error: "sudo"
  end

  test "says a refusal (a write under the read grant), and an API it cannot reach, without raising" do
    refused = "refused: a write method (ppm install) under the read grant"
    rpc = tools({ "ppm.remove" => FakeTools.failure(refused, exit: nil, code: -32_002),
                  "ppm.list" => FakeTools.failure("the toolkit API at tcp://127.0.0.1:47100: Connection refused",
                                                  exit: nil) })

    assert_attributes rpc.call("ppm.remove"), ok?: false, refused?: true, exit_code: nil, error: refused
    assert_attributes rpc.list("ppm.list"), ok?: false, refused?: false, exit_code: nil, code: nil,
                                            error: "the toolkit API at tcp://127.0.0.1:47100: Connection refused"
  end

  test "makes a job's streaming call with yes, each line as the tool prints it (Output#line), its exit the Result's" do
    install = ["ppm.install", { "package_spec" => "anfs/ruby", "yes" => true }]
    rpc = tools({ install => [{ "note" => "starting" }, "a child's line",
                              { "item" => "anfs/ruby", "status" => "installed", "detail" => "3.4.1" },
                              { "summary" => "Installed 1 package" }, { "next" => "ppm show anfs/ruby" }] })
    lines = []

    result = rpc.call_streaming(Anfs::Request.of("ppm.install", package_spec: "anfs/ruby")) { lines << it }

    assert_attributes result, ok?: true, exit_code: 0
    assert_equal ["starting", "a child's line", "  anfs/ruby  installed  3.4.1", "Installed 1 package",
                  "next: ppm show anfs/ruby"], lines
    assert_equal [install], rpc.streaming_calls
  end

  test "ends a failed streaming call with the failure's exit and message" do
    rpc = tools({ ["pmm.up", { "machine" => "alpha", "yes" => true }] =>
                    FakeTools.ran(["booting"], exit: 2, error: "pmm: alpha: no image") })
    lines = []

    result = rpc.call_streaming(Anfs::Request.of("pmm.up", machine: "alpha")) { lines << it }

    assert_equal ["booting"], lines
    assert_attributes result, ok?: false, exit_code: 2, error: "pmm: alpha: no image"
  end

  test "records a typed call as its request without sending it; the stubs check its params" do
    request = Anfs::RPC.request { it.dsm.state(id: "anfs-x", state: "done", repo: "anfs/docs", yes: nil) }

    assert_equal Anfs::Request.of("dsm.state", id: "anfs-x", state: "done", repo: "anfs/docs"), request
    assert_equal ["dsm.state", "repo=anfs/docs", "id=anfs-x", "state=done"], request.words
    assert_nil(Anfs::RPC.request { nil })
    assert_raises(ArgumentError) { Anfs::RPC.request { it.dsm.state(id: "anfs-x") } }
    assert_raises(ArgumentError) { Anfs::RPC.request { it.dsm.state(id: "anfs-x", state: "done", nope: 1) } }
  end

  test "is the socket in the container (ANFS_RPC_URL), else a pipe to the installed anfs rpc" do
    container = Anfs::RPC.new(client: Anfs::RPC.client({ "ANFS_RPC_URL" => "tcp://host.containers.internal:47100",
                                                         "ANFS_RPC_TOKEN" => "x" }))
    host = Anfs::RPC.new(client: Anfs::RPC.client({ "ANFS_BIN" => "/opt/anfs/bin" }))

    assert_predicate container, :socket?
    refute_predicate host, :socket?
    assert_equal "exec:/opt/anfs/bin/anfs rpc --grant write", Anfs::RPC.client({ "ANFS_BIN" => "/opt/anfs/bin" }).url
  end
end
