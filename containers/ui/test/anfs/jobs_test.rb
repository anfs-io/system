# frozen_string_literal: true

require "test_helper"

class JobsTest < UiTest
  def setup
    @hub = Anfs::Hub.new
    @packages = Anfs::KINDS.fetch("packages")
    @finished = Queue.new
    @answers = {}
    @tools = FakeTools.new { |argv| @answers.fetch(argv) { FakeTools.failure("ppm: no such package", exit: 1) } }
    @jobs = Anfs::Jobs.new(hub: @hub, cli: @tools, on_finish: ->(kind) { @finished << kind })
  end

  def run_job(*) = @jobs.start(*).tap { @finished.pop(timeout: 5) }

  test "runs the kind's command for the subject and keeps what it printed" do
    @answers[%w[ppm install -y stack/ruby]] = ["ran: install -y stack/ruby", "to stderr"]

    job = run_job(@packages, "install", "stack/ruby")

    assert_attributes job, status: "ok", exit_code: 0, title: "ppm install -y stack/ruby"
    assert_equal ["ran: install -y stack/ruby", "to stderr"], job.output
    assert_empty @finished
  end

  test "marks a command that exits non-zero, or cannot be run, as failed" do
    @answers[%w[pmm up -y alpha]] = FakeTools.failure("pmm: not reachable", exit: nil)

    assert_attributes run_job(@packages, "install", "stack/nope"), status: "failed", exit_code: 1
    assert_attributes run_job(Anfs::KINDS.fetch("machines"), "up", "alpha"), status: "failed", exit_code: nil
  end

  test "runs a source's push as anfs src push, its failure and stderr kept for Activity" do
    @answers[%w[anfs src push -y stack]] =
      FakeTools.ran(["ran: src push -y stack", "git@github.com: Permission denied (publickey)."], exit: 1)

    job = run_job(Anfs::KINDS.fetch("sources"), "push", "stack")

    assert_attributes job, status: "failed", exit_code: 1, title: "anfs src push -y stack"
    assert_equal ["ran: src push -y stack", "git@github.com: Permission denied (publickey)."], job.output
  end

  test "says what to run in a terminal for a command that needs one, and why a write is refused" do
    @answers[%w[ppm install -y stack/ruby]] =
      FakeTools.failure("needs a terminal", exit: 77, command: %w[ppm install stack/ruby])
    @answers[%w[ppm remove -y stack/ruby]] =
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
    tools = FakeTools.new { |_| gate.pop && [] }
    jobs = Anfs::Jobs.new(hub: @hub, cli: tools, on_finish: ->(kind) { @finished << kind })

    first = jobs.start(@packages, "install", "stack/ruby")

    assert_nil jobs.start(@packages, "remove", "stack/ruby")
    refute_nil jobs.start(@packages, "install", "stack/node")
    2.times { gate << true }
    2.times { @finished.pop(timeout: 5) }
    assert_equal "ok", first.status
  end

  test "tells the hub about the job, the list of jobs and the kind" do
    @answers[%w[ppm install -y stack/ruby]] = ["hi"]
    queue = @hub.subscribe

    job = run_job(@packages, "install", "stack/ruby")

    keys = Array.new(queue.size) { queue.pop }
    assert_equal ["job:#{job.id}", "jobs", "packages"].sort, keys.uniq.sort
  end

  test "runs any owner's argv (a plugin's action), under its key, linking back where it says" do
    @answers[%w[chorus state anfs-x done]] = ["ran: state anfs-x done"]
    owner = Struct.new(:key, :back).new("plugin:items", ["/items", "Back to Items"])
    queue = @hub.subscribe

    job = @jobs.command(owner:, verb: "state", subject: "anfs-x", argv: %w[chorus state anfs-x done])
    assert_equal owner, @finished.pop(timeout: 5)

    assert_attributes job, key: "plugin:items", back: ["/items", "Back to Items"], status: "ok",
                           title: "chorus state anfs-x done", output: ["ran: state anfs-x done"]
    refute_nil @jobs.command(owner:, verb: "state", subject: "anfs-y", argv: %w[chorus nope])
    @finished.pop(timeout: 5)
    keys = Array.new(queue.size) { queue.pop }
    assert_includes keys, "plugin:items"
    assert_includes keys, "job:#{job.id}"
  end

  test "gives the newest job per subject of a kind" do
    @answers[%w[ppm install -y stack/ruby]] = []
    @answers[%w[ppm remove -y stack/ruby]] = []
    run_job(@packages, "install", "stack/ruby")
    second = run_job(@packages, "remove", "stack/ruby")

    assert_equal({ "stack/ruby" => second }, @jobs.latest("packages"))
    assert_equal({}, @jobs.latest("machines"))
  end
end
