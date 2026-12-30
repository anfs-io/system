# frozen_string_literal: true

# The Harnesses plugin's Jobs (anfs-61j5z): this host's jobs (agm job list, one: agm job show),
# Admin's, read through the toolkit API (agm.job.list, agm.job.show). agm's --json as it writes it
# (test/fixtures: job-list.json, job-show-navy.json).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

class AgmJobsTest < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def fixtures
    @fixtures ||= {
      "agm.job.list" => fixture("job-list.json"),
      "agm.job.overlap" => fixture("job-overlap.json"),
      ["agm.job.show", { "job" => "navy" }] => fixture("job-show-navy.json")
    }
  end

  def body = last_response.body

  def rows = body.scan(/<tr class="jobs-row[^"]*" data-id="([^"]+)"/).flatten

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end

  test "the jobs: each one's status, repos and number, from agm job list" do
    get "/admin/jobs"

    assert_predicate last_response, :ok?
    assert_equal %w[grammar navy old], rows
    assert_has body, "3 jobs", "ahead 5", "kernel, anfs, sdk", 'href="/admin/jobs/navy"'
  end

  test "the overlap: the files two or more jobs change, by the jobs sharing them, the most first (agm job overlap)" do
    get "/admin/jobs"

    overlap = body[%r{<section class="jobs-overlap.*?</section>}m]
    refute_nil overlap
    assert_has overlap, "3 files two or more jobs change", "2 files", "1 file", "kernel/distro/lib/anfs/cli.sh",
               'href="/admin/jobs/navy"', 'href="/admin/jobs/old"'
    assert_equal ["navy grammar", "grammar old"], overlap.scan(/data-jobs="([^"]+)"/).flatten
  end

  test "no overlap: nothing said" do
    fixtures["agm.job.overlap"] = []
    get "/admin/jobs"

    refute_has body, "jobs-overlap"
  end

  test "the filters: a status's word (ahead), a repo, the search; a sort by number" do
    get "/admin/jobs?status=ahead"

    assert_equal %w[grammar], rows
    get "/admin/jobs?repo=anfs"

    assert_equal %w[navy], rows
    get "/admin/jobs?q=old"

    assert_equal %w[old], rows
    get "/admin/jobs?sort=number&dir=desc"

    assert_equal %w[old navy grammar], rows
  end

  test "one job: its repos, scratch, test VMs, and the commands that land and end it" do
    get "/admin/jobs/navy"

    assert_predicate last_response, :ok?
    assert_has body, "/home/me/.cache/anfs/organizations/anfs/jobs/navy/scratch", "2 ahead of main", "Test VMs",
               "/home/me/.local/share/anfs/organizations/anfs/jobs/navy/machines/deb", "agm job merge navy",
               "agm job remove navy"
  end

  test "the rail: Jobs in Toolkit beside Harnesses" do
    get "/admin/jobs"

    assert_has body, 'href="/admin/jobs"', 'href="/admin/harnesses"'
  end

  test "agm not answering: the failure in the page's place" do
    get "/admin/jobs/nope"

    assert_has body, "agm did not answer", "no fixture for agm.job.show"
  end
end
