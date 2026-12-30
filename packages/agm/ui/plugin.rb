# frozen_string_literal: true

# agm's pages in anfs-ui (anfs-1msga): this host's harnesses and their drift, and a space's hooks
# and guard on its page. Read only through the toolkit API, with the Ruby SDK's typed methods
# (plugin.read { it.agm.harness.list }; agm's package.yml opens it, meta: {rpc: true}):
# agm.harness.list, agm.harness.show, agm.installation.validate, agm.hook.list and agm.guard.show (a
# space's Hooks section), agm.job.list, agm.job.overlap and agm.job.show (Jobs), all --grant read. It writes
# nothing; what needs a terminal (agm skip) is shown as the command to run, never called.
#
# Every path is AgmUi::Paths' (lib/paths.rb), the matcher and named paths below its only users,
# Admin's only (no organisation has them):
#   /admin/harnesses[/<name>]           this host's harnesses (agm harness list, show)
#   /admin/harnesses/drift              agm installation validate's rows
#   /admin/jobs[/<job>]                 this host's jobs (agm job list, show: a branch, anfs-61j5z)
require_relative "lib/agm_ui"

Anfs::Plugin.define("harnesses", label: "Harnesses") do
  # The rail: Harnesses in Toolkit (Admin's: this host's)
  nav "Harnesses", AgmUi::Paths::HARNESSES, section: :toolkit, icon: :hosts do
    nav "Drift", AgmUi::Paths::DRIFT
  end
  # Jobs in Toolkit too: this host's agents' work, each in its worktrees
  nav "Jobs", AgmUi::Paths::JOBS, section: :toolkit, icon: :repos

  # A space's lifecycle hooks on its page (anfs-1msga: agm hook list, each event's actions and
  # layer) and its guard (anfs-1cmao: agm guard show, the before-edit hook's level, repositories, a
  # live skip; a skip is a terminal's, shown as the command)
  if respond_to?(:space_section)
    space_section("Hooks") do |space|
      id = space.respond_to?(:space) ? space.space : space.to_h.transform_keys(&:to_s)["space"]
      hooks = AgmUi.rows(read { it.agm.hook.list }, AgmUi::Hook).select { it.space == id }
      Views::Hooks::SpaceSection.new(space: id, hooks:, guard: read { it.agm.guard.show(space: id) })
    end
  end

  # A harness's and a job's page are the kinds register's paths (harness_path, job_path: the ui's
  # one loop over the kinds, anfs-54g1f), its lists and the drift its own
  matcher :harness_name, /(#{AgmUi::Paths::HARNESS_PATTERN})/
  path(:harnesses) { |**query| AgmUi::Paths.harnesses(**query) }
  path(:harness_drift) { |**query| AgmUi::Paths.drift(**query) }
  matcher :job_name, /(#{AgmUi::Paths::JOB_PATTERN})/
  path(:jobs) { |**query| AgmUi::Paths.jobs(**query) }

  # This host's jobs (agm job list; one: agm job show)
  branch("jobs") do |r|
    r.is do
      # by its name: the SDK's typed agm.job.overlap comes with its next build
      result, overlap = plugin.read_all(->(anfs) { anfs.agm.job.list }, ->(anfs) { anfs.call("agm.job.overlap") })
      filters = AgmUi::JobFilters.parse(r.query_string, AgmUi.rows(result, AgmUi::Job))
      plugin_page("Jobs", Views::Jobs::List.new(result:, filters:, params: r.GET,
                                                overlap: AgmUi.rows(overlap, AgmUi::Overlap)))
    end
    r.get :job_name do |name|
      result = plugin.read { it.agm.job.show(job: name) }
      plugin_page(name, Views::Jobs::Show.new(result:, name:))
    end
  end

  routes do |r|
    r.is do
      result = plugin.read { it.agm.harness.list }
      filters = AgmUi::HarnessFilters.parse(r.query_string, AgmUi.rows(result, AgmUi::Harness))
      plugin_page("Harnesses", Views::Harnesses::List.new(result:, filters:, params: r.GET))
    end
    r.get "drift" do
      # by its name: the SDK's typed agm.installation.validate comes with its next build (anfs-ts6zw)
      result = plugin.read { it.call("agm.installation.validate") }
      filters = AgmUi::DriftFilters.parse(r.query_string, AgmUi.rows(result, AgmUi::Drift))
      plugin_page("Drift", Views::Harnesses::Drift.new(result:, filters:, params: r.GET))
    end
    r.get :harness_name do |name|
      result = plugin.read { it.agm.harness.show(harness: name) }
      plugin_page(name, Views::Harnesses::Show.new(result:, name:))
    end
  end
end
