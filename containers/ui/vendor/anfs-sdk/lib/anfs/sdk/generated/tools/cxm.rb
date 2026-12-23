# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0-dev.7) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the context manager: a space's context, from its records and repos
      #
      # The tool cxm (anfs/cxm). cxm: 8 methods, the groups summary, config.
      class Cxm < ::Anfs::SDK::Tool
        # The cxm summary commands
        def summary
          @summary ||= Summary.new(@client)
        end

        # The cxm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The result of cxm.list: a row with the fields context (String, nil), dir (String, nil), due
        # (Boolean, nil), last (String, nil), record (String, nil), schedule (String, nil), space (String,
        # nil), store (String, nil).
        ListResult = ::Anfs::SDK::Result.define(
          context: nil,
          dir: nil,
          due: nil,
          last: nil,
          record: nil,
          schedule: nil,
          space: nil,
          store: nil
        )

        # The result of cxm.validate: a row with the fields detail (String, nil), space (String, nil), status
        # (String, nil).
        ValidateResult = ::Anfs::SDK::Result.define(
          detail: nil,
          space: nil,
          status: nil
        )

        # The result of cxm.history: a row with the fields date (String, nil), digest (String, nil), file
        # (String, nil), record (String, nil), summary (String, nil).
        HistoryResult = ::Anfs::SDK::Result.define(
          date: nil,
          digest: nil,
          file: nil,
          record: nil,
          summary: nil
        )

        # The spaces with a context: SPACE SCHEDULE LAST DUE RECORD
        #
        # Every installed space whose space.yml says context:. LAST is its last run
        # here (-: never), DUE whether its schedule says it is due now (cxm gather
        # --due runs those), RECORD its latest record in its docs store.
        #
        # Method cxm.list (cxm list; aliases: ls). Grant: read. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
        # @param schedule [String, Array<String>] Only the rows whose schedule matches: globs
        #   (--schedule=GLOBS)
        # @param last [String, Array<String>] Only the rows whose last matches: globs (--last=GLOBS)
        # @param due [String, Array<String>] Only the rows whose due matches: globs (--due=GLOBS)
        # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
        # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
        # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
        # @param context [String, Array<String>] Only the rows whose context matches: globs (--context=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<ListResult>] a row each: the fields are ListResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def list(
          yes: nil,
          space: nil,
          schedule: nil,
          last: nil,
          due: nil,
          record: nil,
          dir: nil,
          store: nil,
          context: nil,
          sort: nil,
          columns: nil,
          pattern: nil,
          &
        )
          params = {
            "yes" => yes,
            "space" => space,
            "schedule" => schedule,
            "last" => last,
            "due" => due,
            "record" => record,
            "dir" => dir,
            "store" => store,
            "context" => context,
            "sort" => sort,
            "columns" => columns,
            "pattern" => pattern
          }
          call("cxm.list", params, &)
        end

        # A space's context: its definition, its latest record, CONTEXT.md
        #
        # Method cxm.show (cxm show). Grant: read. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (the argument [space])
        # @return [Hash] as the JSON has it (no result declared)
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
          call("cxm.show", params, &)
        end

        # The path of a space's CONTEXT.md (--record: its latest record)
        #
        # Method cxm.path (cxm path). Grant: read. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param record [Boolean] The latest record in the docs store instead
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (the argument [space])
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def path(
          record: nil,
          yes: nil,
          space: nil,
          &
        )
          params = {
            "record" => record,
            "yes" => yes,
            "space" => space
          }
          call("cxm.path", params, &)
        end

        # Check a space's context: against what cxm reads: SPACE STATUS DETAIL
        #
        # Method cxm.validate (cxm validate). Grant: read. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every space with a context:
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
        # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
        # @param detail [String, Array<String>] Only the rows whose detail matches: globs (--detail=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param space_arg [String, Numeric] (the argument [space])
        # @return [Array<ValidateResult>] a row each: the fields are ValidateResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def validate(
          all: nil,
          yes: nil,
          space: nil,
          status: nil,
          detail: nil,
          sort: nil,
          columns: nil,
          space_arg: nil,
          &
        )
          params = {
            "all" => all,
            "yes" => yes,
            "space" => space,
            "status" => status,
            "detail" => detail,
            "sort" => sort,
            "columns" => columns,
            "space_arg" => space_arg
          }
          call("cxm.validate", params, &)
        end

        # Give a space a context: in its space.yml, with the defaults
        #
        # Written into the space's source (where its space.yml is). It says the line
        # to add to the space's AGENTS.md, and never adds it: people write AGENTS.md.
        #
        # Method cxm.new (cxm new). Grant: write. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param schedule [String, Numeric] none (default), every 6h, daily 06:00, weekly mon 06:00 (when)
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (the argument [space])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def new(
          schedule: nil,
          commit: nil,
          no_commit: nil,
          yes: nil,
          space: nil,
          &
        )
          params = {
            "schedule" => schedule,
            "commit" => commit,
            "no_commit" => no_commit,
            "yes" => yes,
            "space" => space
          }
          call("cxm.new", params, &)
        end

        # Gather a space's facts; a record and CONTEXT.md when they changed
        #
        # The facts of the window (since: before now): the docs store's items and
        # decisions, the repos' commits and composition, the events, the reports.
        # A record is written in the store (and committed there) only when its
        # digest differs from the latest's; CONTEXT.md is rendered from it. Every
        # run is an event: context.gathered, changed true or false. --due: only the
        # spaces whose schedule says so (what anfsd runs); -a: every space.
        #
        # Method cxm.gather (cxm gather). Grant: write. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every space with a context:
        # @param due [Boolean] Only the spaces whose schedule is due
        # @param dry_run [Boolean] Gather and say what would be written; write nothing
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric, Array<String, Numeric>] (the argument [space...])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def gather(
          all: nil,
          due: nil,
          dry_run: nil,
          commit: nil,
          no_commit: nil,
          yes: nil,
          space: nil,
          &
        )
          params = {
            "all" => all,
            "due" => due,
            "dry_run" => dry_run,
            "commit" => commit,
            "no_commit" => no_commit,
            "yes" => yes,
            "space" => space
          }
          call("cxm.gather", params, &)
        end

        # Write CONTEXT.md from the latest record, when it differs
        #
        # Method cxm.render (cxm render). Grant: write. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print it; write nothing
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param space [String, Numeric] (the argument [space])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def render(
          dry_run: nil,
          commit: nil,
          no_commit: nil,
          yes: nil,
          space: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "commit" => commit,
            "no_commit" => no_commit,
            "yes" => yes,
            "space" => space
          }
          call("cxm.render", params, &)
        end

        # A space's records: RECORD DATE SUMMARY
        #
        # Oldest first: each is context/<record>.md in its docs store, written when
        # the facts changed. SUMMARY: who wrote its summary (cxm: AGENTS.md's first
        # paragraph).
        #
        # Method cxm.history (cxm history). Grant: read. Package: anfs/cxm.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param record [String, Array<String>] Only the rows whose record matches: globs (--record=GLOBS)
        # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
        # @param summary [String, Array<String>] Only the rows whose summary matches: globs (--summary=GLOBS)
        # @param digest [String, Array<String>] Only the rows whose digest matches: globs (--digest=GLOBS)
        # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param space [String, Numeric] (the argument [space])
        # @return [Array<HistoryResult>] a row each: the fields are HistoryResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def history(
          yes: nil,
          record: nil,
          date: nil,
          summary: nil,
          digest: nil,
          file: nil,
          sort: nil,
          columns: nil,
          space: nil,
          &
        )
          params = {
            "yes" => yes,
            "record" => record,
            "date" => date,
            "summary" => summary,
            "digest" => digest,
            "file" => file,
            "sort" => sort,
            "columns" => columns,
            "space" => space
          }
          call("cxm.history", params, &)
        end

        # cxm summary: 2 methods
        class Summary < ::Anfs::SDK::Tool
          # The result of cxm.summary.show: the object with the fields at (String, nil), by (String, nil),
          # record (String, nil), space (String, nil), text (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            at: nil,
            by: nil,
            record: nil,
            space: nil,
            text: nil
          )

          # The latest record's summary: who wrote it and its text
          #
          # Method cxm.summary.show (cxm summary show). Grant: read. Package: anfs/cxm.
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
            call("cxm.summary.show", params, &)
          end

          # Write the latest record's summary (a file, or - for stdin)
          #
          # The agent's (agm's, woken by context.gathered), or a person's. The record
          # is rewritten and committed in the store, then CONTEXT.md is rendered.
          #
          # Method cxm.summary.set (cxm summary set). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric] (required; the argument file)
          # @param space [String, Numeric] (the argument [space])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def set(
            file:,
            commit: nil,
            no_commit: nil,
            yes: nil,
            space: nil,
            &
          )
            params = {
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "file" => file,
              "space" => space
            }
            call("cxm.summary.set", params, &)
          end
        end

        # cxm config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of cxm.config.list: a row with the fields file (String, nil), from (String, nil), name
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
          # Method cxm.config.list (cxm config list; aliases: ls). Grant: read. Package: anfs/cxm.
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
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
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
              "pattern" => pattern
            }
            call("cxm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method cxm.config.get (cxm config get). Grant: read. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def get(
            setting:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "setting" => setting
            }
            call("cxm.config.get", params, &)
          end

          # Set settings in cxm.local.env (NAME=VALUE)
          #
          # Method cxm.config.set (cxm config set). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def set(
            assignment:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "assignment" => assignment
            }
            call("cxm.config.set", params, &)
          end

          # Take settings out of cxm.local.env
          #
          # Method cxm.config.unset (cxm config unset). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def unset(
            setting:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "setting" => setting
            }
            call("cxm.config.unset", params, &)
          end
        end
      end
    end
  end
end
