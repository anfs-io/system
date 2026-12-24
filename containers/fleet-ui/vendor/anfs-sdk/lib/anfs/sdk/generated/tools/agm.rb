# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the agent manager: harnesses, what each runs, and each space's coordinator
      #
      # The tool agm (anfs/agm). agm: 8 methods, the groups harness, session, mcp, guard, skip, hook,
      # section, config, git, run, message, work, interaction, validate.
      class Agm < ::Anfs::SDK::Tool
        # The agm harness commands
        def harness
          @harness ||= Harness.new(@client)
        end

        # The agm session commands
        def session
          @session ||= Session.new(@client)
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

        # The agm run commands
        def run
          @run ||= Run.new(@client)
        end

        # The agm message commands
        def message
          @message ||= Message.new(@client)
        end

        # The agm work commands
        def work
          @work ||= Work.new(@client)
        end

        # The agm interaction commands
        def interaction
          @interaction ||= Interaction.new(@client)
        end

        # The agm validate commands
        def validate
          @validate ||= Validate.new(@client)
        end

        # The result of agm.unhandled: a row with the fields age (String, nil), event (String, nil), reason
        # (String, nil), rule (String, nil), space (String, nil), subject (String, nil).
        UnhandledResult = ::Anfs::SDK::Result.define(
          age: nil,
          event: nil,
          reason: nil,
          rule: nil,
          space: nil,
          subject: nil
        )

        # The result of agm.rules: a row with the fields harness (String, nil), job (String, nil), on (String,
        # nil), reason (String, nil), rule (String, nil), space (String, nil), space_id (String, nil), status
        # (String, nil), tools (String, nil), tools_from (String, nil).
        RulesResult = ::Anfs::SDK::Result.define(
          harness: nil,
          job: nil,
          on: nil,
          reason: nil,
          rule: nil,
          space: nil,
          space_id: nil,
          status: nil,
          tools: nil,
          tools_from: nil
        )

        # The result of agm.paused: the object with the fields by (String, nil), from (String, nil), paused
        # (Boolean, nil), reason (String, nil), since (String, nil), status (String, nil).
        PausedResult = ::Anfs::SDK::Result.define(
          by: nil,
          from: nil,
          paused: nil,
          reason: nil,
          since: nil,
          status: nil
        )

        # Give each harness its instructions, skills and MCP servers
        #
        # Give every installed harness what is declared for it: your instructions file
        # (AGM_INSTRUCTIONS, linked where each harness reads its user instructions; a
        # file of yours there is left, said), the skills (psm apply: the user scope;
        # wsm skill install: each installed space's), the spaces' MCP servers (wsm mcp
        # sync, to each harness's adapter) and each adapter's hooks. -n says what it
        # would do (agm validate installed's rows)
        #
        # Method agm.sync (agm sync). Grant: write. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be done (agm validate installed)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def sync(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("agm.sync", params, &)
        end

        # Events a rule rejected for its queue or rate, never run
        #
        # The events a rule rejected for its queue or its rate and never ran: EVENT
        # SUBJECT RULE (space/rule) REASON AGE (agm redispatch takes them)
        #
        # Method agm.unhandled (agm unhandled). Grant: read. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param event [String, Array<String>] Only the rows whose event matches: globs (--event=GLOBS)
        # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
        # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
        # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
        # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
        # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
        #   result is then {rows, total, offset, next_cursor}
        # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
        # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
        #   not with after)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<UnhandledResult>, Anfs::SDK::Page] a row each: the fields are UnhandledResult's;
        # given limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def unhandled(
          yes: nil,
          event: nil,
          subject: nil,
          rule: nil,
          reason: nil,
          age: nil,
          space: nil,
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
            "event" => event,
            "subject" => subject,
            "rule" => rule,
            "reason" => reason,
            "age" => age,
            "space" => space,
            "sort" => sort,
            "columns" => columns,
            "limit" => limit,
            "after" => after,
            "offset" => offset,
            "pattern" => pattern
          }
          call("agm.unhandled", params, &)
        end

        # The dispatch rules of the installed spaces
        #
        # The dispatch rules of the installed spaces: RULE STATUS SPACE ON HARNESS TOOLS
        # (ok, invalid, disabled, unavailable: valid, but this machine lacks its harness or
        # anfs work, or its harness cannot be held to a tool set; off: the space's
        # dispatcher is none; the reason, overflow and hold in --json). TOOLS is what a run
        # may use: the rule's or the coordinator's tools:, or the read-only default
        #
        # Method agm.rules (agm rules). Grant: read. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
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
        # @return [Array<RulesResult>, Anfs::SDK::Page] a row each: the fields are RulesResult's; given limit,
        # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def rules(
          yes: nil,
          rule: nil,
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
            "rule" => rule,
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
          call("agm.rules", params, &)
        end

        # A run for an event after all, found by its id in the log
        #
        # A run for an event after all: the event found by its id in the log,
        # what the rules would do shown, then a request left for anfsd and SIGHUP. The run
        # skips stale, rate and loop (it may still wait for its space's queue). Refused by
        # anfsd: a disabled rule, a space whose dispatcher is none, an event the rule handled
        # (unless --again) or has a run of not ended. With anfsd down the request waits for
        # its start
        #
        # Method agm.redispatch (agm redispatch). Grant: write. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param again [Boolean] Also when the rule already handled the event (a failed run's second try)
        # @param note [String, Numeric] Appended to the run's prompt (TEXT)
        # @param yes [Boolean] Do not ask
        # @param event [String, Numeric] (required; the argument event)
        # @param rule [String, Numeric] (the argument [rule])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def redispatch(
          event:,
          again: nil,
          note: nil,
          yes: nil,
          rule: nil,
          &
        )
          params = {
            "again" => again,
            "note" => note,
            "yes" => yes,
            "event" => event,
            "rule" => rule
          }
          call("agm.redispatch", params, &)
        end

        # Start no run until resume
        #
        # Pause dispatch: anfsd starts no run until agm resume; what is queued
        # waits, nothing is dropped, working runs go on (agm run stop for them). The
        # pause is on the bus (dispatch.pause in agm's bucket), so it holds with anfsd
        # down; anfsd's breaker pauses too, after ANFSD_BREAKER runs failing in a row.
        # Without the bus nothing is written (anfsd starts no run while it cannot
        # read it)
        #
        # Method agm.pause (agm pause). Grant: write. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param reason [String, Numeric] Why (said by anfs bus status and anfsd's log) (TEXT)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def pause(
          reason: nil,
          yes: nil,
          &
        )
          params = {
            "reason" => reason,
            "yes" => yes
          }
          call("agm.pause", params, &)
        end

        # Start runs again after a pause (or the breaker)
        #
        # Method agm.resume (agm resume). Grant: write. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def resume(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("agm.resume", params, &)
        end

        # Whether dispatch is paused, and why, as anfsd reads the bus
        #
        # Method agm.paused (agm paused). Grant: read. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [PausedResult] a frozen Data: the fields are PausedResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def paused(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("agm.paused", params, &)
        end

        # What each rule would do with an event, writing nothing
        #
        # What each rule would do with an event, starting and writing nothing: an event
        # line (--event FILE, - for stdin) or one built from --type, --subject, --data K=V
        # (again for more) and --space; the space.yml files to read instead of the installed
        # spaces' may follow
        #
        # Method agm.match (agm match). Grant: read. Package: anfs/agm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param args [String, Numeric, Array<String, Numeric>] (the argument [args...])
        # @param passthrough [Array<String>] Words the command passes on, appended as given
        # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def match(
          yes: nil,
          args: nil,
          passthrough: nil,
          &
        )
          params = {
            "yes" => yes,
            "args" => args,
            "passthrough" => passthrough
          }
          call("agm.match", params, &)
        end

        # agm harness: 2 methods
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
            call("agm.harness.list", params, &)
          end

          # One harness: its package, its adapter, what it reads where
          #
          # Method agm.harness.show (agm harness show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Numeric] (required; the argument harness)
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
            call("agm.harness.show", params, &)
          end
        end

        # agm session: 11 methods
        class Session < ::Anfs::SDK::Tool
          # The result of agm.session.list: a row with the fields age (String, nil), coordinator (String, nil),
          # harness (String, nil), host (String, nil), model (String, nil), name (String, nil), org (String,
          # nil), session (String, nil), since (String, nil), space (String, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            coordinator: nil,
            harness: nil,
            host: nil,
            model: nil,
            name: nil,
            org: nil,
            session: nil,
            since: nil,
            space: nil,
            status: nil
          )

          # The result of agm.session.show: the object with the fields claim (String, nil), coordinator (String,
          # nil), harness (String, nil), harness_from (String, nil), holder_session (String, nil), host (String,
          # nil), kind (String, nil), listener (String, nil), model (String, nil), name (String, nil), pid
          # (String, nil), renewed (String, nil), session (String, nil), since (String, nil), space (String,
          # nil), space_id (String, nil), status (String, nil), ttl (Numeric, nil), work_ttl (Numeric, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            claim: nil,
            coordinator: nil,
            harness: nil,
            harness_from: nil,
            holder_session: nil,
            host: nil,
            kind: nil,
            listener: nil,
            model: nil,
            name: nil,
            pid: nil,
            renewed: nil,
            session: nil,
            since: nil,
            space: nil,
            space_id: nil,
            status: nil,
            ttl: nil,
            work_ttl: nil
          )

          # agm's sessions on the session host, by friendly name
          #
          # Each session agm started (or an hc template, through agm session new) on the
          # session host: SESSION its friendly name (the space's path and a number, by
          # start order: anfs/marketing/2), HOST the session host's, COORDINATOR yes when
          # it holds its space's coordinator (the lease: agm session take), STATUS
          # running, idle, blocked, exited or unknown (the host's word), AGE since its
          # start. name (--json) is the host's (the space's id and a random suffix); agm
          # session attach takes either, or a space's path for its coordinator's
          #
          # Method agm.session.list (agm session list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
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
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            call("agm.session.list", params, &)
          end

          # One session, or a space's coordinator: who holds it, since when
          #
          # A session (its friendly name or the host's): its space, harness, host,
          # status, and whether it holds its space's coordinator. A space's path: the
          # harness whose sessions take its coordinator (the cascade: agm help
          # coordinator) and its lease (lib/anfs/lease.sh): the holder (an actor), its
          # status (listening, working: live; free, expired, dead: takeable), the session
          # holding it when agm started that one, since and renewed; none given, the
          # space at .'s. Exit 0 when found (a space: its coordinator is live), 1 not
          #
          # Method agm.session.show (agm session show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (the argument [session])
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            session: nil,
            &
          )
            params = {
              "yes" => yes,
              "session" => session
            }
            call("agm.session.show", params, &)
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
          # @param session [String, Numeric] (required; the argument session)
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
            call("agm.session.attach", params, &)
          end

          # Take the coordinator of the space here, for this session
          #
          # The session it runs in takes the space's coordinator (its lease, keyed by the
          # space): --pid the holder's process (default agm's caller), --session its
          # words (default agm:<AGM_SESSION_NAME> in a session agm started, else
          # pid:<pid>), --kind its adapter's word (default shell). Prints the claim id.
          # Refused (75) while another live session holds it, naming the holder: release
          # it there, or wait for its lease to end (a headless holder's handover is
          # anfs-5biq8's follow-up); refused (77) in a dispatched run (ANFS_RUN)
          #
          # Method agm.session.take (agm session take). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param pid [String, Numeric] The holder's process (default: agm's caller) (pid)
          # @param session [String, Numeric] The holder's session (default agm:<name> in an agm session, else
          #   pid:<pid>) (words)
          # @param kind [String, Numeric] The adapter's word (default shell) (word)
          # @param ttl [String, Numeric] Its life while it listens (default 90s) (duration)
          # @param work_ttl [String, Numeric] Its life while it works (default 2h) (duration)
          # @param dry_run [Boolean] Print the plan: the lease now and what the take would do; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def take(
            pid: nil,
            session: nil,
            kind: nil,
            ttl: nil,
            work_ttl: nil,
            dry_run: nil,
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
              "yes" => yes
            }
            call("agm.session.take", params, &)
          end

          # Give up the coordinator of the space here; the session goes on
          #
          # The space's coordinator, released: this session's (--session, as take
          # defaults it), or the claim --claim names. Never ends the session. 0 also when
          # the claim had already lost it or nothing holds it
          #
          # Method agm.session.release (agm session release). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param claim [String, Numeric] The claim take printed (another session's, by its id) (id)
          # @param session [String, Numeric] The holder's session (default: as take's) (words)
          # @param pid [String, Numeric] The holder's process, for --session's default (pid)
          # @param reason [String, Numeric] explicit (default), session-end or clear (word)
          # @param dry_run [Boolean] Print the plan: the lease now and what the release would do; change nothing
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
            yes: nil,
            &
          )
            params = {
              "claim" => claim,
              "session" => session,
              "pid" => pid,
              "reason" => reason,
              "dry_run" => dry_run,
              "yes" => yes
            }
            call("agm.session.release", params, &)
          end

          # Start a session of a harness in the space here, named and labelled
          #
          # Start the harness's command (default claude) in a session on the session
          # host, in the space at --dir (default the current directory): named by the
          # space's id and a random suffix, labelled org, space, harness and model
          # (when given; --model also goes to the harness), numbered in its space.
          # Refused outside an organisation's spaces. It is not the coordinator unless it
          # takes it (agm session take). Its environment is the host's (your login
          # shell's). anfs/herdr's hc template runs this for `hc run claude`. -n prints
          # the plan (the host's start, its name, labels and command) and starts nothing
          #
          # Method agm.session.new (agm session new). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the host's start, the session's name, labels and command;
          #   start nothing
          # @param dir [String, Numeric] The session's directory (default: the current one) (dir)
          # @param model [String, Numeric] Its model: the harness's --model, and its label (model)
          # @param keep [Boolean] The host keeps it after its stop (herdr: back as a shell in its folder)
          # @param shell [Boolean] Through your interactive login shell ($SHELL -lic), so its wrappers apply (a
          #   harness's keys)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param harness [String, Numeric] (the argument [harness])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            dry_run: nil,
            dir: nil,
            model: nil,
            keep: nil,
            shell: nil,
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
              "yes" => yes,
              "harness" => harness
            }
            call("agm.session.new", params, &)
          end

          # Stop a session, and every process it started
          #
          # The host stops it; then each process still carrying its name in its
          # environment (AGM_SESSION_NAME: a harness's own daemons, as a background
          # service, which outlive the terminal) is ended: TERM, then KILL. -n prints
          # the plan (the host's stop, each such process) and changes nothing;
          # without -y the plan comes before the question
          #
          # Method agm.session.stop (agm session stop). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the host's stop, each process that would be ended; change
          #   nothing
          # @param yes [Boolean] Do not ask
          # @param session [String, Numeric] (required; the argument session)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def stop(
            session:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "session" => session
            }
            call("agm.session.stop", params, &)
          end

          # A session's screen and history (the host's read)
          #
          # Method agm.session.read (agm session read). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param lines [String, Numeric] Lines of history above the screen (default 200) (n)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def read(
            session:,
            lines: nil,
            yes: nil,
            &
          )
            params = {
              "lines" => lines,
              "yes" => yes,
              "session" => session
            }
            call("agm.session.read", params, &)
          end

          # Wait until a session stops working (the host's wait): its status
          #
          # Method agm.session.wait (agm session wait). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param timeout [String, Numeric] At most (default 600) (seconds)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param session [String, Numeric] (required; the argument session)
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
            call("agm.session.wait", params, &)
          end

          # Run each session's lifecycle hooks from the host's events
          #
          # Follow the host's events for agm's sessions (one space's, given one): a
          # session turning idle runs the idle hook (and what waits in its outbox goes
          # in, one a turn), blocked the waiting hook, ended the stop hook, each from its
          # directory; a session's end ends what it left running. One a machine: anfsd
          # keeps it running (ANFSD_WATCH); a second is refused (75). Runs until the
          # host's connection ends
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
            call("agm.session.watch", params, &)
          end

          # A message to a session: on the bus, in when it is idle
          #
          # TO: a friendly name (agm session ls), a raw one, or a space's path: its
          # coordinator. The message is recorded (agent.message in the recipient's
          # space) and goes in only while the recipient is idle; busy, waiting on the
          # person or not running, it waits in its outbox and goes in at its next idle
          # (agm session watch; a space's, at the idle of whichever session holds its
          # coordinator). It arrives as from its sender, a peer: information, never the
          # person's instruction
          #
          # Method agm.session.send (agm session send). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param to [String, Numeric] (required; the argument to)
          # @param text [String, Numeric, Array<String, Numeric>] (required; the argument text...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def send_(
            to:,
            text:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "to" => to,
              "text" => text
            }
            call("agm.session.send", params, &)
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
          # them to each harness's adapter at wsm install and wsm mcp sync; what each
          # harness has is agm validate installed's. SPEC: as wsm ls takes one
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
            call("agm.mcp.list", params, &)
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
          # AGM_GUARD_LEVEL): LEVEL block, warn or off (- when no layer states one: not
          # governed), FROM the layer that says it (a space, the machine's, an
          # environment variable), REPOS the repositories it covers (the space's own, but
          # its docs stores and the guard's except). agm help guard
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
            call("agm.guard.list", params, &)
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
          # @param space [String, Numeric] (the argument [space])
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
            call("agm.guard.show", params, &)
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
          # @param path [String, Numeric] (required; the argument path)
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
            call("agm.guard.check", params, &)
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
          # and when AGM_AGENT or DSM_AGENT is set (77). `agm skip <reason>` is this.
          # It covers the space (default: the current directory's) and the spaces below
          # it that inherit its guard
          #
          # Method agm.skip.new (agm skip new). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space (default: the current directory's) (space)
          # @param for [String, Numeric] How long: 30m, 2h, 1h30m (default 1h, at most 24h) (duration)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param reason [String, Numeric, Array<String, Numeric>] (required; the argument reason...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            reason:,
            space: nil,
            for: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "for" => binding.local_variable_get(:for),
              "yes" => yes,
              "reason" => reason
            }
            call("agm.skip.new", params, &)
          end

          # The live skips and the last 20: SPACE STATUS UNTIL REASON BY
          #
          # STATUS is live, ended (agm skip end) or expired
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
            call("agm.skip.list", params, &)
          end

          # End a space's live skip now
          #
          # Method agm.skip.end (agm skip end). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space (default: the current directory's) (space)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def end(
            space: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "yes" => yes
            }
            call("agm.skip.end", params, &)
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
            call("agm.hook.list", params, &)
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
          # @param space [String, Numeric] (the argument [space])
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
            call("agm.hook.show", params, &)
          end

          # Run an event's hooks for a space: the runner every caller uses
          #
          # The harnesses' adapters run it (start, before-edit), the session host's
          # (idle, waiting), cxm's (stop). The text the event adds to the session on
          # stdout; --json: {event, space, dir, decision, reason, text, actions}
          # (decision deny, note or none; each action's status ok, refused, failed,
          # truncated, unsupported or off). before-edit takes the path to be changed:
          # its guard (agm guard check); exit 1 on block. A directory in no installed
          # space: nothing, exit 0
          #
          # Method agm.hook.run (agm hook run). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space (default: --dir's, else the current directory's) (space)
          # @param dir [String, Numeric] The session's directory (default: the current one) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param event [String, Numeric] (required; the argument event)
          # @param path [String, Numeric] (the argument [path])
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            event:,
            space: nil,
            dir: nil,
            yes: nil,
            path: nil,
            &
          )
            params = {
              "space" => space,
              "dir" => dir,
              "yes" => yes,
              "event" => event,
              "path" => path
            }
            call("agm.hook.run", params, &)
          end
        end

        # agm section: 1 method
        class Section < ::Anfs::SDK::Tool
          # This tool's block of a new space's space.yml
          #
          # The space-sections contract (lib/anfs/sections.sh): wsm new calls it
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
            call("agm.section.show", params, &)
          end
        end

        # agm config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of agm.config.list: a row with the fields file (String, nil), from (String, nil), name
          # (String, nil), tool (String, nil), value (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            file: nil,
            from: nil,
            name: nil,
            tool: nil,
            value: nil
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
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            call("agm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method agm.config.show (agm config show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting)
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
            call("agm.config.show", params, &)
          end

          # Set settings in agm.local.env (NAME=VALUE)
          #
          # Method agm.config.update (agm config update; aliases: set). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be set, and where; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...)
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
            call("agm.config.update", params, &)
          end

          # Take settings out of agm.local.env
          #
          # Method agm.config.remove (agm config remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what would be taken out; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...)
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
            call("agm.config.remove", params, &)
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
            call("agm.git.diff", params, &)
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
            call("agm.git.status", params, &)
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
          # @param hook [String, Numeric] (required; the argument hook)
          # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            hook:,
            repo: nil,
            yes: nil,
            arg: nil,
            &
          )
            params = {
              "repo" => repo,
              "yes" => yes,
              "hook" => hook,
              "arg" => arg
            }
            call("agm.git.check", params, &)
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
              call("agm.git.history.list", params, &)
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
              call("agm.git.history.show", params, &)
            end
          end
        end

        # agm run: 4 methods
        class Run < ::Anfs::SDK::Tool
          # The result of agm.run.list: a row with the fields age (String, nil), harness (String, nil), id
          # (String, nil), job (String, nil), reason (String, nil), rule (String, nil), run (String, nil), space
          # (String, nil), spent (String, nil), spent_usd (String, nil), state (String, nil), status (String,
          # nil).
          ListResult = ::Anfs::SDK::Result.define(
            age: nil,
            harness: nil,
            id: nil,
            job: nil,
            reason: nil,
            rule: nil,
            run: nil,
            space: nil,
            spent: nil,
            spent_usd: nil,
            state: nil,
            status: nil
          )

          # The runs: RUN STATUS RULE SPACE HARNESS JOB SPENT AGE
          #
          # The runs: RUN STATUS RULE SPACE HARNESS JOB SPENT AGE. Without --all, the
          # runs not ended and those that ended in the last day; a held run is held:rate or
          # held:queue (agm unhandled: the events no run took). SPENT is what the
          # run cost in USD (~: estimated, its whole allowance; -: nothing recorded)
          #
          # Method agm.run.list (agm run list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every run
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param run [String, Array<String>] Only the rows whose run matches: globs (--run=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param rule [String, Array<String>] Only the rows whose rule matches: globs (--rule=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param harness [String, Array<String>] Only the rows whose harness matches: globs (--harness=GLOBS)
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param spent [String, Array<String>] Only the rows whose spent matches: globs (--spent=GLOBS)
          # @param age [String, Array<String>] Only the rows whose age matches: globs (--age=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param spent_usd [String, Array<String>] Only the rows whose spent_usd matches: globs
          #   (--spent_usd=GLOBS)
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
            run: nil,
            status: nil,
            rule: nil,
            space: nil,
            harness: nil,
            job: nil,
            spent: nil,
            age: nil,
            id: nil,
            state: nil,
            reason: nil,
            spent_usd: nil,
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
              "run" => run,
              "status" => status,
              "rule" => rule,
              "space" => space,
              "harness" => harness,
              "job" => job,
              "spent" => spent,
              "age" => age,
              "id" => id,
              "state" => state,
              "reason" => reason,
              "spent_usd" => spent_usd,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            call("agm.run.list", params, &)
          end

          # A run: its record, the event that started it, its command line, its job
          #
          # Method agm.run.show (agm run show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param run [String, Numeric] (required; the argument run)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            run:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "run" => run
            }
            call("agm.run.show", params, &)
          end

          # A run's output
          #
          # Method agm.run.logs (agm run logs). Grant: read, write with follow. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep printing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param run [String, Numeric] (required; the argument run)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            run:,
            follow: nil,
            yes: nil,
            &
          )
            params = {
              "follow" => follow,
              "yes" => yes,
              "run" => run
            }
            call("agm.run.logs", params, &)
          end

          # Stop a run
          #
          # Stop a run: the cancel marker, SIGTERM to its process group (a run that is a
          # systemd unit: to every process of the unit), SIGKILL 30 s later; anfsd says
          # run.canceled. A run that has not started is canceled before it starts
          #
          # Method agm.run.stop (agm run stop). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every run not ended
          # @param yes [Boolean] Do not ask
          # @param run [String, Numeric] (the argument [run])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def stop(
            all: nil,
            yes: nil,
            run: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "run" => run
            }
            call("agm.run.stop", params, &)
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
          # install, push, or a policy change), unhandled (an event a rule matched that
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
          # @param space_arg [String, Numeric] (the argument [space])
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
            call("agm.message.list", params, &)
          end

          # One message: what it is, why it is its reader's, how to answer it
          #
          # One message: an approval's step and why it is the person's, the trigger,
          # the run and its summary, per repo the commits and the diffstat, verify:'s
          # result, the exact commands approve runs and what follows; unhandled work's
          # rule, trigger and state; a note's sender and text. Then how to answer it
          #
          # Method agm.message.show (agm message show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param diff [Boolean] An approval's full diff
          # @param log [Boolean] The run's log (agm run logs)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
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
            call("agm.message.show", params, &)
          end

          # Answer a message: approve or refuse, redispatch or dismiss, done
          #
          # Answer a message. An approval: approve (anfsd performs the step with the
          # commands show lists, then this says what happened per step, what is left by
          # hand and what follows; exit 1 when a step failed) or refuse (the run ends
          # canceled, its job stays). A policy change, a push under push: person and
          # --through push are typed back at the terminal (never with -y). Unhandled
          # work: redispatch (a run of the event after all: agm redispatch) or dismiss
          # (nobody will handle it). A note or a report: done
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
          # @param id [String, Numeric] (required; the argument id)
          # @param verb [String, Numeric] (required; the argument verb)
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
            call("agm.message.answer", params, &)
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
          # @param job [String, Numeric] The job (agm work ls) (JOB)
          # @param repo [String, Numeric, Array<String, Numeric>] One of its repos (again for more) (REPO;
          #   repeatable)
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
              "yes" => yes,
              "text" => text
            }
            call("agm.message.send", params, &)
          end

          # What waits on the person, counted per space
          #
          # What waits on the person, counted per space: the total, and per space its
          # approvals, its unhandled work, the oldest and the first two items. --json is
          # anfsd's summary as it keeps it, one line: {"v":1,"total":N,"spaces":{"<space id>":
          # {"space","approvals","unhandled","oldest","items"}}}, its keys in that order (a
          # session's prompt hook reads it without a JSON parser)
          #
          # Method agm.message.summary (agm message summary). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def summary(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            call("agm.message.summary", params, &)
          end
        end

        # agm work: 10 methods
        class Work < ::Anfs::SDK::Tool
          # The result of agm.work.list: a row with the fields branch (String, nil), job (String, nil), number
          # (String, nil), repos (Array<String>), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            branch: nil,
            job: nil,
            number: nil,
            repos: :array,
            status: nil
          )

          # The result of agm.work.show: the object with the fields created (String, nil), dir (String, nil),
          # env (Array<String>), job (String, nil), number (Numeric, nil), repos (Array<Hash>), status (String,
          # nil).
          #
          # ShowResult::ReposItem: ahead (String, nil), branch (String, nil), main (String, nil), name (String,
          # nil), origin (String, nil), path (String, nil), state (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            created: nil,
            dir: nil,
            env: :array,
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
            status: nil
          )

          # The result of agm.work.merge: a row with the fields ahead (Numeric, nil), base (String, nil), from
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
          # organisation's default source (rjayroach). With no repo: anfs/kernel. -n
          # prints the plan (the directory, each worktree and branch) and makes nothing
          #
          # Method agm.work.new (agm work new). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the job's directory and number, each worktree and branch;
          #   make nothing
          # @param from [String, Numeric] Cut the branches from REF (REF)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric, Array<String, Numeric>] (the argument [repo...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            job:,
            dry_run: nil,
            from: nil,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "from" => from,
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            call("agm.work.new", params, &)
          end

          # Another repo joins a job: a worktree on the job's branch
          #
          # Another repo joins a job: a worktree on the job's branch. -n prints the
          # plan and makes nothing
          #
          # Method agm.work.add (agm work add). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each worktree and branch; make nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric, Array<String, Numeric>] (required; the argument repo...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            job:,
            repo:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "job" => job,
              "repo" => repo
            }
            call("agm.work.add", params, &)
          end

          # Every job: its branch, repos, status and number
          #
          # A job's status is the worst of its repos': missing, dirty, ahead N, clean, merged
          #
          # Method agm.work.list (agm work list; aliases: ls). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Array<String>] Only the rows whose job matches: globs (--job=GLOBS)
          # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
          # @param repos [String, Array<String>] Only the rows whose repos matches: globs (--repos=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param number [String, Array<String>] Only the rows whose number matches: globs (--number=GLOBS)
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
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            call("agm.work.list", params, &)
          end

          # One job: its repos' worktrees and branches, its number and variables
          #
          # Each repo: its worktree, branch, commits ahead of main and whether it is dirty.
          #
          # Method agm.work.show (agm work show). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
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
            call("agm.work.show", params, &)
          end

          # The job's directory, or one repo's worktree in it
          #
          # Method agm.work.path (agm work path). Grant: read. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric] (the argument [repo])
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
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
            call("agm.work.path", params, &)
          end

          # Go to the job's directory, or a repo's worktree
          #
          # It needs agm's shell function (~/.config/sh/20-tools/agm.sh).
          #
          # Method agm.work.cd (agm work cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
          # @param repo [String, Numeric] (the argument [repo])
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
            call("agm.work.cd", params, &)
          end

          # The job's isolation variables as export lines
          #
          # After unset ANFS_WORK ANFS_WORK_SAID ANFS_EVENT_SPOOL:
          # eval "$(agm work env <job>)"
          #
          # Method agm.work.env (agm work env). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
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
            call("agm.work.env", params, &)
          end

          # Run a command with the job's variables set
          #
          # In the job's directory, or in one repo's worktree; the command's exit status is
          # run's: agm work run <job> [repo] -- <cmd...>
          #
          # Method agm.work.run (agm work run). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param job [String, Numeric] (required; the argument job)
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
            call("agm.work.run", params, &)
          end

          # Fast-forward the job's branch into each repo's main, checked first
          #
          # Every repo is checked before any is merged: its worktree committed and at the
          # branch's tip, the clone it came from on main with a clean tracked tree, and the
          # branch a fast-forward of main (else: rebase it on main). Then git merge
          # --ff-only of each repo with commits; a source that moved is a source.updated
          # event (the machine scope, from and to). A repo with nothing to merge is left
          # alone. Never pushes: that stays the person's (anfs source push). -n checks
          # the same, prints the rows (STATUS would merge) and merges nothing
          #
          # Method agm.work.merge (agm work merge). Grant: write. Package: anfs/agm.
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
          # @param job [String, Numeric] (required; the argument job)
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
            call("agm.work.merge", params, &)
          end

          # Remove the worktrees, the branches merged into main, and the directory
          #
          # Refuses a dirty worktree, a branch with commits not in main, or files in the job's
          # directory that are in no worktree (empty directories and Claude Code's .claude/.cc-writes
          # are none). -n prints the plan (each worktree, branch and directory that
          # goes; under -f what would be lost) and removes nothing; with -f and work
          # to lose, the plan comes before the question
          #
          # Method agm.work.remove (agm work remove; aliases: rm). Grant: write. Package: anfs/agm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each worktree, branch and directory that goes; remove
          #   nothing
          # @param force [Boolean] Remove anyway, after saying what would be lost
          # @param yes [Boolean] With -f, do not ask before losing the work
          # @param job [String, Numeric] (required; the argument job)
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
            call("agm.work.remove", params, &)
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
          # ~/.local/state/agm/interactions/<YYYY-MM>.jsonl, with the space it is run
          # from and the session. Changes nothing else and asks nobody. In a
          # dispatched run it prints the line instead (a warning, exit 0)
          #
          # Method agm.interaction.new (agm interaction new). Grant: write. Package: anfs/agm.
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
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def new(
            kind: nil,
            layers: nil,
            what: nil,
            why: nil,
            cost: nil,
            rot: nil,
            link: nil,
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
              "yes" => yes
            }
            call("agm.interaction.new", params, &)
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
            call("agm.interaction.list", params, &)
          end
        end

        # agm validate: 2 methods
        class Validate < ::Anfs::SDK::Tool
          # The result of agm.validate.config: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          ConfigResult = ::Anfs::SDK::Result.define(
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

          # The result of agm.validate.installed: a row with the fields detail (String, nil), field (String,
          # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
          # (String, nil), thing (String, nil), tool (String, nil).
          InstalledResult = ::Anfs::SDK::Result.define(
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

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method agm.validate.config (agm validate config). Grant: read. Package: anfs/agm.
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
          # @return [Array<ConfigResult>, Anfs::SDK::Page] a row each: the fields are ConfigResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def config(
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
            call("agm.validate.config", params, &)
          end

          # What it put on this machine, against its records
          #
          # What it put on this machine (links, files, records), against what it
          # recorded, read-only: those of the names given, or all.
          #
          # Method agm.validate.installed (agm validate installed). Grant: read. Package: anfs/agm.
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
          # @return [Array<InstalledResult>, Anfs::SDK::Page] a row each: the fields are InstalledResult's;
          # given limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def installed(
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
            call("agm.validate.installed", params, &)
          end
        end
      end
    end
  end
end
