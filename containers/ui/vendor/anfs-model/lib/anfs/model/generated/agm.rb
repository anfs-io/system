# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The agm tool's records
    module Agm
      # The harnesses installed, and whether agm can run each (agm harness: its key harness)
      class Harness < ::Anfs::Model::Base
        model "agm.harness",
              key: :harness,
              list: {
                method: "agm.harness.list",
                filters: %w[
                  harness status package version title command adapter skills instructions mcp hooks
                  contracts priority
                ],
                options: %w[all sort columns limit after offset pattern]
              },
              show: {
                method: "agm.harness.show",
                key: "harness",
                params: %w[yes harness]
              },
              scope: [],
              version: :version

        attributes(
          :adapter, :command, :contracts, :harness, :hooks, :instructions, :mcp, :package,
          :priority, :skills, :status, :title, :version
        )

        # Whether a session of each harness can start now, and if not, what to do (agm.harness.check)
        def self.check(**params, &) = client.call("agm.harness.check", wire(params), &)

        # Sign a harness in: its sign-in in a terminal window (agm.harness.login)
        def login(**params, &)
          run_verb("agm.harness.login", "harness", [], params, &)
        end
      end

      # Agent sessions: the host's, those run in a terminal, and the headless (agm session: its key
      # session)
      class Session < ::Anfs::Model::Base
        model "agm.session",
              key: :session,
              list: {
                method: "agm.session.list",
                filters: %w[
                  session space harness host coordinator status age name org since model route job
                  spent spent_usd state reason attach pid remote_control_name
                ],
                options: %w[headless all sort columns limit after offset pattern]
              },
              show: {
                method: "agm.session.show",
                key: "session",
                params: %w[yes session]
              },
              create: {
                method: "agm.session.create",
                key: nil,
                params: %w[
                  dry_run dir model keep shell continue remote_control no_remote_control event route
                  again note space yes harness
                ],
                fields: nil
              },
              remove: {
                method: "agm.session.remove",
                key: "session",
                params: %w[dry_run all yes session]
              },
              scope: [],
              version: nil

        attributes(
          :age, :attach, :coordinator, :harness, :host, :job, :model, :name, :org, :pid, :reason,
          :remote_control_name, :route, :session, :since, :space, :spent, :spent_usd, :state,
          :status, :approvals, :attempt, :command, :cwd, :ended, :event, :event_record, :events,
          :files, :harness_running, :held, :land, :landed, :redispatch, :remote_control, :repos,
          :space_id, :started, :submitted, :summary, :why, :dir, :keep, :shell, :continue,
          :no_remote_control, :again, :note
        )

        # Join a session at your terminal (a space: its coordinator's) (agm.session.attach)
        def attach(**params, &)
          run_verb("agm.session.attach", "session", [], params, &)
        end

        # Join a session in a new terminal window on this desktop (agm.session.open)
        def open(**params, &)
          run_verb("agm.session.open", "session", [], params, &)
        end

        # A session's output: the host's screen and history, or a headless one's stream (agm.session.logs)
        def logs(**params, &)
          run_verb("agm.session.logs", "session", [], params, &)
        end

        # Wait until a session stops working (the host's wait): its status (agm.session.wait)
        def wait(**params, &)
          run_verb("agm.session.wait", "session", [], params, &)
        end

        # Run each session's lifecycle hooks from the host's events (agm.session.watch)
        def self.watch(**params, &) = client.call("agm.session.watch", wire(params), &)

        # A message to a session: on the bus, in when it is idle (agm.session.send)
        def self.send_(**params, &) = client.call("agm.session.send", wire(params), &)
      end

      # Each MCP server an installed space declares (agm.mcp) (agm mcp: its key name)
      class Mcp < ::Anfs::Model::Base
        model "agm.mcp",
              key: :name,
              list: {
                method: "agm.mcp.list",
                filters: %w[server space kind name dir entry],
                options: %w[all sort columns limit after offset spec]
              },
              scope: [],
              version: nil

        attributes(
          :dir, :entry, :kind, :name, :server, :space
        )
      end

      # Each installed space's guard: SPACE LEVEL FROM REPOS (agm guard: its key space)
      class Guard < ::Anfs::Model::Base
        model "agm.guard",
              key: :space,
              list: {
                method: "agm.guard.list",
                filters: %w[space level from repos dir errors unresolved],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "agm.guard.show",
                key: "space",
                params: %w[yes space]
              },
              scope: [],
              version: nil

        attributes(
          :dir, :errors_field, :from, :level, :repos, :space, :unresolved, :layers, :level_from,
          :loosened, :override, :skip,
          renamed: {
            errors: "errors_field"
          }
        )

        # Whether <path> may be changed now, by its space's guard (agm.guard.check)
        def self.check(**params, &) = client.call("agm.guard.check", wire(params), &)
      end

      # Each installed space's hooks: SPACE EVENT ACTIONS FROM (agm hook: its key space)
      class Hook < ::Anfs::Model::Base
        model "agm.hook",
              key: :space,
              list: {
                method: "agm.hook.list",
                filters: %w[space event actions from errors],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "agm.hook.show",
                key: "space",
                params: %w[yes space]
              },
              scope: [],
              version: nil

        attributes(
          :actions, :errors_field, :event, :from, :space,
          renamed: {
            errors: "errors_field"
          }
        )

        # Run an event's hooks for a space: the runner every caller uses (agm.hook.run)
        def self.run(**params, &) = client.call("agm.hook.run", wire(params), &)
      end

      # The commits that touched its records, newest first (agm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "agm.git.history",
              key: :commit,
              list: {
                method: "agm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "agm.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end

      # The routes of the installed spaces (space.yml's agm.routes) (agm route: its key route)
      class Route < ::Anfs::Model::Base
        model "agm.route",
              key: :route,
              list: {
                method: "agm.route.list",
                filters: %w[
                  route status space on harness tools reason job space_id tools_from
                ],
                options: %w[sort columns limit after offset pattern]
              },
              scope: [],
              version: nil

        attributes(
          :harness, :job, :on, :reason, :route, :space, :space_id, :status, :tools, :tools_from
        )

        # Publish each installed space's coordinator and routes on the bus (agm.route.apply)
        def self.apply(**params, &) = client.call("agm.route.apply", wire(params), &)

        # What each route would do with an event, starting and writing nothing (agm.route.check)
        def self.check(**params, &) = client.call("agm.route.check", wire(params), &)
      end

      # The messages of a space, or the person's: MESSAGE KIND SPACE FOR WHAT AGE STATUS (agm
      # message: its key id)
      class Message < ::Anfs::Model::Base
        model "agm.message",
              key: :id,
              list: {
                method: "agm.message.list",
                filters: %w[
                  message kind space for what age status id step run from state
                ],
                options: %w[to all sort columns limit after offset space_arg]
              },
              show: {
                method: "agm.message.show",
                key: "id",
                params: %w[diff log yes id]
              },
              scope: [],
              version: nil

        attributes(
          :age, :for, :from, :id, :kind, :message, :run, :space, :state, :status, :step, :what
        )

        # Answer a message: approve or refuse, redispatch or dismiss, done (agm.message.answer)
        def answer(**params, &)
          run_verb("agm.message.answer", "id", [], params, &)
        end

        # Send a note or a report to a space's coordinator, or ask for an approval (agm.message.send)
        def self.send_(**params, &) = client.call("agm.message.send", wire(params), &)

        # What waits on the person, counted per space (agm.message.count)
        def self.count(**params, &) = client.call("agm.message.count", wire(params), &)
      end

      # Every job: its branch, repos, status and number (agm job: its key job)
      class Job < ::Anfs::Model::Base
        model "agm.job",
              key: :job,
              list: {
                method: "agm.job.list",
                filters: %w[job branch repos status number item],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "agm.job.show",
                key: "job",
                params: %w[yes job]
              },
              create: {
                method: "agm.job.create",
                key: "job",
                params: %w[dry_run from item name space yes job repo],
                fields: nil
              },
              update: {
                method: "agm.job.update",
                key: "job",
                params: %w[dry_run yes job field],
                assignment: nil,
                if: nil
              },
              remove: {
                method: "agm.job.remove",
                key: "job",
                params: %w[dry_run force yes job]
              },
              scope: [],
              version: nil

        attributes(
          :branch, :item, :job, :number, :repos, :status, :created, :dir, :env, :scratch, :vms,
          :from, :name, :space, :repo
        )

        # The files two or more jobs change (agm.job.overlap)
        def self.overlap(**params, &) = client.call("agm.job.overlap", wire(params), &)

        # The job's directory, one repo's worktree in it, its scratch or its VMs' (agm.job.path)
        def path(**params, &)
          run_verb("agm.job.path", "job", [], params, &)
        end

        # Go to the job's directory, a repo's worktree, its scratch or its VMs' (agm.job.cd)
        def cd(**params, &)
          run_verb("agm.job.cd", "job", [], params, &)
        end

        # The job's isolation variables as export lines (agm.job.env)
        def env(**params, &)
          run_verb("agm.job.env", "job", [], params, &)
        end

        # Run a command with the job's variables set (agm.job.run)
        def run(**params, &)
          run_verb("agm.job.run", "job", [], params, &)
        end

        # Fast-forward the job's branch into each repo's main, checked first (agm.job.merge)
        def merge(**params, &)
          run_verb("agm.job.merge", "job", [], params, &)
        end
      end

      # A job's worktrees: REPO PATH BRANCH AHEAD STATUS (agm worktree: its key repo)
      class Worktree < ::Anfs::Model::Base
        model "agm.worktree",
              key: :repo,
              list: {
                method: "agm.worktree.list",
                filters: %w[repo path branch ahead status origin main base],
                options: %w[job sort columns limit after offset pattern]
              },
              create: {
                method: "agm.worktree.create",
                key: "repo",
                params: %w[job dry_run yes repo],
                fields: nil
              },
              remove: {
                method: "agm.worktree.remove",
                key: "repo",
                params: %w[job dry_run force yes repo]
              },
              scope: %w[job],
              version: nil

        attributes(
          :ahead, :base, :branch, :main, :origin, :path, :repo, :status
        )
      end

      # The routines the installed spaces run: ROUTINE SPACE ON LAST NEXT (agm routine: its key
      # routine)
      class Routine < ::Anfs::Model::Base
        model "agm.routine",
              key: :routine,
              list: {
                method: "agm.routine.list",
                filters: %w[
                  routine space on last next name schedule event manual last_status last_run
                  audience tags description
                ],
                options: %w[all sort columns limit after offset pattern]
              },
              show: {
                method: "agm.routine.show",
                key: "routine",
                params: %w[space yes routine]
              },
              scope: [],
              version: nil

        attributes(
          :audience, :description, :event, :last, :last_run, :last_status, :manual, :name, :next,
          :on, :routine, :schedule, :space, :tags
        )

        # Run a routine once in a space: its steps in order, recorded (agm.routine.run)
        def run(**params, &)
          run_verb("agm.routine.run", "routine", [], params, &)
        end

        # Run the routines that are due: what anfsd's clock runs (agm.routine.dispatch)
        def self.dispatch(**params, &) = client.call("agm.routine.dispatch", wire(params), &)

        # The spaces' rsm: and cxm: blocks, printed as agm.routines entries (agm.routine.migrate)
        def self.migrate(**params, &) = client.call("agm.routine.migrate", wire(params), &)

        # Routines against their rules: those named, or every one (agm.routine.validate)
        def validate(**params, &)
          run_verb("agm.routine.validate", "routine", [], params, &)
        end
      end
    end
  end
end
