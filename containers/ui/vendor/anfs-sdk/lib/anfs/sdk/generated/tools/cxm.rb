# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the context manager: a space's context, from its records and repos
      #
      # The tool cxm (anfs/cxm). cxm: 0 methods, the groups context, summary, record, config, git.
      class Cxm < ::Anfs::SDK::Tool
        # The cxm context commands
        def context
          @context ||= Context.new(@client)
        end

        # The cxm summary commands
        def summary
          @summary ||= Summary.new(@client)
        end

        # The cxm record commands
        def record
          @record ||= Record.new(@client)
        end

        # The cxm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The cxm git commands
        def git
          @git ||= Git.new(@client)
        end

        # cxm context: 7 methods
        class Context < ::Anfs::SDK::Tool
          # The result of cxm.context.list: a row with the fields context (String, nil), dir (String, nil), due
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

          # The result of cxm.context.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # The spaces with a cxm.context: SPACE SCHEDULE LAST DUE RECORD
          #
          # Every installed space whose space.yml says cxm.context. LAST is its last run
          # here (-: never), DUE whether its schedule says it is due now (cxm gather
          # --due runs those), RECORD its latest record in its document store.
          #
          # Method cxm.context.list (cxm list; aliases: ls). Grant: read. Package: anfs/cxm.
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
            schedule: nil,
            last: nil,
            due: nil,
            record: nil,
            dir: nil,
            store: nil,
            context: nil,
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
              "schedule" => schedule,
              "last" => last,
              "due" => due,
              "record" => record,
              "dir" => dir,
              "store" => store,
              "context" => context,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("cxm.context.list", params, &)
          end

          # A space's context: its definition, its latest record, CONTEXT.md
          #
          # Method cxm.context.show (cxm show). Grant: read. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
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
            _call("cxm.context.show", params, &)
          end

          # The path of a space's CONTEXT.md (--record: its latest record)
          #
          # Method cxm.context.path (cxm path). Grant: read. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param record [Boolean] The latest record in the document store instead
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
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
            _call("cxm.context.path", params, &)
          end

          # Give a space a cxm.context in its space.yml, with the defaults
          #
          # Written into the space's source (where its space.yml is): its cxm: block,
          # at the end of the file (or into the block it has); the rest of the file
          # as it was. It says the line
          # to add to the space's AGENTS.md, and never adds it: people write AGENTS.md.
          #
          # Method cxm.context.create (cxm create; aliases: new). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param schedule [String, Numeric] none (default), every 6h, daily 06:00, weekly mon 06:00 (when)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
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
            _call("cxm.context.create", params, &)
          end

          # Gather a space's facts; a record and CONTEXT.md when they changed
          #
          # The facts of the window (since: before now): the document store's items and
          # decisions, the repos' commits and composition, the events, the reports.
          # A record is written in the store (and committed there) only when its
          # digest differs from the latest's; CONTEXT.md is rendered from it. Every
          # run is an event: context.gathered, changed true or false. --due: only the
          # spaces whose schedule says so (what anfsd runs); -a: every space.
          #
          # Method cxm.context.gather (cxm gather). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every space with a cxm.context
          # @param due [Boolean] Only the spaces whose schedule is due
          # @param dry_run [Boolean] Gather and say what would be written; write nothing
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric, Array<String, Numeric>] (the argument [space...]; space)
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
            _call("cxm.context.gather", params, &)
          end

          # Write CONTEXT.md from the latest record, when it differs
          #
          # Method cxm.context.render (cxm render). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print it; write nothing
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] (the argument [space]; space)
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
            _call("cxm.context.render", params, &)
          end

          # Spaces' cxm.context against what cxm reads
          #
          # Each space named (its path, anfs/marketing, or its last word when one
          # space has it; .: the current directory's), or every installed space with
          # a cxm.context in its space.yml. Each setting is one cxm reads, in its shape
          # (schedule, since, repos, events, composition, reports, max_lines; cxm
          # help contexts): a row a problem, the setting as field. A space named
          # without cxm.context is a skip (cxm create gives it one).
          #
          # Method cxm.context.validate (cxm validate). Grant: read. Package: anfs/cxm.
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
          # @param space [String, Numeric, Array<String, Numeric>] (the argument [space...]; space)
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
            space: nil,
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
              "space" => space
            }
            _call("cxm.context.validate", params, &)
          end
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
            _call("cxm.summary.show", params, &)
          end

          # Write the latest record's summary (a file, or - for stdin)
          #
          # The agent's (agm's, woken by context.gathered), or a person's. The record
          # is rewritten and committed in the store, then CONTEXT.md is rendered.
          #
          # Method cxm.summary.update (cxm summary update; aliases: set). Grant: write. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric] (required; the argument file; file)
          # @param space [String, Numeric] (the argument [space]; space)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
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
            _call("cxm.summary.update", params, &)
          end
        end

        # cxm record: 2 methods
        class Record < ::Anfs::SDK::Tool
          # The result of cxm.record.list: a row with the fields created_at (String, nil), date (String, nil),
          # definition (Hash, nil), description (String, nil), digest (String, nil), facts (Hash, nil), file
          # (String, nil), generated (Hash, nil), id (String, nil), item_ids (Array<String>), kind (String,
          # nil), refs (Array<Object>, nil), space (String, nil), space_id (String, nil), store (String, nil),
          # summary (Hash, nil), summary_by (String, nil), tags (Array<String>), title (String, nil), type
          # (String, nil), verified (Array<Object>, nil), window (Hash, nil).
          ListResult = ::Anfs::SDK::Result.define(
            created_at: nil,
            date: nil,
            definition: nil,
            description: nil,
            digest: nil,
            facts: nil,
            file: nil,
            generated: nil,
            id: nil,
            item_ids: :array,
            kind: nil,
            refs: nil,
            space: nil,
            space_id: nil,
            store: nil,
            summary: nil,
            summary_by: nil,
            tags: :array,
            title: nil,
            type: nil,
            verified: nil,
            window: nil
          )

          # The result of cxm.record.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # A space's records: RECORD DATE SUMMARY
          #
          # Oldest first: each is context/<record>.md in its document store, written when
          # the facts changed. SUMMARY: who wrote its summary (cxm: AGENTS.md's first
          # paragraph). --json: its fields as Quire has them (summary the map as written,
          # summary_by who wrote it), its file.
          #
          # Method cxm.record.list (cxm record list; aliases: ls). Grant: read. Package: anfs/cxm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param summary_by [String, Array<String>] Only the rows whose summary_by matches: globs
          #   (--summary_by=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param created_at [String, Array<String>] Only the rows whose created_at matches: globs
          #   (--created_at=GLOBS)
          # @param item_ids [String, Array<String>] Only the rows whose item_ids matches: globs
          #   (--item_ids=GLOBS)
          # @param generated [String, Array<String>] Only the rows whose generated matches: globs
          #   (--generated=GLOBS)
          # @param verified [String, Array<String>] Only the rows whose verified matches: globs
          #   (--verified=GLOBS)
          # @param tags [String, Array<String>] Only the rows whose tags matches: globs (--tags=GLOBS)
          # @param refs [String, Array<String>] Only the rows whose refs matches: globs (--refs=GLOBS)
          # @param space_id [String, Array<String>] Only the rows whose space_id matches: globs
          #   (--space_id=GLOBS)
          # @param window [String, Array<String>] Only the rows whose window matches: globs (--window=GLOBS)
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
          # @param definition [String, Array<String>] Only the rows whose definition matches: globs
          #   (--definition=GLOBS)
          # @param digest [String, Array<String>] Only the rows whose digest matches: globs (--digest=GLOBS)
          # @param summary [String, Array<String>] Only the rows whose summary matches: globs (--summary=GLOBS)
          # @param facts [String, Array<String>] Only the rows whose facts matches: globs (--facts=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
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
            yes: nil,
            id: nil,
            date: nil,
            summary_by: nil,
            type: nil,
            kind: nil,
            title: nil,
            description: nil,
            created_at: nil,
            item_ids: nil,
            generated: nil,
            verified: nil,
            tags: nil,
            refs: nil,
            space_id: nil,
            window: nil,
            space: nil,
            store: nil,
            definition: nil,
            digest: nil,
            summary: nil,
            facts: nil,
            file: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            space_arg: nil,
            &
          )
            params = {
              "yes" => yes,
              "id" => id,
              "date" => date,
              "summary_by" => summary_by,
              "type" => type,
              "kind" => kind,
              "title" => title,
              "description" => description,
              "created_at" => created_at,
              "item_ids" => item_ids,
              "generated" => generated,
              "verified" => verified,
              "tags" => tags,
              "refs" => refs,
              "space_id" => space_id,
              "window" => window,
              "space" => space,
              "store" => store,
              "definition" => definition,
              "digest" => digest,
              "summary" => summary,
              "facts" => facts,
              "file" => file,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "space_arg" => space_arg
            }
            _call("cxm.record.list", params, &)
          end

          # Spaces' records against Quire's rules for their kind
          #
          # Each record of each space named (as cxm validate takes it), each file named
          # (a record: its path), or every record of every space with a cxm.context: by
          # Quire's document type, its kind context (its fields, the required ones,
          # each value), as core's reflection library reads them. A row a finding, the
          # field as field.
          #
          # Method cxm.record.validate (cxm record validate). Grant: read. Package: anfs/cxm.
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
          # @param space [String, Numeric, Array<String, Numeric>] (the argument [space...]; space)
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
            space: nil,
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
              "space" => space
            }
            _call("cxm.record.validate", params, &)
          end
        end

        # cxm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of cxm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of cxm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
            _call("cxm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method cxm.config.show (cxm config show). Grant: read. Package: anfs/cxm.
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
            _call("cxm.config.show", params, &)
          end

          # Set settings in cxm.local.env (NAME=VALUE)
          #
          # Method cxm.config.update (cxm config update; aliases: set). Grant: write. Package: anfs/cxm.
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
            _call("cxm.config.update", params, &)
          end

          # Take settings out of cxm.local.env
          #
          # Method cxm.config.remove (cxm config remove; aliases: rm). Grant: write. Package: anfs/cxm.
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
            _call("cxm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method cxm.config.validate (cxm config validate). Grant: read. Package: anfs/cxm.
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
            _call("cxm.config.validate", params, &)
          end
        end

        # cxm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The cxm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of cxm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of cxm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method cxm.git.diff (cxm git diff). Grant: read. Package: anfs/cxm.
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
            _call("cxm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method cxm.git.status (cxm git status). Grant: read. Package: anfs/cxm.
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
            _call("cxm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method cxm.git.check (cxm git check). Grant: read. Package: anfs/cxm.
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
            _call("cxm.git.check", params, &)
          end

          # cxm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of cxm.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of cxm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method cxm.git.history.list (cxm git history list; aliases: ls). Grant: read. Package: anfs/cxm.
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
              _call("cxm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method cxm.git.history.show (cxm git history show). Grant: read. Package: anfs/cxm.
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
              _call("cxm.git.history.show", params, &)
            end
          end
        end
      end
    end
  end
end
