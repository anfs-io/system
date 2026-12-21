# frozen_string_literal: true

require "test_helper"
require "support/fake_api"

# The toolkit API's client (Anfs::RPC) and what runs over it (Anfs::CLI's reads, its streams for
# Anfs::Jobs), against FakeAPI: the API's side of a real socket
module RPCTestHelpers
  include RPCAnswers

  def teardown = @api&.close

  def api(transport = :tcp, &) = (@api = FakeAPI.new(transport, &))

  def rpc(token: nil) = Anfs::RPC.new(@api.url, token:, timeout: 2)

  def request(method, params) = { "jsonrpc" => "2.0", "id" => 1, "method" => method, "params" => params }
end

class RPCTest < UiTest
  include RPCTestHelpers

  test "is off without ANFS_RPC_URL, which leaves the tools to ANFS_BIN" do
    assert_nil Anfs::RPC.from_env({})
    assert_nil Anfs::RPC.from_env({ "ANFS_RPC_URL" => "" })
    assert_equal "unix:///run/anfs/rpc.sock", Anfs::RPC.from_env({ "ANFS_RPC_URL" => "unix:///run/anfs/rpc.sock" }).url
  end

  test "refuses a URL that is neither tcp:// nor unix://" do
    error = assert_raises(ArgumentError) { Anfs::RPC.new("http://localhost:47100") }
    assert_match(/tcp:/, error.message)
  end

  test "says what went wrong when nothing listens" do
    port = TCPServer.new("127.0.0.1", 0).then { |server| server.addr[1].tap { server.close } }

    error = assert_raises(Anfs::RPC::Error) { Anfs::RPC.new("tcp://127.0.0.1:#{port}").call("anfs.version") }
    assert_match %r{toolkit API at tcp://127.0.0.1:#{port}}, error.message
  end
end

class RPCCLITest < UiTest
  include RPCTestHelpers

  %i[tcp unix].each do |transport|
    test "runs a list over #{transport} (JSON-RPC 2.0's anfs.run) and parses its result, the token line first" do
      api(transport) { |_request, answer| answer.call(rpc_ok([{ "package" => "core/anfs" }])) }

      result = Anfs::CLI.new(rpc: rpc(token: "abc")).run("ppm", "list")

      assert_attributes result, ok?: true, rows: [{ "package" => "core/anfs" }]
      assert_equal [[{ "token" => "abc" }, request("anfs.run", "argv" => %w[ppm list])]], @api.connections(1)
    end
  end

  test "sends no token line without a token" do
    api(:unix) { |_request, answer| answer.call(rpc_ok([])) }

    Anfs::CLI.new(rpc: rpc(token: "")).run("pcm", "list")

    assert_equal [[request("anfs.run", "argv" => %w[pcm list])]], @api.connections(1)
  end

  test "shows the API's error where a tool's stderr would be, and a refusal" do
    api do |request, answer|
      argv = rpc_argv(request)
      answer.call(argv[0] == "wsm" ? rpc_exit(3, "wsm: no such source", argv) : rpc_error(-32_002, "refused: x"))
    end

    assert_attributes Anfs::CLI.new(rpc: rpc).run("wsm", "list"), ok?: false, error: "wsm: no such source", exit_code: 3
    assert_attributes Anfs::CLI.new(rpc: rpc).run("psm", "list"), error: "refused: x", exit_code: nil, refused?: true
  end

  test "keeps the command of a 77 for a person to run" do
    api { |_r, answer| answer.call(rpc_exit(77, "sudo", %w[pmm list --json])) }

    assert_attributes Anfs::CLI.new(rpc: rpc).run("pmm", "list"),
                      needs_terminal?: true, command: %w[pmm list --json], error: "sudo"
  end

  test "reports an API that cannot be reached" do
    api { |_r, answer| answer.call(rpc_ok([])) }
    url = @api.url
    @api.close

    assert_includes Anfs::CLI.new(rpc: Anfs::RPC.new(url)).run("ppm", "list").error, "toolkit API at #{url}"
  end

  test "calls one of the API's own methods, its result the rows" do
    api { |_r, answer| answer.call(rpc_ok({ "release" => "0.51.0-dev.1" })) }

    result = Anfs::CLI.new(rpc: rpc).call("anfs.version")

    assert_attributes result, ok?: true, rows: { "release" => "0.51.0-dev.1" }
    assert_equal [[request("anfs.version", {})]], @api.connections(1)
  end
end

class RPCJobsTest < UiTest
  include RPCTestHelpers

  def run_job(kind, verb, subject)
    finished = Queue.new
    jobs = Anfs::Jobs.new(hub: Anfs::Hub.new, cli: Anfs::CLI.new(rpc:), on_finish: ->(k) { finished << k })
    jobs.start(kind, verb, subject).tap { finished.pop(timeout: 5) }
  end

  def packages = Anfs::KINDS.fetch("packages")

  test "streams each line as it comes (run.output, the request's id) and asks for yes instead of the kind's -y" do
    api do |_request, answer|
      answer.call(rpc_output(out: "installing stack/ruby"))
      answer.call(rpc_output(out: "done").merge("params" => { "id" => 2, "out" => "another request's" }))
      answer.call(rpc_output(out: "done"))
      answer.call(rpc_ok({ "exit" => 0 }))
    end

    job = run_job(packages, "install", "stack/ruby")

    assert_attributes job, status: "ok", exit_code: 0, output: ["installing stack/ruby", "done"]
    assert_equal request("anfs.run", "argv" => %w[ppm install stack/ruby], "yes" => true, "stream" => true),
                 @api.connections(1).first.last
  end

  test "shows an action's JSON lines (its --json, units/cli/09) as the lines a person reads" do
    api do |_request, answer|
      answer.call(rpc_output(data: { "note" => "starting" }))
      answer.call(rpc_output(data: { "item" => "stack/ruby", "status" => "installed", "detail" => "3.4.1" }))
      answer.call(rpc_output(data: { "item" => "stack/git", "status" => "kept", "detail" => nil }))
      answer.call(rpc_output(data: { "warning" => "careful" }))
      answer.call(rpc_output(out: "a child's line"))
      answer.call(rpc_output(data: { "summary" => "Installed 1 package", "counts" => { "installed" => 1 },
                                     "exit" => 0 }))
      answer.call(rpc_output(data: { "next" => "ppm show stack/ruby" }))
      answer.call(rpc_output(data: { "result" => { "id" => "x" } }))
      answer.call(rpc_ok({ "exit" => 0 }))
    end

    job = run_job(packages, "install", "stack/ruby")

    assert_attributes job, status: "ok", exit_code: 0
    assert_equal ["starting", "  stack/ruby  installed  3.4.1", "  stack/git  kept", "warning: careful",
                  "a child's line", "Installed 1 package", "next: ppm show stack/ruby", '{"id":"x"}'], job.output
  end

  test "asks for yes on every kind's command: every tool takes -y" do
    api { |_request, answer| answer.call(rpc_ok({ "exit" => 0 })) }

    run_job(Anfs::KINDS.fetch("spaces"), "install", "lgat/next")

    assert_equal %w[wsm install lgat/next], @api.connections(1).first.last.dig("params", "argv")
  end

  test "says to run a command in a terminal on 77, which is not a failure" do
    api { |_request, answer| answer.call(rpc_exit(77, "needs a terminal", %w[pmm up -y alpha])) }

    job = run_job(Anfs::KINDS.fetch("machines"), "up", "alpha")

    assert_attributes job, status: "needs a terminal", exit_code: 77
    assert_equal "Run this in a terminal: pmm up -y alpha", job.output.last
  end

  test "says so when the grant is read and the command a write" do
    refusal = "refused: a write request (install) under --grant read"
    api { |_request, answer| answer.call(rpc_error(-32_002, refusal)) }

    job = run_job(packages, "install", "stack/ruby")

    assert_equal "failed", job.status
    assert_equal ["refused: a write request (install) under --grant read", Anfs::Jobs::REFUSED], job.output
  end
end

class PanelNeedsTerminalTest < UiTest
  test "shows a 77 as a command to run in a terminal, not as a failure" do
    result = Anfs::Result.new(rows: nil, error: "needs sudo", exit_code: 77, command: %w[pmm list --json])
    snapshot = Anfs::Store::Snapshot.new(result:, changed_at: Time.now)

    html = Views::Panel.new(kind: Anfs::KINDS.fetch("machines"), snapshot:).call

    assert_has html, "Run this in a terminal:", "pmm list --json", "needs sudo"
    refute_has html, "failed"
  end
end
