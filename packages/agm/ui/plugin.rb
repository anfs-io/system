# frozen_string_literal: true

# agm's pages in anfs-ui (anfs-1msga): this host's harnesses and their drift, a space's hooks and
# guard on its page, and its agents (rugby, anfs-0pksx: Launch agent, a session's page, for a person
# with no terminal). Read only through the toolkit API, with the Ruby SDK's typed methods
# (plugin.read { it.agm.harness.list }; agm's package.yml opens it, meta: {rpc: true}):
# agm.harness.list, agm.harness.show, agm.installation.validate, agm.hook.list and agm.guard.show (a
# space's Hooks section), agm.job.list, agm.job.overlap and agm.job.show (Jobs), agm.session.list,
# show and logs and agm.harness.check --space (Agents: Launch agent's choices and its Remote Control
# box), all --grant read. Its writes are agm's, each a job
# of the ui's (plugin_act: the ui's checks, then the call): agm.session.create (Start), send
# (--typed: the message box), open (Open in Terminal) and remove (Stop), agm.harness.login (Sign
# in). What needs a terminal (agm skip) is shown as the command to run, never called.
#
# Every path is AgmUi::Paths' (lib/paths.rb), the matcher and named paths below its only users:
#   /admin/harnesses[/<name>]           this host's harnesses (agm harness list, show)
#   /admin/harnesses/<name>/login       POST: its sign-in in a terminal window (agm harness login)
#   /admin/harnesses/drift              agm installation validate's rows
#   /admin/jobs[/<job>]                 this host's jobs (agm job list, show: a branch, anfs-61j5z)
#   /admin/sessions, /<org>/sessions    every agent session, the organisation's (agm session list)
#   /<space>/sessions                   a space's (the Agents section's frame); POST: Start
#   /<space>/sessions/new               the Launch dialog's choices (agm harness check)
#   /<space>/sessions/new/<job>         its Start under way: starting, then the session's page or
#                                       why it did not start (the ui's job of agm session create)
#   /<space>/sessions/<name>            a session's page; DELETE: Stop
#   /<space>/sessions/<name>/screen     its screen, the page's frame (agm session logs)
#   /<space>/sessions/<name>/messages   POST: a message (agm session send --typed)
#   /<space>/sessions/<name>/terminal   POST: Open in Terminal (agm session open)
require_relative "lib/agm_ui"

