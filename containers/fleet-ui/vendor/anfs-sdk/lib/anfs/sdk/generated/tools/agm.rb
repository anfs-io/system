# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the agent manager: harnesses, what each runs, and each space's coordinator
      #
      # The tool agm (anfs/agm). agm: 1 method, the groups harness, session, coordinator, mcp, guard,
      # skip, hook, section, config, git, dispatch, route, message, job, worktree, sandbox,
      # interaction, routine, installation.
      class Agm < ::Anfs::SDK::Tool
        # The agm harness commands
        def harness
          @harness ||= Harness.new(@client)
        end

        # The agm session commands
        def session
          @session ||= Session.new(@client)
        end

        # The agm coordinator commands
        def coordinator
          @coordinator ||= Coordinator.new(@client)
        end

        # The agm mcp commands
        def mcp
          @mcp ||= Mcp.new(@client)
        end

        # The agm guard commands
        def guard
          @guard ||= Guard.new(@client)
        end

        # The agm skip commands
        def skip
          @skip ||= Skip.new(@client)
        end

        # The agm hook commands
        def hook
          @hook ||= Hook.new(@client)
        end

        # The agm section commands
        def section
          @section ||= Section.new(@client)
        end

        # The agm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The agm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The agm dispatch commands
        def dispatch
          @dispatch ||= Dispatch.new(@client)
        end

        # The agm route commands
        def route
          @route ||= Route.new(@client)
        end

        # The agm message commands
        def message
          @message ||= Message.new(@client)
        end

        # The agm job commands
        def job
          @job ||= Job.new(@client)
        end

        # The agm worktree commands
        def worktree
          @worktree ||= Worktree.new(@client)
        end

        # The agm sandbox commands
        def sandbox
          @sandbox ||= Sandbox.new(@client)
        end

        # The agm interaction commands
        def interaction
          @interaction ||= Interaction.new(@client)
        end

        # The agm routine commands
        def routine
          @routine ||= Routine.new(@client)
        end

        # The agm installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # Give each harness its instructions, skills and MCP servers
        #
        # Give every installed harness what is declared for it: your instructions file
        # (ANFS_AGM_INSTRUCTIONS, linked where each harness reads its user instructions; a
        # file of yours there is left, said), the skills (psm apply: the user scope;
        # wsm skill install: each installed space's), the spaces' MCP servers (wsm mcp
        # sync, to each harness's adapter) and each adapter's hooks, with what it sets
        # up for your phone (ANFS_AGM_REMOTE). -n says what it would do (agm
        # installation validate's rows)
        #
        # Method agm.apply (agm apply). Grant: write. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be done (agm installation validate)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def apply(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          _call("agm.apply", params, &)
        end

        # agm harness: 4 methods
        class Harness < ::Anfs::SDK::Tool
          # The result of agm.harness.list: a row with the fields adapter (String, nil), command (String, nil),
          # contracts (Array<String>), harness (String, nil), hooks (Hash, nil), instructions (Hash, nil), mcp
          # (Hash, nil), package (String, nil), priority (Numeric, nil), skills (Hash, nil), status (String,
          # nil), title (String, nil), version (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            adapter: nil,
            command: nil,
            contracts: :array,
            harness: nil,
            hooks: nil,
            instructions: nil,
            mcp: nil,
            package: nil,
            priority: nil,
            skills: nil,
            status: nil,
            title: nil,
            version: nil
          )

          # The result of agm.harness.show: the object with the fields adapter (String, nil), command (String,
          # nil), contracts (Array<String>), harness (String, nil), hooks (Hash), instructions (Hash), mcp
          # (Hash), package (String, nil), priority (Numeric, nil), skills (Hash), status (String, nil), title
          # (String, nil), version (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            adapter: nil,
            command: nil,
            contracts: :array,
            harness: nil,
            hooks: nil,
            instructions: nil,
            mcp: nil,
            package: nil,
            priority: nil,
            skills: nil,
            status: nil,
            title: nil,
            version: nil
          )

          # The result of agm.harness.check: a row with the fields detail (String, nil), fix (String, nil),
          # harness (String, nil), login (Boolean, nil), package (String, nil), priority (Numeric, nil), ready
          # (Boolean, nil), remote_control (Boolean, nil), remote_control_default (Boolean, nil),
          # remote_control_help (String, nil), remote_control_name (String, nil), remote_control_title (String,
          # nil), status (String, nil), title (String, nil).
          CheckResult = ::Anfs::SDK::Result.define(
            detail: nil,
            fix: nil,
            harness: nil,
            login: nil,
            package: nil,
            priority: nil,
            ready: nil,
            remote_control: nil,
            remote_control_default: nil,
            remote_control_help: nil,
            remote_control_name: nil,
            remote_control_title: nil,
            status: nil,
            title: nil
          )

          # The harnesses installed, and whether agm can run each
          #
          # The harnesses: each installed package whose package.yml says it is one
          # (meta.harness): HARNESS STATUS PACKAGE VERSION. STATUS is ok, no-adapter (agm
          # can sync what it reads, not run its agents: its package ships no
          # ~/.local/lib/agm.d/<package>/adapter), missing (its command is not on PATH) or,
          # with --all, available (a source has it, not installed)
          #
          # Method agm.harness.list (agm harness list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Also those the sources have, not installed
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param command [String, Array<String>] Only the rows whose command matches: globs (--command=GLOBS)
          # @param adapter [String, Array<String>] Only the rows whose adapter matches: globs (--adapter=GLOBS)
          # @param skills [String, Array<String>] Only the rows whose skills matches: globs (--skills=GLOBS)
          # @param instructions [String, Array<String>] Only the rows whose instructions matches: globs
          #   (--instructions=GLOBS)
          # @param mcp [String, Array<String>] Only the rows whose mcp matches: globs (--mcp=GLOBS)
          # @param hooks [String, Array<String>] Only the rows whose hooks matches: globs (--hooks=GLOBS)
          # @param contracts [String, Array<String>] Only the rows whose contracts matches: globs
          #   (--contracts=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            harness: nil,
            status: nil,
            package: nil,
            version: nil,
            title: nil,
            command: nil,
            adapter: nil,
            skills: nil,
            instructions: nil,
            mcp: nil,
            hooks: nil,
            contracts: nil,
            priority: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "harness" => harness,
              "status" => status,
              "package" => package,
              "version" => version,
              "title" => title,
              "command" => command,
              "adapter" => adapter,
              "skills" => skills,
              "instructions" => instructions,
              "mcp" => mcp,
              "hooks" => hooks,
              "contracts" => contracts,
              "priority" => priority,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.harness.list", params, &)
          end

          # One harness: its package, its adapter, what it reads where
          #
          # Method agm.harness.show (agm harness show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Numeric] (required; the argument harness; harness)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            harness:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "harness" => harness
            }
            _call("agm.harness.show", params, &)
          end

          # Whether a session of each harness can start now, and if not, what to do
          #
          # Each harness (those named, or every one the sources have), the highest
          # priority first: STATUS ready (agm session create can start it now),
          # not-installed (its package is not installed), missing (its command is not
          # on PATH), signed-out (its adapter's auth check says it is not signed in:
          # agm harness login, where it has a sign-in) or no-host (no session host to
          # run it in). DETAIL says it in plain words, for a person with no terminal;
          # --json's fix is the command that puts it right, login whether agm harness
          # login can; remote_control whether it declares Remote Control (its title and
          # help the words a person reads), remote_control_default whether agm session
          # create turns it on for a session of it at the space's root now (it would take
          # the coordinator), remote_control_name its name there. The ui's Launch agent
          # reads it
          #
          # Method agm.harness.check (agm harness check). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space a session would start in (default: ANFS_SPACE, else the
          #   directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param ready [String, Array<String>] Only the rows whose ready matches: globs (--ready=GLOBS)
          # @param login [String, Array<String>] Only the rows whose login matches: globs (--login=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param remote_control [String, Array<String>] Only the rows whose remote_control matches: globs
          #   (--remote_control=GLOBS)
          # @param remote_control_default [String, Array<String>] Only the rows whose remote_control_default
          #   matches: globs (--remote_control_default=GLOBS)
          # @param remote_control_name [String, Array<String>] Only the rows whose remote_control_name matches:
          #   globs (--remote_control_name=GLOBS)
          # @param remote_control_title [String, Array<String>] Only the rows whose remote_control_title
          #   matches: globs (--remote_control_title=GLOBS)
          # @param remote_control_help [String, Array<String>] Only the rows whose remote_control_help matches:
          #   globs (--remote_control_help=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param harness_arg [String, Numeric, Array<String, Numeric>] (the argument [harness...]; harness)
          # @return [Array<CheckResult>, Anfs::SDK::Page] a row each: the fields are CheckResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            space: nil,
            yes: nil,
            harness: nil,
            status: nil,
            detail: nil,
            title: nil,
            ready: nil,
            login: nil,
            fix: nil,
            package: nil,
            priority: nil,
            remote_control: nil,
            remote_control_default: nil,
            remote_control_name: nil,
            remote_control_title: nil,
            remote_control_help: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            harness_arg: nil,
            &
          )
            params = {
              "space" => space,
              "yes" => yes,
              "harness" => harness,
              "status" => status,
              "detail" => detail,
              "title" => title,
              "ready" => ready,
              "login" => login,
              "fix" => fix,
              "package" => package,
              "priority" => priority,
              "remote_control" => remote_control,
              "remote_control_default" => remote_control_default,
              "remote_control_name" => remote_control_name,
              "remote_control_title" => remote_control_title,
              "remote_control_help" => remote_control_help,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "harness_arg" => harness_arg
            }
            _call("agm.harness.check", params, &)
          end

          # Sign a harness in: its sign-in in a terminal window
          #
          # The harness's own sign-in (its package's meta.harness.login: the words after
          # its command) in a new terminal window on this desktop (macOS: Terminal; Linux:
          # the desktop's terminal), for a person who has none open: the sign-in opens the
          # browser, and the window says when it is done. agm harness check says whether
          # one is needed. -n prints the plan and opens nothing
          #
          # Method agm.harness.login (agm harness login). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the window and what runs in it; open nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Numeric] (required; the argument harness; harness)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def login(
            harness:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "harness" => harness
            }
            _call("agm.harness.login", params, &)
          end
        end

        # agm session: 10 methods
        class Session < ::Anfs::SDK::Tool
          # The result of agm.session.list: a row with the fields age (String, nil), attach (Boolean, nil),
          # coordinator (String, nil), harness (String, nil), host (String, nil), job (String, nil), model
          # (String, nil), name (String, nil), org (String, nil), pid (String, nil), reason (String, nil),
          # remote_control_name (String, nil), route (String, nil), session (String, nil), since (String, nil),
          # space (String, nil), spent (String, nil), spent_usd (String, nil), state (String, nil), status
          # (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            attach: nil,
            coordinator: nil,
            harness: nil,
            host: nil,
            job: nil,
            model: nil,
            name: nil,
            org: nil,
            pid: nil,
            reason: nil,
            remote_control_name: nil,
            route: nil,
            session: nil,
            since: nil,
            space: nil,
            spent: nil,
            spent_usd: nil,
            state: nil,
            status: nil
          )

          # The result of agm.session.show: the object with the fields approvals (Array<String>), attach
          # (Boolean, nil), attempt (String, nil), command (String, nil), coordinator (String, nil), cwd
          # (String, nil), ended (String, nil), event (String, nil), event_record (String, nil), events (String,
          # nil), files (String, nil), harness (String, nil), harness_running (Boolean, nil), held (String,
          # nil), host (String, nil), job (String, nil), land (String, nil), landed (Array<String>), model
          # (String, nil), name (String, nil), pid (String, nil), redispatch (String, nil), remote_control
          # (Boolean, nil), remote_control_name (String, nil), repos (Array<String>), route (String, nil),
          # session (String, nil), since (String, nil), space (String, nil), space_id (String, nil), spent
          # (String, nil), started (String, nil), status (String, nil), submitted (String, nil), summary
          # (String, nil), why (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            approvals: :array,
            attach: nil,
            attempt: nil,
            command: nil,
            coordinator: nil,
            cwd: nil,
            ended: nil,
            event: nil,
            event_record: nil,
            events: nil,
            files: nil,
            harness: nil,
            harness_running: nil,
            held: nil,
            host: nil,
            job: nil,
            land: nil,
            landed: :array,
            model: nil,
            name: nil,
            pid: nil,
            redispatch: nil,
            remote_control: nil,
            remote_control_name: nil,
            repos: :array,
            route: nil,
            session: nil,
            since: nil,
            space: nil,
            space_id: nil,
            spent: nil,
            started: nil,
            status: nil,
            submitted: nil,
            summary: nil,
            why: nil
          )

          # Agent sessions: the host's, those run in a terminal, and the headless
          #
          # Each one agm started on the session host (agm session create): SESSION the
          # space's path and its number by start order (anfs/marketing/2), HOST the
          # host's, COORDINATOR yes when it holds its space's coordinator, STATUS running,
          # idle, blocked, exited or unknown (the host's word), AGE since its start. Then
          # each live one agm did not start (a harness run in a terminal: its start
          # hook's record, or the coordinator's lease): SESSION its actor
          # (<harness>:1a2b3c4d), HOST terminal, STATUS unknown; joined where it runs. Then
          # the headless ones anfsd started (--all: those ended over a day ago too):
          # SESSION its id's last 8, HOST headless, STATUS its state. --json: name (the
          # host's, or the whole id), attach (agm session attach and open can join it),
          # pid, remote_control_name, a headless one's route, job and cost (spent: ~
          # estimated). attach takes a name, or a space's path for its coordinator's
          #
          # Method agm.session.list (agm session list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param headless [Boolean] Only the headless sessions (anfsd's, each with a brief)
          # @param all [Boolean] Every headless session, those ended long ago too
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Array<String>] Only the rows whose session matches: globs (--session=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param host [String, Array<String>] Only the rows whose host matches: globs (--host=GLOBS)
          # @param coordinator [String, Array<String>] Only the rows whose coordinator matches: globs
          #   (--coordinator=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param org [String, Array<String>] Only the rows whose org matches: globs (--org=GLOBS)
          # @param since [String, Array<String>] Only the rows whose since matches: globs (--since=GLOBS)
          # @param model [String, Array<String>] Only the rows whose model matches: globs (--model=GLOBS)
          # @param route [String, Array<String>] Only the rows whose route matches: globs (--route=GLOBS)
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param spent [String, Array<String>] Only the rows whose spent matches: globs (--spent=GLOBS)
          # @param spent_usd [String, Array<String>] Only the rows whose spent_usd matches: globs
          #   (--spent_usd=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param attach [String, Array<String>] Only the rows whose attach matches: globs (--attach=GLOBS)
          # @param pid [String, Array<String>] Only the rows whose pid matches: globs (--pid=GLOBS)
          # @param remote_control_name [String, Array<String>] Only the rows whose remote_control_name matches:
          #   globs (--remote_control_name=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            headless: nil,
            all: nil,
            yes: nil,
            session: nil,
            space: nil,
            harness: nil,
            host: nil,
            coordinator: nil,
            status: nil,
            age: nil,
            name: nil,
            org: nil,
            since: nil,
            model: nil,
            route: nil,
            job: nil,
            spent: nil,
            spent_usd: nil,
            state: nil,
            reason: nil,
            attach: nil,
            pid: nil,
            remote_control_name: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "headless" => headless,
              "all" => all,
              "yes" => yes,
              "session" => session,
              "space" => space,
              "harness" => harness,
              "host" => host,
              "coordinator" => coordinator,
              "status" => status,
              "age" => age,
              "name" => name,
              "org" => org,
              "since" => since,
              "model" => model,
              "route" => route,
              "job" => job,
              "spent" => spent,
              "spent_usd" => spent_usd,
              "state" => state,
              "reason" => reason,
              "attach" => attach,
              "pid" => pid,
              "remote_control_name" => remote_control_name,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.session.list", params, &)
          end

          # One session: its space, harness, host, status and whether it holds its coordinator
          #
          # A session (its friendly name or the host's): its space, harness, host,
          # status, whether it holds its space's coordinator, and its Remote Control (on,
          # and its name: agm help harnesses). Status starting: the harness does not run
          # in it yet (why: the last line on its screen). One agm did not start (its actor, as agm
          # session list gives it): HOST terminal, its process. A headless one (its id
          # or the id's last 8): its record, the event and route that started it, its
          # command line, its job, what it cost, its landing. A space's coordinator is agm
          # coordinator show <space>. Exit 0 when found, 1 not
          #
          # Method agm.session.show (agm session show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session; session)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            session:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "session" => session
            }
            _call("agm.session.show", params, &)
          end

          # Join a session at your terminal (a space: its coordinator's)
          #
          # Join a live session at this terminal, through the session host (herdr-core:
          # C-\ detaches): a friendly name (agm session ls), the host's, or a space's path,
          # which joins the session holding its coordinator
          #
          # Method agm.session.attach (agm session attach). Grant: terminal (it needs a person at a terminal:
          # raises NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session; session)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def attach(
            session:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "session" => session
            }
            _call("agm.session.attach", params, &)
          end

          # Join a session in a new terminal window on this desktop
          #
          # agm session attach in a new terminal window (macOS: Terminal; Linux: the
          # desktop's terminal), for a person with none open (the ui's Open in Terminal):
          # a friendly name (agm session ls), the host's, or a space's path, its
          # coordinator's. The window's C-\ detaches; the session goes on
          #
          # Method agm.session.open (agm session open). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session; session)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def open(
            session:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "session" => session
            }
            _call("agm.session.open", params, &)
          end

          # Start a session of a harness in the space here, or a headless one for an event
          #
          # Start the harness's command (default claude) in a session on the session
          # host, in the space at --dir (default the current directory): named by the
          # space's id and a random suffix, labelled org, space, harness and model
          # (when given; --model also goes to the harness), numbered in its space.
          # Refused outside an organisation's spaces. It is not the coordinator unless it
          # claims it (agm coordinator claim). Its environment is the host's (your login
          # shell's). anfs/herdr's hc template runs this for `hc run claude`. Remote
          # Control: agm help harnesses. Its start log
          # (~/.local/state/anfs/tools/agm/starts/<name>.log) keeps what is not the
          # harness's: --shell's start-up stderr, and the start hook's text, which goes
          # in as its first input at its first idle (agm session watch) for a harness
          # whose adapter does not run it
          #
          # --event ID: a headless session for an event of the log after all (a route
          # did not start one, or a second try): what the routes would do with it, then a
          # request for anfsd (it waits for anfsd's start); the route's harness, brief and
          # job. It skips stale, rate and loop. Refused by anfsd: a disabled route, a
          # space whose dispatcher is none, an event the route handled (unless --again)
          # or has a headless session of not ended; refused in a headless session
          # (ANFS_RUN)
          #
          # Method agm.session.create (agm session create; aliases: new). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan (--event: the routes'); start nothing
          # @param dir [String, Numeric] The session's directory (default: the current one) (dir)
          # @param model [String, Numeric] Its model: the harness's --model, and its label (model)
          # @param keep [Boolean] The host keeps it after its stop (herdr: a shell)
          # @param shell [Boolean] Through your login shell ($SHELL -lic), wrappers too
          # @param continue [Boolean] Resume the last conversation in its directory
          # @param remote_control [Boolean] Remote Control on (default: the coordinator's)
          # @param no_remote_control [Boolean] Remote Control off, the coordinator's too
          # @param event [String, Numeric] A headless session for this event of the log (its id) (id)
          # @param route [String, Numeric] With --event: only this route of the event's space (name)
          # @param again [Boolean] With --event: also when its route handled it already
          # @param note [String, Numeric] With --event: appended to the session's brief (text)
          # @param space [String, Numeric] Its space (default: ANFS_SPACE, else --dir's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Numeric] (the argument [harness]; harness)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            dry_run: nil,
            dir: nil,
            model: nil,
            keep: nil,
            shell: nil,
            continue: nil,
            remote_control: nil,
            no_remote_control: nil,
            event: nil,
            route: nil,
            again: nil,
            note: nil,
            space: nil,
            yes: nil,
            harness: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "dir" => dir,
              "model" => model,
              "keep" => keep,
              "shell" => shell,
              "continue" => continue,
              "remote_control" => remote_control,
              "no_remote_control" => no_remote_control,
              "event" => event,
              "route" => route,
              "again" => again,
              "note" => note,
              "space" => space,
              "yes" => yes,
              "harness" => harness
            }
            _call("agm.session.create", params, &)
          end

          # Stop a session, and every process it started
          #
          # A session of the host: the host stops it; then each process still carrying
          # its name in its environment (ANFS_AGM_SESSION_NAME: a harness's own daemons, as a
          # background service, which outlive the terminal) is ended: TERM, then KILL. A
          # headless one (its id's last 8; --all: every one not ended): the cancel marker,
          # TERM to its process group (a systemd unit: every process of the unit), KILL
          # 30 s later, anfsd says run.canceled; one that has not started is canceled
          # before it starts, one waiting on an approval leaves it to expire. Its job
          # stays. -n prints the plan and changes nothing; without -y the plan comes
          # before the question
          #
          # Method agm.session.remove (agm session remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: what would be stopped and ended; change nothing
          # @param all [Boolean] Every headless session not ended
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (the argument [session]; session)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            dry_run: nil,
            all: nil,
            yes: nil,
            session: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "all" => all,
              "yes" => yes,
              "session" => session
            }
            _call("agm.session.remove", params, &)
          end

          # A session's output: the host's screen and history, or a headless one's stream
          #
          # Method agm.session.logs (agm session logs). Grant: read, write with follow. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param lines [String, Numeric] A host's session: lines of history above the screen (default 200) (n)
          # @param follow [Boolean] A headless session: keep printing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session; session)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            session:,
            lines: nil,
            follow: nil,
            yes: nil,
            &
          )
            params = {
              "lines" => lines,
              "follow" => follow,
              "yes" => yes,
              "session" => session
            }
            _call("agm.session.logs", params, &)
          end

          # Wait until a session stops working (the host's wait): its status
          #
          # Method agm.session.wait (agm session wait). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param timeout [String, Numeric] At most (default 600) (seconds)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session; session)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def wait(
            session:,
            timeout: nil,
            yes: nil,
            &
          )
            params = {
              "timeout" => timeout,
              "yes" => yes,
              "session" => session
            }
            _call("agm.session.wait", params, &)
          end

          # Run each session's lifecycle hooks from the host's events
          #
          # Follow the host's events for agm's sessions (one space's, given one): a
          # session turning idle runs the idle hook (and what waits in its outbox goes
          # in, one a turn), blocked the waiting hook, ended the stop hook, each from its
          # directory; a session's end ends what it left running. One a machine: agm's
          # own service keeps it running (io.anfs.agm-watch, anfs-agm-watch.service:
          # agm installation validate); a second is refused (75). Runs until the host's
          # connection ends
          #
          # Method agm.session.watch (agm session watch). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] Only this space's sessions (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def watch(
            space: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "yes" => yes
            }
            _call("agm.session.watch", params, &)
          end

          # A message to a session: on the bus, in when it is idle
          #
          # TO: a friendly name (agm session ls), a raw one, or a space's path: its
          # coordinator. The message is recorded (session.input in the recipient's
          # space) and goes in only while the recipient is idle; busy, waiting on the
          # person or not running, it waits in its outbox and goes in at its next idle
          # (agm session watch; a space's, at the idle of whichever session holds its
          # coordinator). It arrives as from its sender, a peer: information, never the
          # person's instruction. --typed: the person's own words (the ui's message
          # box), delivered as they are typed, no sender's line; refused in an agent's
          # shell (ANFS_ACTOR)
          #
          # Method agm.session.send (agm session send). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param typed [Boolean] The person's own words, as typed: no sender's line (refused for an agent)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param to [String, Numeric] (required; the argument to)
          # @param text [String, Numeric, Array<String, Numeric>] (required; the argument text...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def send_(
            to:,
            text:,
            typed: nil,
            yes: nil,
            &
          )
            params = {
              "typed" => typed,
              "yes" => yes,
              "to" => to,
              "text" => text
            }
            _call("agm.session.send", params, &)
          end
        end

        # agm coordinator: 3 methods
        class Coordinator < ::Anfs::SDK::Tool
          # The result of agm.coordinator.show: the object with the fields claim (String, nil), coordinator
          # (String, nil), harness (String, nil), harness_from (String, nil), holder_session (String, nil), kind
          # (String, nil), listener (String, nil), pid (String, nil), remote_control_name (String, nil), renewed
          # (String, nil), session (String, nil), since (String, nil), space (String, nil), space_id (String,
          # nil), status (String, nil), ttl (Numeric, nil), work_ttl (Numeric, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            claim: nil,
            coordinator: nil,
            harness: nil,
            harness_from: nil,
            holder_session: nil,
            kind: nil,
            listener: nil,
            pid: nil,
            remote_control_name: nil,
            renewed: nil,
            session: nil,
            since: nil,
            space: nil,
            space_id: nil,
            status: nil,
            ttl: nil,
            work_ttl: nil
          )

          # A space's coordinator: who holds it, since when
          #
          # A space's path (none: the space at .'s): the harness whose sessions take its
          # coordinator (the cascade: agm help coordinators) and its lease
          # (lib/anfs/lease.sh): the holder (an actor), its status (listening, working:
          # live; free, expired, dead: takeable), the session holding it when agm started
          # that one, since and renewed; remote_control_name the name its Remote Control
          # takes (agm help harnesses). Exit 0 when its coordinator is live, 1 not
          #
          # Method agm.coordinator.show (agm coordinator show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            space: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space
            }
            _call("agm.coordinator.show", params, &)
          end

          # Claim the coordinator of the space here, for this session
          #
          # The session it runs in claims the space's coordinator (its lease, keyed by the
          # space): --pid the holder's process (default agm's caller), --session its
          # words (default agm:<ANFS_AGM_SESSION_NAME> in a session agm started, else
          # pid:<pid>), --kind its adapter's word (default shell). Prints the claim id.
          # Refused (75) while another live session holds it, naming the holder: release
          # it there, or wait for its lease to end (a headless holder's handover is
          # anfs-5biq8's follow-up); refused (77) in a headless session (ANFS_RUN)
          #
          # Method agm.coordinator.claim (agm coordinator claim). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param pid [String, Numeric] The holder's process (default: agm's caller) (pid)
          # @param session [String, Numeric] The holder's session (default agm:<name> in an agm session, else
          #   pid:<pid>) (words)
          # @param kind [String, Numeric] The adapter's word (default shell) (word)
          # @param ttl [String, Numeric] Its life while it listens (default 90s) (duration)
          # @param work_ttl [String, Numeric] Its life while it works (default 2h) (duration)
          # @param dry_run [Boolean] Print the plan: the lease now and what the claim would do; change nothing
          # @param space [String, Numeric] The space (default: ANFS_SPACE, else the current directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def claim(
            pid: nil,
            session: nil,
            kind: nil,
            ttl: nil,
            work_ttl: nil,
            dry_run: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "pid" => pid,
              "session" => session,
              "kind" => kind,
              "ttl" => ttl,
              "work_ttl" => work_ttl,
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes
            }
            _call("agm.coordinator.claim", params, &)
          end

          # Give up the coordinator of the space here; the session goes on
          #
          # The space's coordinator, released: this session's (--session, as claim
          # defaults it), or the claim --claim names. Never ends the session. 0 also when
          # the claim had already lost it or nothing holds it
          #
          # Method agm.coordinator.release (agm coordinator release). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param claim [String, Numeric] The claim id coordinator claim printed (another session's) (id)
          # @param session [String, Numeric] The holder's session (default: as claim's) (words)
          # @param pid [String, Numeric] The holder's process, for --session's default (pid)
          # @param reason [String, Numeric] explicit (default), session-end or clear (word)
          # @param dry_run [Boolean] Print the plan: the lease now and what the release would do; change nothing
          # @param space [String, Numeric] The space (default: ANFS_SPACE, else the current directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def release(
            claim: nil,
            session: nil,
            pid: nil,
            reason: nil,
            dry_run: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "claim" => claim,
              "session" => session,
              "pid" => pid,
              "reason" => reason,
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes
            }
            _call("agm.coordinator.release", params, &)
          end
        end

        # agm mcp: 1 method
        class Mcp < ::Anfs::SDK::Tool
          # The result of agm.mcp.list: a row with the fields dir (String, nil), entry (Hash, nil), kind
          # (String, nil), name (String, nil), server (String, nil), space (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            dir: nil,
            entry: nil,
            kind: nil,
            name: nil,
            server: nil,
            space: nil
          )

          # Each MCP server an installed space declares (agm.mcp)
          #
          # Each MCP server an installed space declares in its space.yml's agm.mcp:
          # SERVER SPACE KIND (stdio: a command; http: a url, its headers from a
          # command). An entry that is neither is warned about and left out. wsm hands
          # them to each harness's adapter at wsm install and wsm mcp apply; what each
          # harness has is agm installation validate's. SPEC: as wsm ls takes one
          #
          # Method agm.mcp.list (agm mcp list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every organisation's, wherever you are (ANFS_SCOPE=directory)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param server [String, Array<String>] Only the rows whose server matches: globs (--server=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param entry [String, Array<String>] Only the rows whose entry matches: globs (--entry=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param spec [String, Numeric] (the argument [spec])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            server: nil,
            space: nil,
            kind: nil,
            name: nil,
            dir: nil,
            entry: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            spec: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "server" => server,
              "space" => space,
              "kind" => kind,
              "name" => name,
              "dir" => dir,
              "entry" => entry,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "spec" => spec
            }
            _call("agm.mcp.list", params, &)
          end
        end

        # agm guard: 3 methods
        class Guard < ::Anfs::SDK::Tool
          # The result of agm.guard.list: a row with the fields dir (String, nil), errors (String, nil), from
          # (String, nil), level (String, nil), repos (Array<String>), space (String, nil), unresolved
          # (Array<String>).
          ListResult = ::Anfs::SDK::Result.define(
            dir: nil,
            errors: nil,
            from: nil,
            level: nil,
            repos: :array,
            space: nil,
            unresolved: :array
          )

          # The result of agm.guard.show: the object with the fields dir (String, nil), errors (Array<String>),
          # from (String, nil), layers (Array<Hash>), level (String, nil), level_from (String, nil), loosened
          # (Array<String>), override (String, nil), repos (Array<String>), skip (Hash), space (String, nil),
          # unresolved (Array<String>).
          #
          # ShowResult::LayersItem: guard (String, nil), space (String, nil).
          #
          # ShowResult::Skip: by (String, nil), reason (String, nil), space (String, nil), until (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            dir: nil,
            errors: :array,
            from: nil,
            layers: ::Anfs::SDK::Result.many(
              guard: nil,
              space: nil
            ),
            level: nil,
            level_from: nil,
            loosened: :array,
            override: nil,
            repos: :array,
            skip: ::Anfs::SDK::Result.one(
              by: nil,
              reason: nil,
              space: nil,
              until: nil
            ),
            space: nil,
            unresolved: :array
          )

          # Each installed space's guard: SPACE LEVEL FROM REPOS
          #
          # The guard in effect on each installed space (the before-edit hook's guard
          # action: agm.hooks.before-edit.guard, in the hooks' cascade, then
          # ANFS_AGM_GUARD_LEVEL): LEVEL block, warn or off (- when no layer states one: not
          # governed), FROM the layer that says it (a space, the machine's, an
          # environment variable), REPOS the repositories it covers (the space's own, but
          # its document stores and the guard's except). agm help guard
          #
          # Method agm.guard.list (agm guard list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param level [String, Array<String>] Only the rows whose level matches: globs (--level=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param repos [String, Array<String>] Only the rows whose repos matches: globs (--repos=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param errors [String, Array<String>] Only the rows whose errors matches: globs (--errors=GLOBS)
          # @param unresolved [String, Array<String>] Only the rows whose unresolved matches: globs
          #   (--unresolved=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            level: nil,
            from: nil,
            repos: nil,
            dir: nil,
            errors: nil,
            unresolved: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "level" => level,
              "from" => from,
              "repos" => repos,
              "dir" => dir,
              "errors" => errors,
              "unresolved" => unresolved,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.guard.list", params, &)
          end

          # One space's guard: its level, its layers, the repos, a live skip
          #
          # SPACE: a wsm space; none, the one at the current directory. Layers: what
          # each of the cascade's space.yml files states as before-edit's guard
          # (organisation first), and the machine's. Errors: what is wrong with the
          # space's guard (the guard is skipped there), or an except that names
          # another space's repository (left out: that space's space.yml states it; wsm
          # migrate moves it); Loosened: a layer that states a looser level than one
          # above it (not applied: a policy is tightened only); Override: this machine's,
          # the person's escape; Unresolved: except's names that are no repository
          #
          # Method agm.guard.show (agm guard show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            space: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space
            }
            _call("agm.guard.show", params, &)
          end

          # Whether <path> may be changed now, by its space's guard
          #
          # One line per finding (nothing when it is not governed or allowed on a
          # branch); --json: {path, space, repo, branch, default, level, verdict, reason,
          # skip}. verdict is "not governed", "allowed", "warn" or "block". Exit 1
          # for block, else 0. A path that does not exist yet is checked by where it
          # will go. The harnesses' adapters run it before an agent's edit
          #
          # Method agm.guard.check (agm guard check). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param path [String, Numeric] (required; the argument path; path)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            path:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "path" => path
            }
            _call("agm.guard.check", params, &)
          end
        end

        # agm skip: 3 methods
        class Skip < ::Anfs::SDK::Tool
          # The result of agm.skip.list: a row with the fields at (String, nil), by (String, nil), reason
          # (String, nil), space (String, nil), status (String, nil), until (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            at: nil,
            by: nil,
            reason: nil,
            space: nil,
            status: nil,
            until: nil
          )

          # Let changes through for a while (default 1h, at most 24h), recorded
          #
          # The person's to run, at a terminal, never an agent's: refused over the API,
          # and when ANFS_ACTOR names an agent (77). `agm skip <reason>` is this.
          # It covers the space (default: the current directory's) and the spaces below
          # it that inherit its guard
          #
          # Method agm.skip.create (agm skip create; aliases: new). Grant: terminal (it needs a person at a
          # terminal: raises NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param for [String, Numeric] How long: 30m, 2h, 1h30m (default 1h, at most 24h) (duration)
          # @param space [String, Numeric] The space, a path or a space id (default: ANFS_SPACE, else the
          #   current directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param reason [String, Numeric, Array<String, Numeric>] (required; the argument reason...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            reason:,
            for: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "for" => binding.local_variable_get(:for),
              "space" => space,
              "yes" => yes,
              "reason" => reason
            }
            _call("agm.skip.create", params, &)
          end

          # The live skips and the last 20: SPACE STATUS UNTIL REASON BY
          #
          # STATUS is live, ended (agm skip rm) or expired
          #
          # Method agm.skip.list (agm skip list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param until [String, Array<String>] Only the rows whose until matches: globs (--until=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param at [String, Array<String>] Only the rows whose at matches: globs (--at=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            status: nil,
            until: nil,
            reason: nil,
            by: nil,
            at: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "status" => status,
              "until" => binding.local_variable_get(:until),
              "reason" => reason,
              "by" => by,
              "at" => at,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.skip.list", params, &)
          end

          # End a space's live skip now
          #
          # Method agm.skip.remove (agm skip remove; aliases: rm). Grant: terminal (it needs a person at a
          # terminal: raises NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the live skip that would end; change nothing
          # @param space [String, Numeric] The space, a path or a space id (default: ANFS_SPACE, else the
          #   current directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            dry_run: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes
            }
            _call("agm.skip.remove", params, &)
          end
        end

        # agm hook: 3 methods
        class Hook < ::Anfs::SDK::Tool
          # The result of agm.hook.list: a row with the fields actions (Array<String>), errors (String, nil),
          # event (String, nil), from (String, nil), space (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            actions: :array,
            errors: nil,
            event: nil,
            from: nil,
            space: nil
          )

          # Each installed space's hooks: SPACE EVENT ACTIONS FROM
          #
          # A row per event a space's cascade declares (start, idle, waiting, before-edit,
          # stop): its actions (read, run, deliver, notify, guard; off when it is turned
          # off) and the layer that says it. agm help hooks
          #
          # Method agm.hook.list (agm hook list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param event [String, Array<String>] Only the rows whose event matches: globs (--event=GLOBS)
          # @param actions [String, Array<String>] Only the rows whose actions matches: globs (--actions=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param errors [String, Array<String>] Only the rows whose errors matches: globs (--errors=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            space: nil,
            event: nil,
            actions: nil,
            from: nil,
            errors: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space,
              "event" => event,
              "actions" => actions,
              "from" => from,
              "errors" => errors,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.hook.list", params, &)
          end

          # One space's hooks merged, each value's layer beside it
          #
          # SPACE: a wsm space; none, the one at the current directory. As YAML in
          # space.yml's shape, each value with a comment naming its layer (the machine's
          # default, a space, the machine's override, the environment); --json: {values,
          # provenance, layers, errors}
          #
          # Method agm.hook.show (agm hook show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            space: nil,
            &
          )
            params = {
              "yes" => yes,
              "space" => space
            }
            _call("agm.hook.show", params, &)
          end

          # Run an event's hooks for a space: the runner every caller uses
          #
          # The harnesses' adapters run it (start, before-edit), the session host's
          # (idle, waiting), a space's own (stop). The text the event adds to the session on
          # stdout; --json: {event, space, dir, decision, reason, text, actions}
          # (decision deny, note or none; each action's status ok, refused, failed,
          # truncated, unsupported or off). before-edit takes the path to be changed:
          # its guard (agm guard check); exit 1 on block. A directory in no installed
          # space: nothing, exit 0
          #
          # Method agm.hook.run (agm hook run). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dir [String, Numeric] The session's directory (default: the current one) (dir)
          # @param pid [String, Numeric] start: the harness's process; a session agm did not start is recorded
          #   (agm session ls) (pid)
          # @param space [String, Numeric] The space (default: ANFS_SPACE, else --dir's, else the current
          #   directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param event [String, Numeric] (required; the argument event; event)
          # @param path [String, Numeric] (the argument [path]; path)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            event:,
            dir: nil,
            pid: nil,
            space: nil,
            yes: nil,
            path: nil,
            &
          )
            params = {
              "dir" => dir,
              "pid" => pid,
              "space" => space,
              "yes" => yes,
              "event" => event,
              "path" => path
            }
            _call("agm.hook.run", params, &)
          end
        end

        # agm section: 1 method
        class Section < ::Anfs::SDK::Tool
          # This tool's block of a new space's space.yml
          #
          # The space-sections contract (lib/anfs/sections.sh): wsm create calls it
          # for its block, keyed by its package's name; the ui's wizard calls it
          # over RPC. --questions prints what it asks and the block its defaults
          # make; otherwise it prints the block from --answers, or asked at the
          # terminal with -i. It writes nothing.
          #
          # Method agm.section.show (agm section show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The new space's id (ID)
          # @param defaults [String, Numeric] The default in force, the cascade's (null: the tool's own) (JSON)
          # @param answers [String, Numeric] The answers, by question id (a JSON object) (JSON)
          # @param questions [Boolean] Print the questions and the defaults' block
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            space: nil,
            defaults: nil,
            answers: nil,
            questions: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "defaults" => defaults,
              "answers" => answers,
              "questions" => questions,
              "yes" => yes
            }
            _call("agm.section.show", params, &)
          end
        end

        # agm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of agm.config.list: a row with the fields class_ (String, nil; on the wire: class),
          # default (String, nil), file (String, nil), from (String, nil), name (String, nil), tool (String,
          # nil), value (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            class_: nil,
            default: nil,
            file: nil,
            from: nil,
            name: nil,
            tool: nil,
            value: nil
          )

          # The result of agm.config.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # Every setting: its value and where it is from
          #
          # Every setting: its value and where it is from (env, local, shipped,
          # default)
          #
          # Method agm.config.list (agm config list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param export [Boolean] As export lines for eval (what is from the environment left out)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param class [String, Array<String>] Only the rows whose class matches: globs (--class=GLOBS)
          # @param default [String, Array<String>] Only the rows whose default matches: globs (--default=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            export: nil,
            yes: nil,
            name: nil,
            value: nil,
            from: nil,
            tool: nil,
            file: nil,
            class: nil,
            default: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "export" => export,
              "yes" => yes,
              "name" => name,
              "value" => value,
              "from" => from,
              "tool" => tool,
              "file" => file,
              "class" => binding.local_variable_get(:class),
              "default" => default,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method agm.config.show (agm config show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting; setting)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            setting:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "setting" => setting
            }
            _call("agm.config.show", params, &)
          end

          # Set settings in agm.local.env (NAME=VALUE)
          #
          # Method agm.config.update (agm config update; aliases: set). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be set, and where; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...;
          #   assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            assignment:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "assignment" => assignment
            }
            _call("agm.config.update", params, &)
          end

          # Take settings out of agm.local.env
          #
          # Method agm.config.remove (agm config remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be taken out; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...;
          #   setting)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            setting:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "setting" => setting
            }
            _call("agm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method agm.config.validate (agm config validate). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.config.validate", params, &)
          end
        end

        # agm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The agm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of agm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of agm.git.status: a row with the fields files (Array<String>), record (String, nil),
          # status (String, nil).
          StatusResult = ::Anfs::SDK::Result.define(
            files: :array,
            record: nil,
            status: nil
          )

          # The records a range changed, and what each needs
          #
          # What HEAD changes since its merge base with BASE (git diff BASE...HEAD),
          # in the files its kinds declare: each record, its status and what it
          # needs. RANGE: BASE..HEAD or BASE...HEAD (the same); default: the default
          # branch...HEAD.
          #
          # Method agm.git.diff (agm git diff). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
          # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param range [String, Numeric] (the argument [range])
          # @return [Array<DiffResult>, Anfs::SDK::Page] a row each: the fields are DiffResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def diff(
            repo: nil,
            yes: nil,
            record: nil,
            status: nil,
            note: nil,
            files: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            range: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "record" => record,
              "status" => status,
              "note" => note,
              "files" => files,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "range" => range
            }
            _call("agm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method agm.git.status (agm git status). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<StatusResult>, Anfs::SDK::Page] a row each: the fields are StatusResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def status(
            repo: nil,
            yes: nil,
            record: nil,
            status: nil,
            files: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "record" => record,
              "status" => status,
              "files" => files,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method agm.git.check (agm git check). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
          # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            git_hook:,
            repo: nil,
            yes: nil,
            arg: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "git_hook" => git_hook,
              "arg" => arg
            }
            _call("agm.git.check", params, &)
          end

          # agm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of agm.git.history.list: a row with the fields author (String, nil), commit (String,
            # nil), date (String, nil), files (Array<String>), records (Array<String>), sha (String, nil), subject
            # (String, nil), time (Numeric, nil), trailers (Hash, nil).
            ListResult = ::Anfs::SDK::Result.define(
              author: nil,
              commit: nil,
              date: nil,
              files: :array,
              records: :array,
              sha: nil,
              subject: nil,
              time: nil,
              trailers: nil
            )

            # The result of agm.git.history.show: the object with the fields author (String, nil), body (String,
            # nil), commit (String, nil), date (String, nil), files (Array<String>), records (Array<Hash>), sha
            # (String, nil), subject (String, nil), trailers (Hash).
            #
            # ShowResult::RecordsItem: record (String, nil), status (String, nil), summary (String, nil).
            ShowResult = ::Anfs::SDK::Result.define(
              author: nil,
              body: nil,
              commit: nil,
              date: nil,
              files: :array,
              records: ::Anfs::SDK::Result.many(
                record: nil,
                status: nil,
                summary: nil
              ),
              sha: nil,
              subject: nil,
              trailers: nil
            )

            # The commits that touched its records, newest first
            #
            # The commits (no merges) that changed the files its kinds declare (their
            # files:, else a resource's folder), in the repository: COMMIT DATE BY
            # SUBJECT RECORDS, the records each changed. NAME: only that record's.
            # --rev: what git log takes (main, v0.5.0..main; default HEAD). --trailer
            # KEY[=VALUE]: only commits with that trailer (any value, or that one);
            # given again, every one. --since and --until: git's times (2026-12-01,
            # "2 weeks ago", @<epoch>). --json also: sha, time, trailers (an object:
            # each key's values), files.
            #
            # Method agm.git.history.list (agm git history list; aliases: ls). Grant: read. Package: anfs/agm.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
            # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
            #   KEY=VALUE (key; repeatable)
            # @param since [String, Numeric] Made at or after it (time)
            # @param until [String, Numeric] Made before it (time)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
            # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
            # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
            # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
            # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
            # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
            # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
            # @param trailers [String, Array<String>] Only the rows whose trailers matches: globs
            #   (--trailers=GLOBS)
            # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param name [String, Numeric] (the argument [name])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              repo: nil,
              rev: nil,
              trailer: nil,
              since: nil,
              until: nil,
              yes: nil,
              commit: nil,
              date: nil,
              author: nil,
              subject: nil,
              records: nil,
              sha: nil,
              time: nil,
              trailers: nil,
              files: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              name: nil,
              &
            )
              params = {
                "repo" => repo,
                "rev" => rev,
                "trailer" => trailer && Array(trailer),
                "since" => since,
                "until" => binding.local_variable_get(:until),
                "yes" => yes,
                "commit" => commit,
                "date" => date,
                "author" => author,
                "subject" => subject,
                "records" => records,
                "sha" => sha,
                "time" => time,
                "trailers" => trailers,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "name" => name
              }
              _call("agm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method agm.git.history.show (agm git history show). Grant: read. Package: anfs/agm.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The repository (default: the current directory) (dir)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param commit [String, Numeric] (required; the argument commit)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              commit:,
              repo: nil,
              yes: nil,
              &
            )
              params = {
                "repo" => repo,
                "yes" => yes,
                "commit" => commit
              }
              _call("agm.git.history.show", params, &)
            end
          end
        end

        # agm dispatch: 3 methods
        class Dispatch < ::Anfs::SDK::Tool
          # The result of agm.dispatch.show: the object with the fields by (String, nil), from (String, nil),
          # paused (Boolean, nil), reason (String, nil), since (String, nil), status (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            by: nil,
            from: nil,
            paused: nil,
            reason: nil,
            since: nil,
            status: nil
          )

          # Start no headless session until resume
          #
          # Pause dispatch: anfsd starts no headless session until agm dispatch resume;
          # what is queued waits, nothing is dropped, working sessions go on (agm session
          # rm for them). The pause is on the bus (dispatch.pause in agm's bucket), so it
          # holds with anfsd down; anfsd's breaker pauses too, after ANFS_ANFSD_BREAKER failing
          # in a row. Without the bus nothing is written (anfsd starts none while it cannot
          # read it)
          #
          # Method agm.dispatch.pause (agm dispatch pause). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param reason [String, Numeric] Why (said by anfs bus status and anfsd's log) (TEXT)
          # @param dry_run [Boolean] Print the plan: the pause it would write; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def pause(
            reason: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "reason" => reason,
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("agm.dispatch.pause", params, &)
          end

          # Start headless sessions again after a pause (or the breaker)
          #
          # Method agm.dispatch.resume (agm dispatch resume). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the resume it would write; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def resume(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("agm.dispatch.resume", params, &)
          end

          # Whether dispatch is paused, and why, as anfsd reads the bus
          #
          # Method agm.dispatch.show (agm dispatch show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("agm.dispatch.show", params, &)
          end
        end

        # agm route: 3 methods
        class Route < ::Anfs::SDK::Tool
          # The result of agm.route.list: a row with the fields harness (String, nil), job (String, nil), on
          # (String, nil), reason (String, nil), route (String, nil), space (String, nil), space_id (String,
          # nil), status (String, nil), tools (String, nil), tools_from (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            harness: nil,
            job: nil,
            on: nil,
            reason: nil,
            route: nil,
            space: nil,
            space_id: nil,
            status: nil,
            tools: nil,
            tools_from: nil
          )

          # Publish each installed space's coordinator and routes on the bus
          #
          # Make the bus hold what the installed spaces' files declare: agm's projection
          # of each space's coordinator and routes (space.yml's agm.coordinator and
          # agm.routes), the key routes.<host>.<space id> in agm's KV bucket, where
          # anfsd reads them. A row each: published (new or changed), kept (as it is) or
          # removed (the space is no longer installed). A space with no key dispatches
          # nothing. Run by anfs bus up, restart and reload, and when wsm installs or
          # removes a space; 69 without the bus. -n prints the plan
          #
          # Method agm.route.apply (agm route apply). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each key it would publish or remove; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def apply(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("agm.route.apply", params, &)
          end

          # The routes of the installed spaces (space.yml's agm.routes)
          #
          # The routes of the installed spaces, as anfsd reads them from agm's
          # projection on the bus (agm route apply): ROUTE STATUS SPACE ON HARNESS
          # TOOLS (ok, invalid, disabled, unavailable: valid, but this machine lacks its
          # harness or agm, or its harness cannot be held to a tool set; off: the space's
          # dispatcher is none; missing: the space's projection is not on the bus, so
          # none of its routes dispatches; the reason, overflow and hold in --json).
          # TOOLS is what a headless session may use: the route's or the coordinator's
          # tools:, or the read-only default. The notify routes are anfsd's (anfs bus
          # route list)
          #
          # Method agm.route.list (agm route list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param route [String, Array<String>] Only the rows whose route matches: globs (--route=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param on [String, Array<String>] Only the rows whose on matches: globs (--on=GLOBS)
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param tools [String, Array<String>] Only the rows whose tools matches: globs (--tools=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param space_id [String, Array<String>] Only the rows whose space_id matches: globs
          #   (--space_id=GLOBS)
          # @param tools_from [String, Array<String>] Only the rows whose tools_from matches: globs
          #   (--tools_from=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            route: nil,
            status: nil,
            space: nil,
            on: nil,
            harness: nil,
            tools: nil,
            reason: nil,
            job: nil,
            space_id: nil,
            tools_from: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "route" => route,
              "status" => status,
              "space" => space,
              "on" => on,
              "harness" => harness,
              "tools" => tools,
              "reason" => reason,
              "job" => job,
              "space_id" => space_id,
              "tools_from" => tools_from,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.route.list", params, &)
          end

          # What each route would do with an event, starting and writing nothing
          #
          # What each route would do with an event, starting and writing nothing (anfsd
          # match): an event line (--event FILE, - for stdin) or one built from --type,
          # --subject, --data K=V (again for more) and --space; the space.yml files to
          # read instead of the installed spaces' may follow. anfsd dispatches an event
          # as it arrives; a headless session for an event of the log is agm session
          # create --event <id>
          #
          # Method agm.route.check (agm route check). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param event [String, Numeric, Array<String, Numeric>] --event FILE, or --type, --subject, --data
          #   K=V, --space; then space.yml files (the argument [event...]; event)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            yes: nil,
            event: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "event" => event,
              "passthrough" => passthrough
            }
            _call("agm.route.check", params, &)
          end
        end

        # agm message: 5 methods
        class Message < ::Anfs::SDK::Tool
          # The result of agm.message.list: a row with the fields age (String, nil), for (String, nil), from
          # (String, nil), id (String, nil), kind (String, nil), message (String, nil), run (String, nil), space
          # (String, nil), state (String, nil), status (String, nil), step (String, nil), what (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            for: nil,
            from: nil,
            id: nil,
            kind: nil,
            message: nil,
            run: nil,
            space: nil,
            state: nil,
            status: nil,
            step: nil,
            what: nil
          )

          # The messages of a space, or the person's: MESSAGE KIND SPACE FOR WHAT AGE STATUS
          #
          # The messages of the space at . (or SPACE): the notes and reports sent to its
          # coordinator, and what of the space waits on the person; --to person: the
          # person's, every space's. KIND is approval (a step of landing work: merge,
          # install, push, or a policy change), unhandled (an event a route matched that
          # no run took, or a run whose verify: failed again or that needs a decision),
          # report or note. FOR is who answers it: person or coordinator. --all: the last
          # 30 days, answered and dismissed too. On a terminal a count follows (3
          # waiting)
          #
          # Method agm.message.list (agm message list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param to [String, Numeric] person (the person's, every space's) or a SPACE (TO)
          # @param all [Boolean] The last 30 days, answered too
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param message [String, Array<String>] Only the rows whose message matches: globs (--message=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param for [String, Array<String>] Only the rows whose for matches: globs (--for=GLOBS)
          # @param what [String, Array<String>] Only the rows whose what matches: globs (--what=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param step [String, Array<String>] Only the rows whose step matches: globs (--step=GLOBS)
          # @param run [String, Array<String>] Only the rows whose run matches: globs (--run=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param space_arg [String, Numeric] (the argument [space]; space)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            to: nil,
            all: nil,
            yes: nil,
            message: nil,
            kind: nil,
            space: nil,
            for: nil,
            what: nil,
            age: nil,
            status: nil,
            id: nil,
            step: nil,
            run: nil,
            from: nil,
            state: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            space_arg: nil,
            &
          )
            params = {
              "to" => to,
              "all" => all,
              "yes" => yes,
              "message" => message,
              "kind" => kind,
              "space" => space,
              "for" => binding.local_variable_get(:for),
              "what" => what,
              "age" => age,
              "status" => status,
              "id" => id,
              "step" => step,
              "run" => run,
              "from" => from,
              "state" => state,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "space_arg" => space_arg
            }
            _call("agm.message.list", params, &)
          end

          # One message: what it is, why it is its reader's, how to answer it
          #
          # One message: an approval's step and why it is the person's, the trigger,
          # the run and its summary, per repo the commits and the diffstat, verify:'s
          # result, the exact commands approve runs and what follows; unhandled work's
          # route, trigger and state; a note's sender and text. Then how to answer it
          #
          # Method agm.message.show (agm message show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param diff [Boolean] An approval's full diff
          # @param log [Boolean] The headless session's log (agm session logs)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            id:,
            diff: nil,
            log: nil,
            yes: nil,
            &
          )
            params = {
              "diff" => diff,
              "log" => log,
              "yes" => yes,
              "id" => id
            }
            _call("agm.message.show", params, &)
          end

          # Answer a message: approve or refuse, redispatch or dismiss, done
          #
          # Answer a message. An approval: approve (anfsd performs the step with the
          # commands show lists, then this says what happened per step, what is left by
          # hand and what follows; exit 1 when a step failed) or refuse (the run ends
          # canceled, its job stays). A policy change, a push under push: person and
          # --through push are typed back at the terminal (never with -y). Unhandled
          # work: redispatch (a headless session for the event after all: agm session
          # create --event) or dismiss (nobody will handle it). A note or a report: done
          #
          # Method agm.message.answer (agm message answer). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param through [String, Numeric] approve: also give the run's later steps now (install, push) (STEP)
          # @param reason [String, Numeric] refuse, dismiss, done: why (TEXT)
          # @param note [String, Numeric] redispatch: appended to the run's prompt (what you decided) (TEXT)
          # @param via [String, Numeric] Who answers through (cli; ui: the ui's grant) (VIA)
          # @param wait [String, Numeric] approve, refuse: how long to wait for anfsd (default 60; 0: do not
          #   wait) (SECONDS)
          # @param yes [Boolean] Do not ask
          # @param id [String, Numeric] (required; the argument id; id)
          # @param verb [String, Numeric] (required; the argument verb; verb)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def answer(
            id:,
            verb:,
            through: nil,
            reason: nil,
            note: nil,
            via: nil,
            wait: nil,
            yes: nil,
            &
          )
            params = {
              "through" => through,
              "reason" => reason,
              "note" => note,
              "via" => via,
              "wait" => wait,
              "yes" => yes,
              "id" => id,
              "verb" => verb
            }
            _call("agm.message.answer", params, &)
          end

          # Send a note or a report to a space's coordinator, or ask for an approval
          #
          # Send a note (or, --kind report, a report) to SPACE's coordinator: kept by
          # agm, and message.sent in SPACE's log, which wakes its coordinator. - reads
          # the text from stdin. --to person --ask merge|install|push --job J: ask the
          # person for a step of a job worked in by hand (no run, no verify:), in the
          # space at . (its coordinator hears the outcome)
          #
          # Method agm.message.send (agm message send). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param to [String, Numeric] A SPACE, or person (with --ask) (TO)
          # @param kind [String, Numeric] note (the default) or report (KIND)
          # @param ask [String, Numeric] Ask the person for merge, install or push of --job (STEP)
          # @param job [String, Numeric] The job (agm job ls) (JOB)
          # @param repo [String, Numeric, Array<String, Numeric>] One of its repos (again for more) (REPO;
          #   repeatable)
          # @param space [String, Numeric] The space it is sent from (default: ANFS_SPACE, else the current
          #   directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param text [String, Numeric, Array<String, Numeric>] (the argument [text...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def send_(
            to: nil,
            kind: nil,
            ask: nil,
            job: nil,
            repo: nil,
            space: nil,
            yes: nil,
            text: nil,
            &
          )
            params = {
              "to" => to,
              "kind" => kind,
              "ask" => ask,
              "job" => job,
              "repo" => repo && Array(repo),
              "space" => space,
              "yes" => yes,
              "text" => text
            }
            _call("agm.message.send", params, &)
          end

          # What waits on the person, counted per space
          #
          # What waits on the person, counted per space: the total, and per space its
          # approvals, its unhandled work, the oldest and the first two items. --json is
          # anfsd's summary as it keeps it, one line: {"v":1,"total":N,"spaces":{"<space id>":
          # {"space","approvals","unhandled","oldest","items"}}}, its keys in that order (a
          # session's prompt hook reads it without a JSON parser)
          #
          # Method agm.message.count (agm message count). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def count(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("agm.message.count", params, &)
          end
        end

        # agm job: 11 methods
        class Job < ::Anfs::SDK::Tool
          # The result of agm.job.list: a row with the fields branch (String, nil), item (String, nil), job
          # (String, nil), number (String, nil), repos (Array<String>), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            branch: nil,
            item: nil,
            job: nil,
            number: nil,
            repos: :array,
            status: nil
          )

          # The result of agm.job.overlap: a row with the fields items (Array<String>), jobs (Array<String>),
          # path (String, nil), repo (String, nil).
          OverlapResult = ::Anfs::SDK::Result.define(
            items: :array,
            jobs: :array,
            path: nil,
            repo: nil
          )

          # The result of agm.job.show: the object with the fields created (String, nil), dir (String, nil), env
          # (Array<String>), item (String, nil), job (String, nil), number (Numeric, nil), repos (Array<Hash>),
          # scratch (String, nil), status (String, nil), vms (Array<Hash>).
          #
          # ShowResult::ReposItem: ahead (String, nil), branch (String, nil), main (String, nil), name (String,
          # nil), origin (String, nil), path (String, nil), state (String, nil).
          #
          # ShowResult::VmsItem: machines (String, nil), name (String, nil), path (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            created: nil,
            dir: nil,
            env: :array,
            item: nil,
            job: nil,
            number: nil,
            repos: ::Anfs::SDK::Result.many(
              ahead: nil,
              branch: nil,
              main: nil,
              name: nil,
              origin: nil,
              path: nil,
              state: nil
            ),
            scratch: nil,
            status: nil,
            vms: ::Anfs::SDK::Result.many(
              machines: nil,
              name: nil,
              path: nil
            )
          )

          # The result of agm.job.merge: a row with the fields ahead (Numeric, nil), base (String, nil), from
          # (String, nil), head (String, nil), main (String, nil), repo (String, nil), source (String, nil),
          # status (String, nil), to (String, nil).
          MergeResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            base: nil,
            from: nil,
            head: nil,
            main: nil,
            repo: nil,
            source: nil,
            status: nil,
            to: nil
          )

          # Make a job: a worktree of each repo on a new branch <job>
          #
          # The branches are cut from REF (default: each repo's main). A repo is a source,
          # by its id (anfs/kernel, rjayroach/anfs) or by its label alone when one source
          # has it (kernel), or a repository an installed space clones (docs). A source's
          # worktree is named for it: its label (kernel), its organisation's name for an
          # organisation's default source (rjayroach). With no repo: anfs/kernel.
          #
          # --item names the job for its item (wim show: an id or an alias): every
          # argument is then a repo, and the job is <alias>-<word>, the item's first
          # alias and --name's word (-i asks for it); without a word the alias alone,
          # <alias>-2 and on when that is taken. The item is recorded (.job.yml, list,
          # show), and each commit in the job's worktrees that names no item gets its
          # Dsm-Item: (agm's commit-msg check). -n prints the plan (the directory, each
          # worktree and branch) and makes nothing
          #
          # Method agm.job.create (agm job create; aliases: new). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the job's directory and number, each worktree and branch;
          #   make nothing
          # @param from [String, Numeric] Cut the branches from REF (REF)
          # @param item [String, Numeric] The item the job is for (wim show): it names the job, and its commits'
          #   Dsm-Item: (id)
          # @param name [String, Numeric] With --item: the word after the item's alias (venture-workflow) (word)
          # @param space [String, Numeric] The space it pins (default: the item's store's, else ANFS_SPACE, else
          #   the current directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] the job's name (none with --item: every argument is a repo) (the
          #   argument [job]; job)
          # @param repo [String, Numeric, Array<String, Numeric>] (the argument [repo...]; repo)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            dry_run: nil,
            from: nil,
            item: nil,
            name: nil,
            space: nil,
            yes: nil,
            job: nil,
            repo: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "from" => from,
              "item" => item,
              "name" => name,
              "space" => space,
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            _call("agm.job.create", params, &)
          end

          # Rename a job, or set its item
          #
          # Each <field>=<value>: name, a new name for the job: each repo's branch
          # (git branch -m), its worktree (git worktree move), the job's directory and
          # its scratch move to it, and .job.yml says it; refused while an agent works
          # in the job (agm sandbox show), a headless session of its is not ended,
          # a shell or any process is in its directory or scratch (the person's
          # sandbox among them), or it has test VMs. item, the item the job is for
          # (wim show: an id or an alias; item= takes it off). -n prints the plan and
          # changes nothing
          #
          # Method agm.job.update (agm job update; aliases: set). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each branch, worktree and directory that moves; change
          #   nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job; job)
          # @param field [String, Numeric, Array<String, Numeric>] name=<new> or item=<id> (required; the
          #   argument field...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            job:,
            field:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "job" => job,
              "field" => field
            }
            _call("agm.job.update", params, &)
          end

          # Every job: its branch, repos, status and number
          #
          # A job's status is the worst of its repos': missing, dirty, ahead N, clean, merged
          #
          # Method agm.job.list (agm job list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
          # @param repos [String, Array<String>] Only the rows whose repos matches: globs (--repos=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param number [String, Array<String>] Only the rows whose number matches: globs (--number=GLOBS)
          # @param item [String, Array<String>] Only the rows whose item matches: globs (--item=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            job: nil,
            branch: nil,
            repos: nil,
            status: nil,
            number: nil,
            item: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "branch" => branch,
              "repos" => repos,
              "status" => status,
              "number" => number,
              "item" => item,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.job.list", params, &)
          end

          # The files two or more jobs change
          #
          # The work that may conflict as they merge. Each job's changes in each repo: its
          # branch's commits since it left main and its worktree's uncommitted ones. A row
          # a file that two or more jobs change, the jobs and their items; a merged job
          # changes nothing. Read before starting work beside a job, or before merging one:
          # a file in a row merges after the other.
          #
          # Method agm.job.overlap (agm job overlap). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Array<String>] Only the rows whose repo matches: globs (--repo=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param jobs [String, Array<String>] Only the rows whose jobs matches: globs (--jobs=GLOBS)
          # @param items [String, Array<String>] Only the rows whose items matches: globs (--items=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<OverlapResult>, Anfs::SDK::Page] a row each: the fields are OverlapResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def overlap(
            yes: nil,
            repo: nil,
            path: nil,
            jobs: nil,
            items: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "repo" => repo,
              "path" => path,
              "jobs" => jobs,
              "items" => items,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.job.overlap", params, &)
          end

          # One job: its repos' worktrees and branches, its number and variables
          #
          # Each repo: its worktree, branch, commits ahead of main and whether it is dirty.
          #
          # Method agm.job.show (agm job show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job; job)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            job:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job
            }
            _call("agm.job.show", params, &)
          end

          # The job's directory, one repo's worktree in it, its scratch or its VMs'
          #
          # The job's directory; with a repo, that repo's worktree in it; with scratch,
          # what the job throws away (in the cache, removed with the job); with vms, where
          # its test VMs' pmm projects go (machines/<name>/pmm.yml). Where each is comes from
          # the paths register (anfs path list). -p makes it
          #
          # Method agm.job.path (agm job path). Grant: read, write with parents. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param parents [Boolean] Make the directory (scratch, vms), and its parents
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job; job)
          # @param repo [String, Numeric] a repo of the job, or scratch, or vms (the argument [repo]; repo)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            job:,
            parents: nil,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "parents" => parents,
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            _call("agm.job.path", params, &)
          end

          # Go to the job's directory, a repo's worktree, its scratch or its VMs'
          #
          # Where agm job path says (its repo: a repo of the job, scratch or vms), through
          # the shell function core's shell init gives agm; going into the job turns its
          # sandbox on (agm help sandboxes).
          #
          # Method agm.job.cd (agm job cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job; job)
          # @param repo [String, Numeric] a repo of the job, or scratch, or vms (the argument [repo]; repo)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            job:,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            _call("agm.job.cd", params, &)
          end

          # The job's isolation variables as export lines
          #
          # After unset ANFS_JOB _ANFS_JOB_SAID ANFS_EVENT_SPOOL_DIR:
          # eval "$(agm job env <job>)"
          #
          # Method agm.job.env (agm job env). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job; job)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def env(
            job:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job
            }
            _call("agm.job.env", params, &)
          end

          # Run a command with the job's variables set
          #
          # In the job's directory, or in one repo's worktree; the command's exit status is
          # run's: agm job run <job> [repo] -- <cmd...>
          #
          # Method agm.job.run (agm job run). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job; job)
          # @param cmd [String, Numeric, Array<String, Numeric>] (required; the argument cmd...)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            job:,
            cmd:,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "yes" => yes,
              "job" => job,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("agm.job.run", params, &)
          end

          # Fast-forward the job's branch into each repo's main, checked first
          #
          # Every repo is checked before any is merged: its worktree committed and at the
          # branch's tip, the clone it came from on main with a clean tracked tree, and the
          # branch a fast-forward of main (else: rebase it on main). Then git merge
          # --ff-only of each repo with commits; a source that moved is a source.pulled
          # event (the machine scope, from and to). A repo with nothing to merge is left
          # alone. Never pushes: that stays the person's (anfs source push). -n checks
          # the same, prints the rows (STATUS would merge) and merges nothing
          #
          # Method agm.job.merge (agm job merge). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Check every repo and print the rows (would merge, nothing to merge); merge
          #   nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Array<String>] Only the rows whose repo matches: globs (--repo=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param ahead [String, Array<String>] Only the rows whose ahead matches: globs (--ahead=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param to [String, Array<String>] Only the rows whose to matches: globs (--to=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param main [String, Array<String>] Only the rows whose main matches: globs (--main=GLOBS)
          # @param base [String, Array<String>] Only the rows whose base matches: globs (--base=GLOBS)
          # @param head [String, Array<String>] Only the rows whose head matches: globs (--head=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param job [String, Numeric] (required; the argument job; job)
          # @return [Array<MergeResult>, Anfs::SDK::Page] a row each: the fields are MergeResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def merge(
            job:,
            dry_run: nil,
            yes: nil,
            repo: nil,
            status: nil,
            ahead: nil,
            from: nil,
            to: nil,
            source: nil,
            main: nil,
            base: nil,
            head: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "repo" => repo,
              "status" => status,
              "ahead" => ahead,
              "from" => from,
              "to" => to,
              "source" => source,
              "main" => main,
              "base" => base,
              "head" => head,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "job" => job
            }
            _call("agm.job.merge", params, &)
          end

          # Remove the worktrees, the branches merged into main, and the directory
          #
          # Refuses a dirty worktree, a branch with commits not in main, or files in the job's
          # directory that are in no worktree (empty directories and Claude Code's .claude/.cc-writes
          # are none). -n prints the plan (each worktree, branch and directory that
          # goes; under -f what would be lost) and removes nothing; with -f and work
          # to lose, the plan comes before the question
          #
          # Method agm.job.remove (agm job remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each worktree, branch and directory that goes; remove
          #   nothing
          # @param force [Boolean] Remove anyway, after saying what would be lost
          # @param yes [Boolean] With -f, do not ask before losing the work
          # @param job [String, Numeric] (required; the argument job; job)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            job:,
            dry_run: nil,
            force: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "force" => force,
              "yes" => yes,
              "job" => job
            }
            _call("agm.job.remove", params, &)
          end
        end

        # agm worktree: 3 methods
        class Worktree < ::Anfs::SDK::Tool
          # The result of agm.worktree.list: a row with the fields ahead (Numeric, nil), base (String, nil),
          # branch (String, nil), main (String, nil), origin (String, nil), path (String, nil), repo (String,
          # nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            ahead: nil,
            base: nil,
            branch: nil,
            main: nil,
            origin: nil,
            path: nil,
            repo: nil,
            status: nil
          )

          # A repo joins a job: a worktree on the job's branch
          #
          # A repo joins a job: a worktree on the job's branch, named for the repo as
          # agm job create names one. --job names the job (default: the one the current
          # directory is in). A repo in the job already stays. -n prints the plan and
          # makes nothing
          #
          # Method agm.worktree.create (agm worktree create; aliases: new). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job (default: the one the current directory is in) (job)
          # @param dry_run [Boolean] Print the plan: each worktree and branch; make nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Numeric, Array<String, Numeric>] (required; the argument repo...; repo)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            repo:,
            job: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "job" => job,
              "dry_run" => dry_run,
              "yes" => yes,
              "repo" => repo
            }
            _call("agm.worktree.create", params, &)
          end

          # A job's worktrees: REPO PATH BRANCH AHEAD STATUS
          #
          # Each repo of the job (--job, default: the one the current directory is in):
          # its worktree, the branch it is on, its commits not in main, its status
          # (missing, dirty, ahead N, clean, merged) and the clone it came from
          #
          # Method agm.worktree.list (agm worktree list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job (default: the one the current directory is in) (job)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param repo [String, Array<String>] Only the rows whose repo matches: globs (--repo=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
          # @param ahead [String, Array<String>] Only the rows whose ahead matches: globs (--ahead=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param origin [String, Array<String>] Only the rows whose origin matches: globs (--origin=GLOBS)
          # @param main [String, Array<String>] Only the rows whose main matches: globs (--main=GLOBS)
          # @param base [String, Array<String>] Only the rows whose base matches: globs (--base=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            job: nil,
            yes: nil,
            repo: nil,
            path: nil,
            branch: nil,
            ahead: nil,
            status: nil,
            origin: nil,
            main: nil,
            base: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "job" => job,
              "yes" => yes,
              "repo" => repo,
              "path" => path,
              "branch" => branch,
              "ahead" => ahead,
              "status" => status,
              "origin" => origin,
              "main" => main,
              "base" => base,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.worktree.list", params, &)
          end

          # A repo leaves a job: its worktree, and the job's branch there when merged
          #
          # A repo leaves a job (--job, default: the one the current directory is in):
          # its worktree is removed, the job's branch in its clone deleted when merged
          # into main, and .job.yml no longer lists it. Refuses a dirty worktree or
          # commits not in main; -f removes it anyway (asking first, -y not). -n prints
          # the plan and removes nothing
          #
          # Method agm.worktree.remove (agm worktree remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job (default: the one the current directory is in) (job)
          # @param dry_run [Boolean] Print the plan: each worktree and branch that goes; remove nothing
          # @param force [Boolean] Remove anyway: its uncommitted changes and commits not in main are lost
          # @param yes [Boolean] With -f, do not ask before losing the work
          # @param repo [String, Numeric, Array<String, Numeric>] (required; the argument repo...; repo)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            repo:,
            job: nil,
            dry_run: nil,
            force: nil,
            yes: nil,
            &
          )
            params = {
              "job" => job,
              "dry_run" => dry_run,
              "force" => force,
              "yes" => yes,
              "repo" => repo
            }
            _call("agm.worktree.remove", params, &)
          end
        end

        # agm sandbox: 2 methods
        class Sandbox < ::Anfs::SDK::Tool
          # The result of agm.sandbox.show: the object with the fields agents (Array<Hash>), changes
          # (Array<Hash>), dir (String, nil), job (String, nil), made (Boolean, nil), status (String, nil).
          #
          # ShowResult::AgentsItem: idle (String, nil), kind (String, nil), name (String, nil), path (String,
          # nil).
          #
          # ShowResult::ChangesItem: after (String, nil), before (String, nil), name (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            agents: ::Anfs::SDK::Result.many(
              idle: nil,
              kind: nil,
              name: nil,
              path: nil
            ),
            changes: ::Anfs::SDK::Result.many(
              after: nil,
              before: nil,
              name: nil
            ),
            dir: nil,
            job: nil,
            made: nil,
            status: nil
          )

          # Whether a job's sandbox is on in this shell, and what it changed
          #
          # The job (--job, default: the one the current directory is in, or the one on
          # in this shell): its sandbox's directory, whether it is on in this shell, the
          # agents working in the job, and, when on, every variable the shell's hook
          # changed: NAME BEFORE AFTER ((unset) when it was not set; PATH: the entries
          # added first)
          #
          # Method agm.sandbox.show (agm sandbox show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job (default: the one here, or on in this shell) (job)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            job: nil,
            yes: nil,
            &
          )
            params = {
              "job" => job,
              "yes" => yes
            }
            _call("agm.sandbox.show", params, &)
          end

          # Delete a job's sandbox: what was made in its homes
          #
          # The job's sandbox (--job, default: the job the current directory is in),
          # with everything made in it; the next entry makes a new one. Refused while it
          # is on in this shell (leave the job first). agm job remove takes it with the
          # job's scratch
          #
          # Method agm.sandbox.remove (agm sandbox remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param job [String, Numeric] The job (default: the one here) (job)
          # @param dry_run [Boolean] Print the plan: the sandbox's directory that goes; remove nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            job: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "job" => job,
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("agm.sandbox.remove", params, &)
          end
        end

        # agm interaction: 2 methods
        class Interaction < ::Anfs::SDK::Tool
          # The result of agm.interaction.list: a row with the fields at (String, nil), kind (String, nil),
          # layers (Array<String>), rot (String, nil), space (String, nil), what (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            at: nil,
            kind: nil,
            layers: :array,
            rot: nil,
            space: nil,
            what: nil
          )

          # Create one candidate
          #
          # Create one candidate: a line appended to
          # ~/.local/state/anfs/tools/agm/interactions/<YYYY-MM>.jsonl, with the space it is run
          # from and the session. Changes nothing else and asks nobody. In a
          # dispatched run it prints the line instead (a warning, exit 0)
          #
          # Method agm.interaction.create (agm interaction create; aliases: new). Grant: write. Package:
          # anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param kind [String, Numeric] ask, dialogue, relay, workaround or other (required)
          #   (INTERACTION-KIND)
          # @param layers [String, Numeric] The layers it is between, comma-separated: anfs,cnfs (required)
          #   (LAYERS)
          # @param what [String, Numeric] What happened, one line (required) (TEXT)
          # @param why [String, Numeric] Why a structured exchange would pay (TEXT)
          # @param cost [String, Numeric] What it cost as it happened: person relays, days waiting, tokens,
          #   rework (TEXT)
          # @param rot [String, Numeric] Return on tokens of a structured exchange: high, medium or low (ROT)
          # @param link [String, Numeric, Array<String, Numeric>] A path, URL or id it is about; may be repeated
          #   (REF; repeatable)
          # @param space [String, Numeric] The space it is created in (default: ANFS_SPACE, else the current
          #   directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            kind: nil,
            layers: nil,
            what: nil,
            why: nil,
            cost: nil,
            rot: nil,
            link: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "kind" => kind,
              "layers" => layers,
              "what" => what,
              "why" => why,
              "cost" => cost,
              "rot" => rot,
              "link" => link && Array(link),
              "space" => space,
              "yes" => yes
            }
            _call("agm.interaction.create", params, &)
          end

          # The candidates created, newest last
          #
          # The candidates created, newest last: INTERACTION (when it was created) SPACE
          # KIND LAYERS ROT WHAT, then N candidates on a terminal. --json: the records
          # as written
          #
          # Method agm.interaction.list (agm interaction list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] Only since then: 30s, 10m, 2h, 7d, or YYYY-MM-DD[THH:MM[:SS]] (UTC)
          #   (WHEN)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param at [String, Array<String>] Only the rows whose at matches: globs (--at=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param layers [String, Array<String>] Only the rows whose layers matches: globs (--layers=GLOBS)
          # @param rot [String, Array<String>] Only the rows whose rot matches: globs (--rot=GLOBS)
          # @param what [String, Array<String>] Only the rows whose what matches: globs (--what=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            since: nil,
            yes: nil,
            at: nil,
            space: nil,
            kind: nil,
            layers: nil,
            rot: nil,
            what: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "since" => since,
              "yes" => yes,
              "at" => at,
              "space" => space,
              "kind" => kind,
              "layers" => layers,
              "rot" => rot,
              "what" => what,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.interaction.list", params, &)
          end
        end

        # agm routine: 6 methods
        class Routine < ::Anfs::SDK::Tool
          # The result of agm.routine.list: a row with the fields audience (String, nil), description (String,
          # nil), event (String, nil), last (String, nil), last_run (String, nil), last_status (String, nil),
          # manual (String, nil), name (String, nil), next (String, nil), on (String, nil), routine (String,
          # nil), schedule (String, nil), space (String, nil), tags (Array<String>).
          ListResult = ::Anfs::SDK::Result.define(
            audience: nil,
            description: nil,
            event: nil,
            last: nil,
            last_run: nil,
            last_status: nil,
            manual: nil,
            name: nil,
            next: nil,
            on: nil,
            routine: nil,
            schedule: nil,
            space: nil,
            tags: :array
          )

          # The result of agm.routine.validate: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # The routines the installed spaces run: ROUTINE SPACE ON LAST NEXT
          #
          # Each entry of an installed space's agm.routines (--space: that space's
          # alone): ROUTINE its address, ON what starts it (its schedule, the space's
          # over the routine's; event: a type; manual), LAST its last run here (when,
          # and how it ended), NEXT when its schedule falls due next. -a: also each
          # routine of the sources that no space names (SPACE -). --space, --tag: the
          # list's filters (a space's; those tagged)
          #
          # Method agm.routine.list (agm routine list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Also the catalog's routines no space runs
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param routine [String, Array<String>] Only the rows whose routine matches: globs (--routine=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param on [String, Array<String>] Only the rows whose on matches: globs (--on=GLOBS)
          # @param last [String, Array<String>] Only the rows whose last matches: globs (--last=GLOBS)
          # @param next [String, Array<String>] Only the rows whose next matches: globs (--next=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param schedule [String, Array<String>] Only the rows whose schedule matches: globs
          #   (--schedule=GLOBS)
          # @param event [String, Array<String>] Only the rows whose event matches: globs (--event=GLOBS)
          # @param manual [String, Array<String>] Only the rows whose manual matches: globs (--manual=GLOBS)
          # @param last_status [String, Array<String>] Only the rows whose last_status matches: globs
          #   (--last_status=GLOBS)
          # @param last_run [String, Array<String>] Only the rows whose last_run matches: globs
          #   (--last_run=GLOBS)
          # @param audience [String, Array<String>] Only the rows whose audience matches: globs
          #   (--audience=GLOBS)
          # @param tags [String, Array<String>] Only the rows whose tags matches: globs (--tags=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            routine: nil,
            space: nil,
            on: nil,
            last: nil,
            next: nil,
            name: nil,
            schedule: nil,
            event: nil,
            manual: nil,
            last_status: nil,
            last_run: nil,
            audience: nil,
            tags: nil,
            description: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "routine" => routine,
              "space" => space,
              "on" => on,
              "last" => last,
              "next" => binding.local_variable_get(:next),
              "name" => name,
              "schedule" => schedule,
              "event" => event,
              "manual" => manual,
              "last_status" => last_status,
              "last_run" => last_run,
              "audience" => audience,
              "tags" => tags,
              "description" => description,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("agm.routine.list", params, &)
          end

          # One routine: its definition, the space's changes over it, its last runs
          #
          # NAME: its address, or its name (the space's entry of that name, else the
          # sources'). With a space (--space, ANFS_SPACE, the directory's), as that
          # space runs it: its schedule, audience and inputs the space's over the
          # routine's; and its last runs there
          #
          # Method agm.routine.show (agm routine show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] As this space runs it (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param routine [String, Numeric] (required; the argument routine; routine)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            routine:,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "yes" => yes,
              "routine" => routine
            }
            _call("agm.routine.show", params, &)
          end

          # Run a routine once in a space: its steps in order, recorded
          #
          # Each step in order, in the space's directory: run: a command (its output a
          # file later steps read, ${steps.<id>.output}; a failure stops the run),
          # skill: the agent step (ANFS_AGM_SKILL_COMMAND: the prompt on stdin; never
          # while dispatch is not running: the run is held, nothing started), approval:
          # the person's go (the run waits; the coordinator is told; --resume RUN goes on
          # after it). A run's record: agm routine show. --input k=v gives an input (over
          # the space's and the routine's defaults). -n: the plan, nothing run. Exit 1
          # when a step failed
          #
          # Method agm.routine.run (agm routine run). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param input [String, Numeric, Array<String, Numeric>] An input's value (again for more)
          #   (name=value; repeatable)
          # @param resume [String, Numeric] Go on with a run held or waiting (its id, or its last 8) (run)
          # @param dry_run [Boolean] Print the plan: each step as it would run; run nothing
          # @param space [String, Numeric] The space it runs in (default: ANFS_SPACE, else the directory's)
          #   (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param routine [String, Numeric] (required; the argument routine; routine)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            routine:,
            input: nil,
            resume: nil,
            dry_run: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "input" => input && Array(input),
              "resume" => resume,
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes,
              "routine" => routine
            }
            _call("agm.routine.run", params, &)
          end

          # Run the routines that are due: what anfsd's clock runs
          #
          # Each entry of the space's agm.routines (-a: every installed space's) whose
          # schedule is due since its last run, or whose on: event an event of the log
          # since the last look matches; claimed for its home host in agm's bucket on
          # the bus (routine.<space>.<name>: another host's claim not expired defers
          # it; no bus: this host runs all), routine.dispatched logged, then run (agm
          # routine run). anfsd runs agm routine dispatch -a every 5 minutes (agm's
          # meta.schedule). -n: what is due, nothing claimed or run
          #
          # Method agm.routine.dispatch (agm routine dispatch). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every installed space's
          # @param dry_run [Boolean] Say what is due; claim and run nothing
          # @param space [String, Numeric] Only this space's (default: every one with -a) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def dispatch(
            all: nil,
            dry_run: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "all" => all,
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes
            }
            _call("agm.routine.dispatch", params, &)
          end

          # The spaces' rsm: and cxm: blocks, printed as agm.routines entries
          #
          # Each installed space whose space.yml still has an rsm: block (its
          # reports: entries) or a cxm: block (its context:): the agm.routines
          # entries they become (a report's definition the routine anfs/<definition>,
          # its schedule and audience kept; the context, anfs/context). Writes
          # nothing: the person runs wsm section set for each (-n is the only form)
          #
          # Method agm.routine.migrate (agm routine migrate). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the mapping (the only form: it writes nothing)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def migrate(
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes
            }
            _call("agm.routine.migrate", params, &)
          end

          # Routines against their rules: those named, or every one
          #
          # Each routine named (<org>/<name>, a name, or its directory: a path), or
          # every one of the sources: its routine.yml against routine.schema.yml, its
          # name its directory's, one kind of step each (run, skill or approval), ids
          # unique, a ${steps.x} an earlier step's, every skill: resolving (a source's
          # skill), every run: command on PATH. --staged, --at: as git holds them.
          #
          # Method agm.routine.validate (agm routine validate). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param staged [Boolean] Those the index changes, as staged
          # @param at [String, Numeric] As commit rev holds them (a tag, a branch, a sha) (rev)
          # @param repo [String, Numeric] --staged's and --at's repository (default: the current directory)
          #   (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param routine [String, Numeric, Array<String, Numeric>] (the argument [routine...]; routine)
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            staged: nil,
            at: nil,
            repo: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            routine: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "staged" => staged,
              "at" => at,
              "repo" => repo,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "routine" => routine
            }
            _call("agm.routine.validate", params, &)
          end
        end

        # agm installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of agm.installation.validate: a row with the fields detail (String, nil), field (String,
          # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
          # (String, nil), thing (String, nil), tool (String, nil).
          ValidateResult = ::Anfs::SDK::Result.define(
            detail: nil,
            field: nil,
            file: nil,
            fix: nil,
            line: nil,
            rule: nil,
            status: nil,
            thing: nil,
            tool: nil
          )

          # What it put on this machine, against its records
          #
          # What it put on this machine (links, files, records), against what it
          # recorded, read-only: those of the names given, or all.
          #
          # Method agm.installation.validate (agm installation validate). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param thing [String, Array<String>] Only the rows whose thing matches: globs (--thing=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param field [String, Array<String>] Only the rows whose field matches: globs (--field=GLOBS)
          # @param fix [String, Array<String>] Only the rows whose fix matches: globs (--fix=GLOBS)
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param name [String, Numeric, Array<String, Numeric>] (the argument [name...])
          # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def validate(
            all: nil,
            strict: nil,
            yes: nil,
            thing: nil,
            rule: nil,
            status: nil,
            detail: nil,
            file: nil,
            line: nil,
            field: nil,
            fix: nil,
            tool: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            name: nil,
            &
          )
            params = {
              "all" => all,
              "strict" => strict,
              "yes" => yes,
              "thing" => thing,
              "rule" => rule,
              "status" => status,
              "detail" => detail,
              "file" => file,
              "line" => line,
              "field" => field,
              "fix" => fix,
              "tool" => tool,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "name" => name
            }
            _call("agm.installation.validate", params, &)
          end
        end
      end
    end
  end
end
