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
    @jobs = Anfs::Jobs.new(hub: @hub, cli: @tools, on_finish: ->(kind) { @finished << kind })
  end

  def run_job(*) = @jobs.start(*).tap { @finished.pop(timeout: 5) }

  # A kind's install, as a job streams it
  def install(package) = ["ppm.install", { "package_spec" => package, "yes" => true }]

  test "runs the kind's command for the subject and keeps what it printed" do
    @answers[install("stack/ruby")] = ["ran: install stack/ruby", "to stderr"]

    job = run_job(@packages, "install", "stack/ruby")

    assert_attributes job, status: "ok", exit_code: 0, title: "ppm.install package_spec=stack/ruby"
    assert_equal ["ran: install stack/ruby", "to stderr"], job.output
    assert_equal [install("stack/ruby")], @tools.streams
    assert_empty @finished
  end

  test "marks a command that exits non-zero, or cannot be run, as failed" do
    @answers[["pmm.up", { "machine" => "alpha", "yes" => true }]] = FakeTools.failure("pmm: not reachable", exit: nil)

    assert_attributes run_job(@packages, "install", "stack/nope"), status: "failed", exit_code: 1
    assert_attributes run_job(Anfs::KINDS.fetch("machines"), "up", "alpha"), status: "failed", exit_code: nil
  end

  test "runs a source's push as anfs src push, its failure and stderr kept for Activity" do
    @answers[["anfs.src.push", { "source_arg" => "stack", "yes" => true }]] =
      FakeTools.ran(["ran: src push stack", "git@github.com: Permission denied (publickey)."],
                    exit: 1, error: "exit 1")

    job = run_job(Anfs::KINDS.fetch("sources"), "push", "stack")

    assert_attributes job, status: "failed", exit_code: 1, title: "anfs.src.push source_arg=stack"
    assert_equal ["ran: src push stack", "git@github.com: Permission denied (publickey).", "exit 1"], job.output
  end

  test "says what to run in a terminal for a command that needs one, and why a write is refused" do
    @answers[install("stack/ruby")] =
      FakeTools.failure("needs a terminal", exit: 77, command: %w[ppm install stack/ruby])
    @answers[["ppm.remove", { "installed" => "stack/ruby", "yes" => true }]] =
      FakeTools.failure("refused: a write request (ppm remove) under --grant read", exit: nil, code: -32_002)

    needs = run_job(@packages, "install", "stack/ruby")
    refused = run_job(@packages, "remove", "stack/ruby")

    assert_attributes needs, status: "needs a terminal", exit_code: 77
    assert_equal ["Run this in a terminal: ppm install stack/ruby"], needs.output
    assert_attributes refused, status: "failed", exit_code: nil
    assert_equal ["refused: a write request (ppm remove) under --grant read", Anfs::Jobs::REFUSED], refused.output
  end

  test "refuses a second command for a subject while one is running" do
    gate = Queue.new
    tools = FakeTools.new { gate.pop && [] }
    jobs = Anfs::Jobs.new(hub: @hub, cli: tools, on_finish: ->(kind) { @finished << kind })

    first = jobs.start(@packages, "install", "stack/ruby")

    assert_nil jobs.start(@packages, "remove", "stack/ruby")
    refute_nil jobs.start(@packages, "install", "stack/node")
    2.times { gate << true }
    2.times { @finished.pop(timeout: 5) }
    assert_equal "ok", first.status
  end

  test "tells the hub about the job, the list of jobs and the kind" do
    @answers[install("stack/ruby")] = ["hi"]
    queue = @hub.subscribe

    job = run_job(@packages, "install", "stack/ruby")

    keys = Array.new(queue.size) { queue.pop }
    assert_equal ["job:#{job.id}", "jobs", "packages"].sort, keys.uniq.sort
  end

  test "runs any owner's request (a plugin's action), under its key, linking back where it says" do
    state = Anfs::Request.of("dsm.state", id: "anfs-x", state: "done")
    @answers[["dsm.state", { "id" => "anfs-x", "state" => "done", "yes" => true }]] = [{ "info" => "anfs-x: done" }]
    owner = Struct.new(:key, :back).new("plugin:items", ["/items", "Back to Items"])
    queue = @hub.subscribe

    job = @jobs.command(owner:, verb: "state", subject: "anfs-x", request: state)
    assert_equal owner, @finished.pop(timeout: 5)

    assert_attributes job, key: "plugin:items", back: ["/items", "Back to Items"], status: "ok",
                           title: "dsm.state id=anfs-x state=done", output: ["anfs-x: done"]
    refute_nil @jobs.command(owner:, verb: "state", subject: "anfs-y", request: Anfs::Request.of("dsm.nope"))
    @finished.pop(timeout: 5)
    keys = Array.new(queue.size) { queue.pop }
    assert_includes keys, "plugin:items"
    assert_includes keys, "job:#{job.id}"
  end

  test "gives the newest job per subject of a kind" do
    @answers[install("stack/ruby")] = []
    @answers[["ppm.remove", { "installed" => "stack/ruby", "yes" => true }]] = []
    run_job(@packages, "install", "stack/ruby")
    second = run_job(@packages, "remove", "stack/ruby")

    assert_equal({ "stack/ruby" => second }, @jobs.latest("packages"))
    assert_equal({}, @jobs.latest("machines"))
  end
end