Anfs::Plugin.define("harnesses", label: "Harnesses") do
  # The rail: Harnesses in Toolkit (Admin's: this host's)
  nav "Harnesses", AgmUi::Paths::HARNESSES, section: :toolkit, icon: :hosts do
    nav "Drift", AgmUi::Paths::DRIFT
  end
  # Jobs in Toolkit too: this host's agents' work, each in its worktrees
  nav "Jobs", AgmUi::Paths::JOBS, section: :toolkit, icon: :repos
  # Agents in Work: the agent sessions (an organisation's in it), the count those running on this host
  nav "Agents", AgmUi::Paths::SESSIONS, section: :work, icon: AgmUi::ICON,
                                        count: -> { AgmUi.running(self) }

  # A space's agents on its page, first (rugby): Launch agent and its sessions, read in frames of
  # their own so the page waits for neither
  if respond_to?(:space_section)
    space_section("Agents") do |space|
      id = space.respond_to?(:space) ? space.space : space.to_h.transform_keys(&:to_s)["space"]
      Views::Sessions::SpaceSection.new(space: id) unless id.to_s.empty?
    end
  end

  # A space's lifecycle hooks on its page (anfs-1msga: agm hook list, each event's actions and
  # layer) and its guard (anfs-1cmao: agm guard show, the before-edit hook's level, repositories, a
  # live skip; a skip is a terminal's, shown as the command), both read at once (each a few seconds
  # cold: jersey anfs-6deiy)
  if respond_to?(:space_section)
    space_section("Hooks") do |space|
      id = space.respond_to?(:space) ? space.space : space.to_h.transform_keys(&:to_s)["space"]
      list, guard = read_all(->(anfs) { anfs.agm.hook.list }, ->(anfs) { anfs.agm.guard.show(space: id) })
      hooks = AgmUi.rows(list, AgmUi::Hook).select { it.space == id }
      Views::Hooks::SpaceSection.new(space: id, hooks:, guard:)
    end
  end

  # A harness's and a job's page are the kinds register's paths (harness_path, job_path: the ui's
  # one loop over the kinds, anfs-54g1f), its lists and the drift its own
  matcher :harness_name, /(#{AgmUi::Paths::HARNESS_PATTERN})/
  path(:harnesses) { |**query| AgmUi::Paths.harnesses(**query) }
  path(:harness_drift) { |**query| AgmUi::Paths.drift(**query) }
  matcher :job_name, /(#{AgmUi::Paths::JOB_PATTERN})/
  path(:jobs) { |**query| AgmUi::Paths.jobs(**query) }
  matcher :session_name, /(#{AgmUi::Paths::SESSION_PATTERN})/

  # The agent sessions (rugby): every one (Admin's), an organisation's or a space's; one, its page
  # and its screen; Start, Stop, a message, Open in Terminal, each a job (plugin_act)
  branch("sessions") do |r|
    here = space
    r.is do
      r.get do
        result, harnesses = AgmUi.concurrently(-> { plugin.read { it.agm.session.list } },
                                               -> { plugin.read { it.agm.harness.list } })
        sessions = AgmUi.sessions(result, here)
        titles = AgmUi.titles(harnesses)
        next Views::Sessions::List.new(result:, sessions:, titles:) if env["HTTP_TURBO_FRAME"] == Views::Sessions::LIST

        plugin_page("Agents", Views::Sessions::Page.new(result:, sessions:, titles:, space: here))
      end
      # Start: the dialog's frame shows the job under way (Views::Sessions::Starting, which follows
      # it), or the one already starting here
      r.post do
        next unless here

        plugin_act("launch", here) do |job, call|
          job ||= AgmUi.starting(jobs, plugin.key, here)
          response["content-type"] = Anfs::UIKit::TURBO_STREAM
          Views::PageUpdate.new(target: Views::Sessions::LAUNCH,
                                content: Views::Sessions::Starting.new(space: here, job:, call:))
        end
      end
    end
    r.get "new" do
      next unless here

      Views::Sessions::Launch.new(space: here, result: plugin.read("agm.harness.check", { "space" => here }))
    end
    # The Start's progress, its frame read again until the job ends: then the session's page, found
    # in the space's sessions by the name agm said it started (or why it did not start)
    r.get "new", String do |id|
      next unless here && (job = plugin_job(id, here))

      session = (AgmUi.launched(job, plugin.read { it.agm.session.list }, here) unless job.running?)
      titles = AgmUi.titles(plugin.read { it.agm.harness.list })
      Views::Sessions::Launching.new(space: here, job:, session:, titles:)
    end
    r.on :session_name do |name|
      next unless here

      r.is do
        r.get do
          result, harnesses = AgmUi.concurrently(-> { plugin.read { it.agm.session.show(session: name) } },
                                                 -> { plugin.read { it.agm.harness.list } })
          session = AgmUi.session(result, name, here)
          response.status = 404 unless session
          plugin_page(session ? "Agent #{session.session.to_s.split("/").last}" : name,
                      Views::Sessions::Show.new(space: here, name:, session:, titles: AgmUi.titles(harnesses), result:))
        end
        r.delete { plugin_act("stop", name) }
      end
      # the screen is read fresh each time: a kept read would show it as it was
      r.get("screen") do
        logs, show = AgmUi.screen(rpc, name)
        Views::Sessions::Screen.new(result: logs, session: AgmUi.session(show, name, here))
      end
      r.post("messages") { plugin_act("send", name) }
      r.post("terminal") { plugin_act("open", name) }
    end
  end

  # This host's jobs (agm job list; one: agm job show)
  branch("jobs") do |r|
    r.is do
      result, overlap = AgmUi.concurrently(-> { plugin.read { it.agm.job.list } }, -> { AgmUi.overlap(plugin) })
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
    # Sign in (the Launch dialog's): agm harness login, its sign-in in a terminal window
    r.post(:harness_name, "login") { |name| plugin_act("login", name) }
  end

  # The writes (rugby), each agm's own command; nil refuses (422): a name no path could carry, an
  # empty message. Start: agm session create <harness> --space <space> --shell (the login shell's
  # environment, as a terminal's), in the space's directory, --remote-control as its box says, else
  # --no-remote-control (by name: the SDK's typed create has neither until its next build)
  action "launch" do |params, anfs|
    harness = params["harness"].to_s
    next unless AgmUi.name?(harness)

    anfs.call("agm.session.create", harness:, space: params["subject"], shell: true,
                                    **AgmUi.remote_control(params, harness), yes: true)
  end
  # Stop: agm session remove <name> -y (what it started ends too)
  action("stop") { |params, anfs| anfs.agm.session.remove(session: params["subject"], yes: true) }
  # The message box: agm session send --typed <name> <text> (the person's own words, as typed)
  action "send" do |params, anfs|
    text = AgmUi.text(params["text"])
    next unless text

    anfs.call("agm.session.send", to: params["subject"], text: [text], typed: true, yes: true)
  end
  # Open in Terminal: agm session open <name> (agm session attach in a terminal window)
  action("open") { |params, anfs| anfs.call("agm.session.open", session: params["subject"], yes: true) }
  # Sign in: agm harness login <harness> -y (its sign-in in a terminal window)
  action "login" do |params, anfs|
    next unless AgmUi.name?(params["subject"])

    anfs.call("agm.harness.login", harness: params["subject"], yes: true)
  end

  # Inside an organisation (anfs/ui's organization_pages): a space's agents at its path
  # (/<org>/<space path>/sessions/...), sessions a kind agm declares (package.yml meta: kinds)
  organization_pages "sessions" if respond_to?(:organization_pages)
end
