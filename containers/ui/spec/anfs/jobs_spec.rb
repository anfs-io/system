# frozen_string_literal: true

RSpec.describe Anfs::Jobs do
  around { |example| Dir.mktmpdir { |dir| (@bin = dir) && example.run } }

  let(:hub) { Anfs::Hub.new }
  let(:packages) { Anfs::KINDS.fetch("packages") }
  let(:finished) { Queue.new }

  subject(:jobs) { described_class.new(hub:, bin_dir: @bin, on_finish: ->(kind) { finished << kind }) }

  def tool(name, script)
    path = File.join(@bin, name)
    File.write(path, "#!/bin/sh\n#{script}\n")
    File.chmod(0o755, path)
  end

  def run(*) = jobs.start(*).tap { finished.pop(timeout: 5) }

  it "runs the kind's command for the subject and keeps what it printed" do
    tool "ppm", %(echo "ran: $*"; echo "to stderr" >&2)

    job = run(packages, "install", "stack/ruby")

    expect(job).to have_attributes(status: "ok", exit_code: 0, title: "ppm install -y stack/ruby")
    expect(job.output).to contain_exactly("ran: install -y stack/ruby", "to stderr")
    expect(finished).to be_empty
  end

  it "marks a command that exits non-zero, or cannot be run, as failed" do
    tool "ppm", "echo 'ppm: no such package' >&2; exit 1"

    expect(run(packages, "install", "stack/nope")).to have_attributes(status: "failed", exit_code: 1)
    expect(run(Anfs::KINDS.fetch("machines"), "up", "alpha")).to have_attributes(status: "failed", exit_code: nil)
  end

  it "runs a source's push as anfs src push, its failure and stderr kept for Activity" do
    tool "anfs", %(echo "ran: $*"; echo "git@github.com: Permission denied (publickey)." >&2; exit 1)

    job = run(Anfs::KINDS.fetch("sources"), "push", "stack")

    expect(job).to have_attributes(status: "failed", exit_code: 1, title: "anfs src push -y stack")
    expect(job.output).to eq(["ran: src push -y stack", "git@github.com: Permission denied (publickey)."])
  end

  it "refuses a second command for a subject while one is running" do
    tool "ppm", "sleep 0.3"

    first = jobs.start(packages, "install", "stack/ruby")

    expect(jobs.start(packages, "remove", "stack/ruby")).to be_nil
    expect(jobs.start(packages, "install", "stack/node")).not_to be_nil
    2.times { finished.pop(timeout: 5) }
    expect(first.status).to eq("ok")
  end

  it "tells the hub about the job, the list of jobs and the kind" do
    tool "ppm", "echo hi"
    queue = hub.subscribe

    job = run(packages, "install", "stack/ruby")

    keys = Array.new(queue.size) { queue.pop }
    expect(keys.uniq).to contain_exactly("job:#{job.id}", "jobs", "packages")
  end

  it "runs any owner's argv (a plugin's action), under its key, linking back where it says" do
    tool "chorus", %(echo "ran: $*")
    owner = Struct.new(:key, :back).new("plugin:items", ["/items", "Back to Items"])
    queue = hub.subscribe

    job = jobs.command(owner:, verb: "state", subject: "anfs-x", argv: %w[chorus state anfs-x done])
    expect(finished.pop(timeout: 5)).to eq(owner)

    expect(job).to have_attributes(key: "plugin:items", back: ["/items", "Back to Items"], status: "ok",
                                   title: "chorus state anfs-x done", output: ["ran: state anfs-x done"])
    expect(jobs.command(owner:, verb: "state", subject: "anfs-y", argv: %w[chorus nope])).not_to be_nil
    finished.pop(timeout: 5)
    sleep 0.05
    expect(Array.new(queue.size) { queue.pop }).to include("plugin:items", "job:#{job.id}")
  end

  it "gives the newest job per subject of a kind" do
    tool "ppm", "exit 0"
    run(packages, "install", "stack/ruby")
    second = run(packages, "remove", "stack/ruby")

    expect(jobs.latest("packages")).to eq("stack/ruby" => second)
    expect(jobs.latest("machines")).to eq({})
  end
end
