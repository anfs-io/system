# frozen_string_literal: true

# Activity's description column (anfs-wcnh2): one line per type anfs emits, from its data, and a
# generic line for any other type.
RSpec.describe Anfs::EventDescription do
  def line(type, subject = nil, data = {})
    described_class.line(Anfs::EventLog.entry({ "type" => "io.anfs.#{type}", "subject" => subject, "data" => data }))
  end

  it "says what each type anfs emits did, from its data" do
    expect(line("package.installed", "core/anfs", "version" => "0.44.0", "from" => "0.43.0"))
      .to eq("ppm installed core/anfs 0.44.0 (from 0.43.0)")
    expect(line("package.installed", "core/anfs", "version" => "0.44.0")).to eq("ppm installed core/anfs 0.44.0")
    expect(line("package.failed", "core/anfs", "step" => "link", "error" => "something is in the way"))
      .to eq("ppm failed on core/anfs at link: something is in the way")
    expect(line("container.died", "ui_ui_1", "exit" => "1")).to eq("container ui_ui_1 died (exit 1)")
    expect(line("container.health", "grafana_1", "health" => "healthy")).to eq("container grafana_1 healthy")
    expect(line("source.updated", "core", "from" => "9a924c3f41cccd8d1b7797b2", "to" => "d91d08b80ae21dd0140efa7b"))
      .to eq("source core updated 9a924c3 → d91d08b")
    expect(line("tests.failed", "core", "tests" => "14", "files" => "5", "commit" => "066a667ed977f32df5a7"))
      .to eq("core: 14 tests failed in 5 files at 066a667")
    expect(line("report.filed", "r-1", "package" => "core/anfs", "title" => "cli.sh: --color"))
      .to eq("report r-1 filed on core/anfs: cli.sh: --color")
    expect(line("lease.claimed", "coordinator", "kind" => "claude", "from" => "free"))
      .to eq("coordinator claimed by claude (from free)")
    expect(line("run.failed", "01a2", "job" => "fix-r-3", "reason" => "exit", "exit" => "1"))
      .to eq("run fix-r-3 failed (exit 1)")
    expect(line("run.completed", "01a2", "rule" => "smoke",
                                         "cost_usd" => "0.0931")).to eq("run smoke completed ($0.09)")
    expect(line("approval.given", "01a1", "job" => "fix-r-2", "step" => "merge", "via" => "cli"))
      .to eq("merge of fix-r-2 approved (cli)")
  end

  it "falls back to the noun, the subject, the verb and the data's telling field; one line, cut long" do
    expect(line("container.started", "ui_ui_1", "id" => "e2c5")).to eq("container ui_ui_1 started")
    expect(line("podman.connected")).to eq("podman connected")
    expect(line("run.working", "01a2", "job" => "fix-r-3")).to eq("run fix-r-3 working")
    expect(line("inbox.dismissed", "01a1", "reason" => "done\nand more")).to eq("inbox 01a1 dismissed: done")
    expect(described_class.line(Anfs::EventLog.entry({ "type" => "io.cnfs.partitia.report.filed", "subject" => "x" })))
      .to eq("report x filed")
    expect(line("report.filed", "r-1", "title" => "x" * 300).length).to eq(Anfs::EventDescription::MAX)
    expect(line("package.failed", "core/anfs", "data" => [1])).to eq("ppm failed on core/anfs")
  end

  it "puts the type in words" do
    expect(described_class.words("container.died")).to eq("Container died")
    expect(described_class.words("cnfs.partitia.report.filed")).to eq("Report filed")
    expect(described_class.words("run.auth-required")).to eq("Run auth required")
    expect(described_class.words("")).to eq("–")
  end
end
