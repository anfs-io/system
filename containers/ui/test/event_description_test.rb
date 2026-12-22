# frozen_string_literal: true

require "test_helper"

# Activity's description column (anfs-wcnh2): one line per type anfs emits, from its data, and a
# generic line for any other type.
class EventDescriptionTest < UiTest
  def line(type, subject = nil, data = {})
    Anfs::EventDescription.line(Anfs::EventLog.entry({ "type" => "io.anfs.#{type}", "subject" => subject,
                                                       "data" => data }))
  end

  test "says what each type anfs emits did, from its data" do
    assert_equal "ppm installed anfs/anfs 0.44.0 (from 0.43.0)",
                 line("package.installed", "anfs/anfs", "version" => "0.44.0", "from" => "0.43.0")
    assert_equal "ppm installed anfs/anfs 0.44.0", line("package.installed", "anfs/anfs", "version" => "0.44.0")
    assert_equal "ppm failed on anfs/anfs at link: something is in the way",
                 line("package.failed", "anfs/anfs", "step" => "link", "error" => "something is in the way")
    assert_equal "container ui_ui_1 died (exit 1)", line("container.died", "ui_ui_1", "exit" => "1")
    assert_equal "container grafana_1 healthy", line("container.health", "grafana_1", "health" => "healthy")
    assert_equal "source anfs/core updated 9a924c3 → d91d08b",
                 line("source.updated", "anfs/core", "from" => "9a924c3f41cccd8d1b7797b2",
                                                     "to" => "d91d08b80ae21dd0140efa7b")
    assert_equal "anfs/core: 14 tests failed in 5 files at 066a667",
                 line("tests.failed", "anfs/core", "tests" => "14", "files" => "5", "commit" => "066a667ed977f32df5a7")
    assert_equal "report r-1 filed on anfs/anfs: cli.sh: --color",
                 line("report.filed", "r-1", "package" => "anfs/anfs", "title" => "cli.sh: --color")
    assert_equal "coordinator claimed by claude (from free)",
                 line("lease.claimed", "coordinator", "kind" => "claude", "from" => "free")
    assert_equal "run fix-r-3 failed (exit 1)",
                 line("run.failed", "01a2", "job" => "fix-r-3", "reason" => "exit", "exit" => "1")
    assert_equal "run smoke completed ($0.09)", line("run.completed", "01a2", "rule" => "smoke", "cost_usd" => "0.0931")
    assert_equal "merge of fix-r-2 approved (cli)",
                 line("approval.given", "01a1", "job" => "fix-r-2", "step" => "merge", "via" => "cli")
  end

  test "falls back to the noun, the subject, the verb and the data's telling field; one line, cut long" do
    assert_equal "container ui_ui_1 started", line("container.started", "ui_ui_1", "id" => "e2c5")
    assert_equal "podman connected", line("podman.connected")
    assert_equal "run fix-r-3 working", line("run.working", "01a2", "job" => "fix-r-3")
    assert_equal "inbox 01a1 dismissed: done", line("inbox.dismissed", "01a1", "reason" => "done\nand more")
    assert_equal "report x filed",
                 Anfs::EventDescription.line(Anfs::EventLog.entry({ "type" => "io.cnfs.partitia.report.filed",
                                                                    "subject" => "x" }))
    assert_equal Anfs::EventDescription::MAX, line("report.filed", "r-1", "title" => "x" * 300).length
    assert_equal "ppm failed on anfs/anfs", line("package.failed", "anfs/anfs", "data" => [1])
  end

  test "puts the type in words" do
    assert_equal "Container died", Anfs::EventDescription.words("container.died")
    assert_equal "Report filed", Anfs::EventDescription.words("cnfs.partitia.report.filed")
    assert_equal "Run auth required", Anfs::EventDescription.words("run.auth-required")
    assert_equal "–", Anfs::EventDescription.words("")
  end
end
