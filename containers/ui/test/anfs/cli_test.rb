# frozen_string_literal: true

require "test_helper"

# Anfs::CLI, the ui's one seam to the tools, on the Ruby SDK: its client's answers and errors (the
# SDK's classes, by code) as the ui's Results, a job's stream as the lines a person reads, and the
# typed calls it records. The API is FakeTools' in-process transport under the SDK's real client.
class CLITest < UiTest
  def tools(answers = {}) = FakeTools.new(answers)

  test "answers a list as its rows, and anything else from a list as a failure" do
    cli = tools({ "pmm.list" => [{ "machine" => "web1" }], "pcm.list" => { "not" => "a list" } })

    web = Anfs::SDK::Tools::Pmm::ListResult.from("machine" => "web1")

    assert_attributes cli.list { it.pmm.list }, ok?: true, rows: [web], exit_code: 0
    assert_attributes cli.list("pcm.list"), ok?: false, error: "pcm: expected a JSON list", exit_code: 0
  end

  test "reads any shape but a text answer, and calls any method by name (a stack tool's) as it answers" do
    cli = tools({ ["psm.show", { "skill" => "stack/hi" }] => { "skill" => "stack/hi" },
                  ["dsm.show", { "ref" => "notes/a.md" }] => "# A\n", "kit.serve.list" => [] })

    assert_equal "stack/hi", cli.read { it.psm.show(skill: "stack/hi") }.rows.skill
    assert_equal "dsm: output was not JSON", cli.read { it.dsm.show(ref: "notes/a.md") }.error
    assert_equal "# A\n", cli.call("dsm.show", ref: "notes/a.md").rows
    assert_equal [], cli.call("kit.serve.list").rows
  end

  test "gives a failed run's error, exit and command; a 77's command is what a person runs" do
    cli = tools({ "wsm.list" => FakeTools.failure("wsm: no such source", exit: 3, command: %w[wsm list --json]),
                  "pmm.list" => FakeTools.failure("sudo", exit: 77, command: %w[pmm list --json]) })

    assert_attributes cli.list("wsm.list"), ok?: false, error: "wsm: no such source", exit_code: 3,
                                            command: %w[wsm list --json], code: 3
    assert_attributes cli.list("pmm.list"), needs_terminal?: true, command: %w[pmm list --json], error: "sudo"
  end

  test "says a refusal (a write under the read grant), and an API it cannot reach, without raising" do
    refused = "refused: a write request (ppm install) under --grant read"
    cli = tools({ "ppm.remove" => FakeTools.failure(refused, exit: nil, code: -32_002),
                  "ppm.list" => FakeTools.failure("the toolkit API at tcp://127.0.0.1:47100: Connection refused",
                                                  exit: nil) })

    assert_attributes cli.call("ppm.remove"), ok?: false, refused?: true, exit_code: nil, error: refused
    assert_attributes cli.list("ppm.list"), ok?: false, refused?: false, exit_code: nil, code: nil,
                                            error: "the toolkit API at tcp://127.0.0.1:47100: Connection refused"
  end

  test "streams a job's run with yes, each line as the tool prints it (Output#line), its exit the Result's" do
    install = ["ppm.install", { "package_spec" => "stack/ruby", "yes" => true }]
    cli = tools({ install => [{ "note" => "starting" }, "a child's line",
                              { "item" => "stack/ruby", "status" => "installed", "detail" => "3.4.1" },
                              { "summary" => "Installed 1 package" }, { "next" => "ppm show stack/ruby" }] })
    lines = []

    result = cli.stream(Anfs::Request.of("ppm.install", package_spec: "stack/ruby")) { lines << it }

    assert_attributes result, ok?: true, exit_code: 0
    assert_equal ["starting", "a child's line", "  stack/ruby  installed  3.4.1", "Installed 1 package",
                  "next: ppm show stack/ruby"], lines
    assert_equal [install], cli.streams
  end

  test "ends a failed stream with the failure's exit and message" do
    cli = tools({ ["pmm.up", { "machine" => "alpha", "yes" => true }] =>
                    FakeTools.ran(["booting"], exit: 2, error: "pmm: alpha: no image") })
    lines = []

    result = cli.stream(Anfs::Request.of("pmm.up", machine: "alpha")) { lines << it }

    assert_equal ["booting"], lines
    assert_attributes result, ok?: false, exit_code: 2, error: "pmm: alpha: no image"
  end

  test "records a typed call as its request without sending it; the stubs check its params" do
    request = Anfs::CLI.request { it.dsm.state(id: "anfs-x", state: "done", repo: "anfs-dev/docs", yes: nil) }

    assert_equal Anfs::Request.of("dsm.state", id: "anfs-x", state: "done", repo: "anfs-dev/docs"), request
    assert_equal ["dsm.state", "repo=anfs-dev/docs", "id=anfs-x", "state=done"], request.words
    assert_nil(Anfs::CLI.request { nil })
    assert_raises(ArgumentError) { Anfs::CLI.request { it.dsm.state(id: "anfs-x") } }
    assert_raises(ArgumentError) { Anfs::CLI.request { it.dsm.state(id: "anfs-x", state: "done", nope: 1) } }
  end

  test "is the listener in the container (ANFS_RPC_URL), else a pipe to the installed anfs rpc" do
    container = Anfs::CLI.new(client: Anfs::CLI.client({ "ANFS_RPC_URL" => "tcp://host.containers.internal:47100",
                                                         "ANFS_RPC_TOKEN" => "x" }))
    host = Anfs::CLI.new(client: Anfs::CLI.client({ "ANFS_BIN" => "/opt/anfs/bin" }))

    assert_predicate container, :listener?
    refute_predicate host, :listener?
    assert_equal "exec:/opt/anfs/bin/anfs rpc --grant write", Anfs::CLI.client({ "ANFS_BIN" => "/opt/anfs/bin" }).url
  end
end
