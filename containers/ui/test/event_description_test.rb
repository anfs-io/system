# frozen_string_literal: true

require "test_helper"

# Activity's description column (anfs-wcnh2): one line per type anfs logs, from its data, and a
# generic line for any other type.
class EventDescriptionTest < UiTest
  def line(type, subject = nil, data = {})
    Anfs::EventDescription.line(Anfs::EventLog.entry({ "type" => "io.anfs.#{type}", "subject" => subject,
                                                       "data" => data }))
  end

  test "says what each type anfs logs did, from its data" do
    assert_equal "ppm installed anfs/anfs 0.44.0 (from 0.43.0)",
                 line("package.installed", "anfs/anfs", "version" => "0.44.0", "from" => "0.43.0")
    assert_equal "ppm installed anfs/anfs 0.44.0", line("package.installed", "anfs/anfs", "version" => "0.44.0")
    assert_equal "ppm failed on anfs/anfs at link: something is in the way",
                 line("package.failed", "anfs/anfs", "step" => "link", "error" => "something is in the way")
    assert_equal "container ui_ui_1 died (exit 1)", line("container.died", "ui_ui_1", "exit" => "1")
    assert_equal "container grafana_1 healthy", line("container.health", "grafana_1", "health" => "healthy")
    assert_equal "source anfs/kernel updated 9a924c3 → d91d08b",
                 line("source.updated", "anfs/kernel", "from" => "9a924c3f41cccd8d1b7797b2",
                                                       "to" => "d91d08b80ae21dd0140efa7b")
    assert_equal "organisation roteoh added (origin maxcole)",
                 line("organization.added", "roteoh", "origin" => "maxcole")
    assert_equal "organisation lgat changed: priority 1 → 2, ui none → true",
                 line("organization.changed", "lgat", "changed" => "priority,ui", "priority" => "2",
                                                      "priority_was" => "1", "ui" => "true", "ui_was" => "")
    assert_equal "source acme/tools added (https://github.com/acme/tools)",
                 line("source.added", "acme/tools", "url" => "https://github.com/acme/tools")
    assert_equal "source anfs/kernel changed: ref none → v0.51.0",
                 line("source.changed", "anfs/kernel", "changed" => "ref", "ref" => "v0.51.0", "ref_was" => "")
    assert_equal "source acme/tools removed", line("source.removed", "acme/tools", "url" => "x")
    assert_equal "anfs/kernel: 14 tests failed in 5 files at 066a667",
                 line("tests.failed", "anfs/kernel", "tests" => "14", "files" => "5",
                                                     "commit" => "066a667ed977f32df5a7")
    assert_equal "report r-1 created on anfs/anfs: cli.sh: --color",
                 line("report.created", "r-1", "package" => "anfs/anfs", "title" => "cli.sh: --color")
    assert_equal "coordinator claimed by acme-agent (from free)",
                 line("lease.claimed", "coordinator", "kind" => "acme-agent", "from" => "free")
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
    assert_equal Anfs::EventDescription::MAX, line("report.created", "r-1", "title" => "x" * 300).length
    assert_equal "ppm failed on anfs/anfs", line("package.failed", "anfs/anfs", "data" => [1])
  end

  test "puts the type in words" do
    assert_equal "Container died", Anfs::EventDescription.words("container.died")
    assert_equal "Report filed", Anfs::EventDescription.words("cnfs.partitia.report.filed")
    assert_equal "Run auth required", Anfs::EventDescription.words("run.auth-required")
    assert_equal "–", Anfs::EventDescription.words("")
  end
end
