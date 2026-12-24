# frozen_string_literal: true

require "test_helper"

class JobsTest < UiTest
  def setup
    @hub = Anfs::Hub.new
    @packages = Anfs::KINDS.fetch("packages")
    @finished = Queue.new
    @answers = {}
    @tools = FakeTools.new do |method, params|
      @answers.fetch([method, params]) { FakeTools.failure("ppm: no such package", exit: 1) }
    end
    @jobs = Anfs::Jobs.new(hub: @hub, rpc: @tools, on_finish: ->(kind) { @finished << kind })
  end

  def run_job(*) = @jobs.start(*).tap { @finished.pop(timeout: 5) }

  # A kind's install, as a job calls it (a streaming call)
  def install(package) = ["ppm.package.install", { "package_spec" => package, "yes" => true }]

  test "runs the kind's command for the subject and keeps what it printed" do
    @answers[install("anfs/ruby")] = ["ran: install anfs/ruby", "to stderr"]

    job = run_job(@packages, "install", "anfs/ruby")

    assert_attributes job, status: "ok", exit_code: 0, title: "ppm.package.install package_spec=anfs/ruby"
    assert_equal ["ran: install anfs/ruby", "to stderr"], job.output
    assert_equal [install("anfs/ruby")], @tools.streaming_calls
    assert_empty @finished
  end

  test "marks a command that exits non-zero, or cannot be run, as failed" do
    @answers[["pmm.machine.up", { "machine" => "alpha", "yes" => true }]] = FakeTools.failure("pmm: not reachable", exit: nil)

    assert_attributes run_job(@packages, "install", "anfs/nope"), status: "failed", exit_code: 1
    assert_attributes run_job(Anfs::KINDS.fetch("machines"), "up", "alpha"), status: "failed", exit_code: nil
  end

  test "runs a source's push as anfs source push, its failure and stderr kept for Activity" do
    @answers[["anfs.source.push", { "source_arg" => "anfs/extensions", "yes" => true }]] =
      FakeTools.ran(["ran: source push anfs/extensions", "git@github.com: Permission denied (publickey)."],
                    exit: 1, error: "exit 1")

    job = run_job(Anfs::KINDS.fetch("sources"), "push", "anfs/extensions")

    assert_attributes job, status: "failed", exit_code: 1, title: "anfs.source.push source_arg=anfs/extensions"
    assert_equal ["ran: source push anfs/extensions", "git@github.com: Permission denied (publickey).", "exit 1"],
                 job.output
  end

  test "says what to run in a terminal for a command that needs one, and why a write is refused" do
    @answers[install("anfs/ruby")] =
      FakeTools.failure("needs a terminal", exit: 77, command: %w[ppm install anfs/ruby])
    @answers[["ppm.package.remove", { "installed" => "anfs/ruby", "yes" => true }]] =
      FakeTools.failure("refused: a write method (ppm remove) under the read grant", exit: nil, code: -32_002)

    needs = run_job(@packages, "install", "anfs/ruby")
    refused = run_job(@packages, "remove", "anfs/ruby")

    assert_attributes needs, status: "needs a terminal", exit_code: 77
    assert_equal ["Run this in a terminal: ppm install anfs/ruby"], needs.output
    assert_attributes refused, status: "failed", exit_code: nil
    assert_equal ["refused: a write method (ppm remove) under the read grant", Anfs::Jobs::REFUSED], refused.output
  end

  test "refuses a second command for a subject while one is running" do
    gate = Queue.new
    tools = FakeTools.new { gate.pop && [] }
    jobs = Anfs::Jobs.new(hub: @hub, rpc: tools, on_finish: ->(kind) { @finished << kind })

    first = jobs.start(@packages, "install", "anfs/ruby")

    assert_nil jobs.start(@packages, "remove", "anfs/ruby")
    refute_nil jobs.start(@packages, "install", "anfs/node")
    2.times { gate << true }
    2.times { @finished.pop(timeout: 5) }
    assert_equal "ok", first.status
  end

  test "tells the hub about the job, the list of jobs and the kind" do
    @answers[install("anfs/ruby")] = ["hi"]
    queue = @hub.follow

    job = run_job(@packages, "install", "anfs/ruby")

    keys = Array.new(queue.size) { queue.pop }
    assert_equal ["job:#{job.id}", "jobs", "packages"].sort, keys.uniq.sort
  end

  test "runs any owner's request (a plugin's action), under its key, linking back where it says" do
    state = Anfs::Request.of("dsm.item.update", id: "anfs-x", assignment: ["state=done"])
    @answers[["dsm.item.update", { "id" => "anfs-x", "assignment" => ["state=done"], "yes" => true }]] =
      [{ "info" => "anfs-x: done" }]
    owner = Struct.new(:key, :back).new("plugin:items", ["/items", "Back to Items"])
    queue = @hub.follow

    job = @jobs.start_call(owner:, verb: "state", subject: "anfs-x", request: state)
    assert_equal owner, @finished.pop(timeout: 5)

    assert_attributes job, key: "plugin:items", back: ["/items", "Back to Items"], status: "ok",
                           title: "dsm.item.update id=anfs-x assignment=state=done", output: ["anfs-x: done"]
    refute_nil @jobs.start_call(owner:, verb: "state", subject: "anfs-y", request: Anfs::Request.of("dsm.nope"))
    @finished.pop(timeout: 5)
    keys = Array.new(queue.size) { queue.pop }
    assert_includes keys, "plugin:items"
    assert_includes keys, "job:#{job.id}"
  end

  test "gives the newest job per subject of a kind" do
    @answers[install("anfs/ruby")] = []
    @answers[["ppm.package.remove", { "installed" => "anfs/ruby", "yes" => true }]] = []
    run_job(@packages, "install", "anfs/ruby")
    second = run_job(@packages, "remove", "anfs/ruby")

    assert_equal({ "anfs/ruby" => second }, @jobs.latest("packages"))
    assert_equal({}, @jobs.latest("machines"))
  end
end
