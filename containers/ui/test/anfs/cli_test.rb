# frozen_string_literal: true

require "test_helper"
require "support/fake_api"

# Anfs::CLI's host mode: the tools run from ANFS_BIN (shell scripts in a temp dir here)
class CLITest < UiTest
  def setup
    @bin = Dir.mktmpdir
    @cli = Anfs::CLI.new(bin_dir: @bin, timeout: 1, rpc: nil)
  end

  def teardown = FileUtils.rm_rf(@bin)

  def tool(name, script)
    path = File.join(@bin, name)
    File.write(path, "#!/bin/sh\n#{script}\n")
    File.chmod(0o755, path)
  end

  test "parses the list a tool prints, asking for --json with the log off" do
    tool "pmm", %(echo "[{\\"args\\":\\"$*\\",\\"log\\":\\"$ANFS_LOG\\"}]")

    result = @cli.run("pmm", "list")

    assert_predicate result, :ok?
    assert_equal [{ "args" => "list --json", "log" => "off" }], result.rows
  end

  test "ignores hints on stderr when the tool succeeds" do
    tool "pcm", "echo '[]'; echo 'pcm: nothing defined' >&2"

    assert_equal [], @cli.run("pcm", "list").rows
  end

  test "reports stderr and the exit code when the tool fails" do
    tool "wsm", "echo 'wsm: no such source' >&2; exit 3"

    assert_attributes @cli.run("wsm", "list"), ok?: false, rows: nil, error: "wsm: no such source", exit_code: 3
  end

  test "reports output that is not a JSON list" do
    tool "ppm", "echo 'stack/ruby 0.1.1'"
    tool "pim", "echo '{}'"

    assert_equal "ppm: output was not JSON", @cli.run("ppm", "list").error
    assert_equal "pim: expected a JSON list", @cli.run("pim", "list").error
  end

  test "reads a --json of any shape (a detail view, a plugin's read), here and through the toolkit API" do
    tool "chorus", %(echo "{\\"args\\":\\"$*\\"}")

    assert_equal({ "args" => "show anfs-x --json" }, @cli.read("chorus", "show", "anfs-x").rows)

    api = FakeAPI.new { |request, reply| reply.call(FakeAPI.rpc_ok({ "run" => FakeAPI.rpc_argv(request) })) }
    remote = Anfs::CLI.new(rpc: Anfs::RPC.new(api.url))
    assert_equal({ "run" => %w[chorus show anfs-x] }, remote.read("chorus", "show", "anfs-x").rows)
    assert_equal "chorus: expected a JSON list", remote.run("chorus", "show", "anfs-x").error
  ensure
    api&.close
  end

  test "reports a tool that is not there, as in a container, without running anything" do
    assert_attributes @cli.run("nope", "list"), ok?: false, exit_code: nil, error: "nope: #{Anfs::CLI::UNAVAILABLE}"
  end

  test "gives up on a tool that hangs" do
    tool "psm", "sleep 30"

    started = Time.now
    result = @cli.run("psm", "skills", "list")

    assert_equal "psm: no answer after 1s", result.error
    assert_operator Time.now - started, :<, 5
  end

  test "streams a job's command as it prints, stdout and stderr, its exit the Result's" do
    tool "ppm", %(echo "ran: $*"; echo "to stderr" >&2; exit 2)
    lines = []

    result = @cli.stream(%w[ppm install -y stack/ruby]) { lines << it.chomp }

    assert_equal ["ran: install -y stack/ruby", "to stderr"], lines
    assert_attributes result, exit_code: 2, error: nil
  end

  test "says why a job's command could not be run at all" do
    result = @cli.stream(%w[nope up -y alpha]) { flunk "no lines" }

    assert_attributes result, exit_code: nil, ok?: false
    assert_includes result.error, "No such file"
  end

  test "has none of the API's own methods on the host" do
    assert_attributes @cli.call("anfs.version"), ok?: false, error: Anfs::CLI::NO_API
    refute_predicate @cli, :listener?
  end
end
