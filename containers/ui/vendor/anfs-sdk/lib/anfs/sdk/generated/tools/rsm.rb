# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the report suite manager: a space's reports, from its records and repos
      #
      # The tool rsm (anfs/rsm). rsm: 0 methods, the groups report, definition, entry, fact, activity,
      # config, git.
      class Rsm < ::Anfs::SDK::Tool
        # The rsm report commands
        def report
          @report ||= Report.new(@client)
        end

        # The rsm definition commands
        def definition
          @definition ||= Definition.new(@client)
        end

        # The rsm entry commands
        def entry
          @entry ||= Entry.new(@client)
        end

        # The rsm fact commands
        def fact
          @fact ||= Fact.new(@client)
        end

        # The rsm activity commands
        def activity
          @activity ||= Activity.new(@client)
        end

        # The rsm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The rsm git commands
        def git
          @git ||= Git.new(@client)
        end

        # rsm report: 5 methods
        class Report < ::Anfs::SDK::Tool
          # The result of rsm.report.list: a row with the fields added_item_ids (Array<String>), audience
          # (String, nil), backed_count (Numeric, nil), blocking_count (Numeric, nil), child_report_ids
          # (Array<Object>, nil), claim_accuracy (Numeric, nil), claims_count (Numeric, nil), commits_count
          # (Numeric, nil), coverage (Numeric, nil), created_at (String, nil), decisions_count (Numeric, nil),
          # description (String, nil), docs_accuracy (Numeric, nil), docs_checked (Array<String>), done_item_ids
          # (Array<String>), dropped_item_ids (Array<String>), entry (String, nil), findings (Array<Object>,
          # nil), findings_count (Numeric, nil), generated (Hash, nil), generated_at (String, nil), id (String,
          # nil), item_ids (Array<String>), kind (String, nil), minor_count (Numeric, nil), missed_findings
          # (Array<String>), misses_count (Numeric, nil), name (String, nil), path (String, nil), refs
          # (Array<Object>, nil), report_definition (String, nil), space_id (String, nil), store_id (String,
          # nil), tags (Array<String>), title (String, nil), trailered_count (Numeric, nil), type (String, nil),
          # url (String, nil), verified (Array<Object>, nil), version (String, nil), window_from_at (String,
          # nil), window_from_commits (Hash, nil), window_to_at (String, nil), window_to_commits (Hash, nil).
          ListResult = ::Anfs::SDK::Result.define(
            added_item_ids: :array,
            audience: nil,
            backed_count: nil,
            blocking_count: nil,
            child_report_ids: nil,
            claim_accuracy: nil,
            claims_count: nil,
            commits_count: nil,
            coverage: nil,
            created_at: nil,
            decisions_count: nil,
            description: nil,
            docs_accuracy: nil,
            docs_checked: :array,
            done_item_ids: :array,
            dropped_item_ids: :array,
            entry: nil,
            findings: nil,
            findings_count: nil,
            generated: nil,
            generated_at: nil,
            id: nil,
            item_ids: :array,
            kind: nil,
            minor_count: nil,
            missed_findings: :array,
            misses_count: nil,
            name: nil,
            path: nil,
            refs: nil,
            report_definition: nil,
            space_id: nil,
            store_id: nil,
            tags: :array,
            title: nil,
            trailered_count: nil,
            type: nil,
            url: nil,
            verified: nil,
            version: nil,
            window_from_at: nil,
            window_from_commits: nil,
            window_to_at: nil,
            window_to_commits: nil
          )

          # The result of rsm.report.show: the object with the fields added_item_ids (Array<String>), audience
          # (String, nil), backed_count (Numeric, nil), blocking_count (Numeric, nil), child_report_ids
          # (Array<String>), claim_accuracy (Numeric, nil), claims_count (Numeric, nil), commits_count (Numeric,
          # nil), coverage (Numeric, nil), created_at (String, nil), decisions_count (Numeric, nil), description
          # (String, nil), docs_accuracy (Numeric, nil), docs_checked (Array<String>), done_item_ids
          # (Array<String>), dropped_item_ids (Array<String>), entry (String, nil), findings (Array<Hash>),
          # generated_at (String, nil), id (String, nil), item_ids (Array<String>), minor_count (Numeric, nil),
          # missed_findings (Array<String>), misses_count (Numeric, nil), name (String, nil), path (String,
          # nil), report_definition (String, nil), space_id (String, nil), store_id (String, nil), title
          # (String, nil), trailered_count (Numeric, nil), url (String, nil), window_from_at (String, nil),
          # window_to_at (String, nil).
          #
          # ShowResult::FindingsItem: check (String, nil), detail (String, nil), fix (String, nil), severity
          # (String, nil), subject (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            added_item_ids: :array,
            audience: nil,
            backed_count: nil,
            blocking_count: nil,
            child_report_ids: :array,
            claim_accuracy: nil,
            claims_count: nil,
            commits_count: nil,
            coverage: nil,
            created_at: nil,
            decisions_count: nil,
            description: nil,
            docs_accuracy: nil,
            docs_checked: :array,
            done_item_ids: :array,
            dropped_item_ids: :array,
            entry: nil,
            findings: ::Anfs::SDK::Result.many(
              check: nil,
              detail: nil,
              fix: nil,
              severity: nil,
              subject: nil
            ),
            generated_at: nil,
            id: nil,
            item_ids: :array,
            minor_count: nil,
            missed_findings: :array,
            misses_count: nil,
            name: nil,
            path: nil,
            report_definition: nil,
            space_id: nil,
            store_id: nil,
            title: nil,
            trailered_count: nil,
            url: nil,
            window_from_at: nil,
            window_to_at: nil
          )

          # The result of rsm.report.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # The reports written in the store: REPORT NAME ENTRY FINDINGS COVERAGE
          #
          # Oldest first, by their window's end: REPORT its id (the store's), NAME its
          # definition's title and the day it was written, ENTRY the space.yml entry it
          # ran for, which narrows them, FINDINGS how many. --json has each one's
          # report's fields as Quire has them (its window, counts, scores, findings and
          # items), when it was written (generated_at), path, url and version: the rows
          # of its view over the store's index (dsm record list --view rsm), as dsmd
          # answers them.
          #
          # Method rsm.report.list (rsm list; aliases: ls). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param entry [String, Array<String>] Only the rows whose entry matches: globs (--entry=GLOBS)
          # @param findings_count [String, Array<String>] Only the rows whose findings_count matches: globs
          #   (--findings_count=GLOBS)
          # @param coverage [String, Array<String>] Only the rows whose coverage matches: globs
          #   (--coverage=GLOBS)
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
          # @param report_definition [String, Array<String>] Only the rows whose report_definition matches:
          #   globs (--report_definition=GLOBS)
          # @param space_id [String, Array<String>] Only the rows whose space_id matches: globs
          #   (--space_id=GLOBS)
          # @param store_id [String, Array<String>] Only the rows whose store_id matches: globs
          #   (--store_id=GLOBS)
          # @param audience [String, Array<String>] Only the rows whose audience matches: globs
          #   (--audience=GLOBS)
          # @param window_from_at [String, Array<String>] Only the rows whose window_from_at matches: globs
          #   (--window_from_at=GLOBS)
          # @param window_from_commits [String, Array<String>] Only the rows whose window_from_commits matches:
          #   globs (--window_from_commits=GLOBS)
          # @param window_to_at [String, Array<String>] Only the rows whose window_to_at matches: globs
          #   (--window_to_at=GLOBS)
          # @param window_to_commits [String, Array<String>] Only the rows whose window_to_commits matches:
          #   globs (--window_to_commits=GLOBS)
          # @param done_item_ids [String, Array<String>] Only the rows whose done_item_ids matches: globs
          #   (--done_item_ids=GLOBS)
          # @param dropped_item_ids [String, Array<String>] Only the rows whose dropped_item_ids matches: globs
          #   (--dropped_item_ids=GLOBS)
          # @param added_item_ids [String, Array<String>] Only the rows whose added_item_ids matches: globs
          #   (--added_item_ids=GLOBS)
          # @param decisions_count [String, Array<String>] Only the rows whose decisions_count matches: globs
          #   (--decisions_count=GLOBS)
          # @param claims_count [String, Array<String>] Only the rows whose claims_count matches: globs
          #   (--claims_count=GLOBS)
          # @param backed_count [String, Array<String>] Only the rows whose backed_count matches: globs
          #   (--backed_count=GLOBS)
          # @param commits_count [String, Array<String>] Only the rows whose commits_count matches: globs
          #   (--commits_count=GLOBS)
          # @param trailered_count [String, Array<String>] Only the rows whose trailered_count matches: globs
          #   (--trailered_count=GLOBS)
          # @param blocking_count [String, Array<String>] Only the rows whose blocking_count matches: globs
          #   (--blocking_count=GLOBS)
          # @param minor_count [String, Array<String>] Only the rows whose minor_count matches: globs
          #   (--minor_count=GLOBS)
          # @param findings [String, Array<String>] Only the rows whose findings matches: globs
          #   (--findings=GLOBS)
          # @param missed_findings [String, Array<String>] Only the rows whose missed_findings matches: globs
          #   (--missed_findings=GLOBS)
          # @param claim_accuracy [String, Array<String>] Only the rows whose claim_accuracy matches: globs
          #   (--claim_accuracy=GLOBS)
          # @param docs_accuracy [String, Array<String>] Only the rows whose docs_accuracy matches: globs
          #   (--docs_accuracy=GLOBS)
          # @param misses_count [String, Array<String>] Only the rows whose misses_count matches: globs
          #   (--misses_count=GLOBS)
          # @param docs_checked [String, Array<String>] Only the rows whose docs_checked matches: globs
          #   (--docs_checked=GLOBS)
          # @param child_report_ids [String, Array<String>] Only the rows whose child_report_ids matches: globs
          #   (--child_report_ids=GLOBS)
          # @param generated_at [String, Array<String>] Only the rows whose generated_at matches: globs
          #   (--generated_at=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param entry_arg [String, Numeric] (the argument [entry]; entry)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            store: nil,
            space: nil,
            yes: nil,
            id: nil,
            name: nil,
            entry: nil,
            findings_count: nil,
            coverage: nil,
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
            report_definition: nil,
            space_id: nil,
            store_id: nil,
            audience: nil,
            window_from_at: nil,
            window_from_commits: nil,
            window_to_at: nil,
            window_to_commits: nil,
            done_item_ids: nil,
            dropped_item_ids: nil,
            added_item_ids: nil,
            decisions_count: nil,
            claims_count: nil,
            backed_count: nil,
            commits_count: nil,
            trailered_count: nil,
            blocking_count: nil,
            minor_count: nil,
            findings: nil,
            missed_findings: nil,
            claim_accuracy: nil,
            docs_accuracy: nil,
            misses_count: nil,
            docs_checked: nil,
            child_report_ids: nil,
            generated_at: nil,
            path: nil,
            url: nil,
            version: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            entry_arg: nil,
            &
          )
            params = {
              "store" => store,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "name" => name,
              "entry" => entry,
              "findings_count" => findings_count,
              "coverage" => coverage,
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
              "report_definition" => report_definition,
              "space_id" => space_id,
              "store_id" => store_id,
              "audience" => audience,
              "window_from_at" => window_from_at,
              "window_from_commits" => window_from_commits,
              "window_to_at" => window_to_at,
              "window_to_commits" => window_to_commits,
              "done_item_ids" => done_item_ids,
              "dropped_item_ids" => dropped_item_ids,
              "added_item_ids" => added_item_ids,
              "decisions_count" => decisions_count,
              "claims_count" => claims_count,
              "backed_count" => backed_count,
              "commits_count" => commits_count,
              "trailered_count" => trailered_count,
              "blocking_count" => blocking_count,
              "minor_count" => minor_count,
              "findings" => findings,
              "missed_findings" => missed_findings,
              "claim_accuracy" => claim_accuracy,
              "docs_accuracy" => docs_accuracy,
              "misses_count" => misses_count,
              "docs_checked" => docs_checked,
              "child_report_ids" => child_report_ids,
              "generated_at" => generated_at,
              "path" => path,
              "url" => url,
              "version" => version,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "entry_arg" => entry_arg
            }
            _call("rsm.report.list", params, &)
          end

          # One report: its window, counts, scores, findings and items
          #
          # REPORT is its id (rsm list), or its path. Its fields as written (Quire's
          # document of kind report) and its name, derived: its definition's title and
          # the day it was written, when (generated_at). --json: its fields, path and
          # url.
          #
          # Method rsm.report.show (rsm show). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param report [String, Numeric] (required; the argument report; report)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            report:,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "space" => space,
              "yes" => yes,
              "report" => report
            }
            _call("rsm.report.show", params, &)
          end

          # Write the reports of entries: facts, reconcile, narrative, checks
          #
          # Each since the last of its entry (rsm fact list). The narrative is the command
          # ANFS_RSM_NARRATIVE names (rsm help narrative); with none, rsm writes the counted
          # sections only. Written as a record of the store, reports/<id>-<slug>.md (its
          # id the store's), its front matter the window, the counts, the findings and
          # the scores. Nothing done in the window: nothing written. Exit 1 when it has
          # findings, or is held by them (waits:). --due: the entries whose schedule:
          # says so (what anfsd runs), of the store or, with -a, of every store.
          #
          # Method rsm.report.run (rsm run). Grant: write. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param due [Boolean] Only the entries whose schedule: is due (none given: all of them)
          # @param all [Boolean] With --due: every store dsm finds
          # @param since [String, Numeric] The start (default: where the last report ended) (when)
          # @param until [String, Numeric] The end (default now) (when)
          # @param repos [String, Numeric] Of the space's repos, comma-separated: a name or a clone's path
          #   (default: the entry's repos:) (names)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param dry_run [Boolean] Say the window, the report and the counts; write nothing
          # @param force [Boolean] Replace the report of the entry with the same end
          # @param commit [Boolean] Commit the report in the store (its file only)
          # @param notify [Boolean] Also tell the person (anfs notification send)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param entry [String, Numeric, Array<String, Numeric>] (the argument [entry...]; entry)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            due: nil,
            all: nil,
            since: nil,
            until: nil,
            repos: nil,
            store: nil,
            space: nil,
            dry_run: nil,
            force: nil,
            commit: nil,
            notify: nil,
            yes: nil,
            entry: nil,
            &
          )
            params = {
              "due" => due,
              "all" => all,
              "since" => since,
              "until" => binding.local_variable_get(:until),
              "repos" => repos,
              "store" => store,
              "space" => space,
              "dry_run" => dry_run,
              "force" => force,
              "commit" => commit,
              "notify" => notify,
              "yes" => yes,
              "entry" => entry
            }
            _call("rsm.report.run", params, &)
          end

          # Move the store's reports to Quire 3: type: document, kind: report
          #
          # Each report written type: report (before Quire 3) is written type: document,
          # kind: report (Quire's document type: wim type show document), nothing else
          # changed, through the store (dsm record update). --commit: one commit of
          # their files (Dsm-Item: --item's, else each report's). -n: the plan, nothing
          # written. A store moved already: nothing to do. rsm validate warns of a
          # report not moved, naming this.
          #
          # Method rsm.report.migrate (rsm migrate). Grant: write. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param dry_run [Boolean] The reports it would move; write nothing
          # @param commit [Boolean] Commit the move in the store (the reports' files only)
          # @param item [String, Numeric] The item the move is for (its Dsm-Item:; default each report) (id)
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def migrate(
            store: nil,
            space: nil,
            dry_run: nil,
            commit: nil,
            item: nil,
            message: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "space" => space,
              "dry_run" => dry_run,
              "commit" => commit,
              "item" => item,
              "message" => message,
              "yes" => yes
            }
            _call("rsm.report.migrate", params, &)
          end

          # Written reports' narratives against their window's facts
          #
          # Each report named (its id, or its path), or every one of the store: its
          # entry and window, the facts gathered again for its window, from the store
          # and its repos' history (no network), and the narrative checked as its
          # settings say (checks: trace, internals, percent). A finding is a fail. rsm
          # run checks a draft with the same rules before it writes it.
          #
          # Method rsm.report.validate (rsm validate). Grant: read. Package: anfs/rsm.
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
          # @param report [String, Numeric, Array<String, Numeric>] (the argument [report...]; report)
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
            report: nil,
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
              "report" => report
            }
            _call("rsm.report.validate", params, &)
          end
        end

        # rsm definition: 3 methods
        class Definition < ::Anfs::SDK::Tool
          # The result of rsm.definition.list: a row with the fields audience (String, nil), definition (String,
          # nil), description (String, nil), path (String, nil), shadowed (Boolean, nil).
          ListResult = ::Anfs::SDK::Result.define(
            audience: nil,
            definition: nil,
            description: nil,
            path: nil,
            shadowed: nil
          )

          # The result of rsm.definition.show: the object with the fields appendix (String, nil), audience
          # (String, nil), checks (Array<String>), definition (String, nil), description (String, nil), path
          # (String, nil), reads (Array<String>), severity (Hash), shadows (Array<String>), since (String, nil),
          # source (String, nil), title (String, nil), waits (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            appendix: nil,
            audience: nil,
            checks: :array,
            definition: nil,
            description: nil,
            path: nil,
            reads: :array,
            severity: nil,
            shadows: :array,
            since: nil,
            source: nil,
            title: nil,
            waits: nil
          )

          # The result of rsm.definition.validate: a row with the fields detail (String, nil), field (String,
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

          # The report definitions in the sources
          #
          # Each is a source's report-definitions/<name>/report.md; the same name in two
          # sources: the higher-priority one is the definition, the other shadowed
          # (--json: shadowed true). rsm definition show <definition> has its settings.
          #
          # Method rsm.definition.list (rsm definition list; aliases: ls). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param definition [String, Array<String>] Only the rows whose definition matches: globs
          #   (--definition=GLOBS)
          # @param audience [String, Array<String>] Only the rows whose audience matches: globs
          #   (--audience=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param shadowed [String, Array<String>] Only the rows whose shadowed matches: globs
          #   (--shadowed=GLOBS)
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
            definition: nil,
            audience: nil,
            description: nil,
            path: nil,
            shadowed: nil,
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
              "definition" => definition,
              "audience" => audience,
              "description" => description,
              "path" => path,
              "shadowed" => shadowed,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("rsm.definition.list", params, &)
          end

          # One report definition: its settings and where it is
          #
          # Method rsm.definition.show (rsm definition show). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param definition [String, Numeric] (required; the argument definition; definition)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            definition:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "definition" => definition
            }
            _call("rsm.definition.show", params, &)
          end

          # Report definitions against their rules: those named, or every one
          #
          # Each definition named (a name, <source>/<name>, or its directory: a path),
          # or every one in the sources: its report.md's front matter, what rsm reads
          # of it. Fails: a bad name, front matter that is not YAML, a setting that is
          # not one rsm reads (reads, checks, waits, appendix, severity, since,
          # schedule: rsm help reports), a value of the wrong type. Warns: a key rsm
          # does not read, no description, no body. --staged, --at: as git's index or
          # a commit holds them. Static.
          #
          # Method rsm.definition.validate (rsm definition validate). Grant: read. Package: anfs/rsm.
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
          # @param definition [String, Numeric, Array<String, Numeric>] (the argument [definition...];
          #   definition)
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
            definition: nil,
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
              "definition" => definition
            }
            _call("rsm.definition.validate", params, &)
          end
        end

        # rsm entry: 1 method
        class Entry < ::Anfs::SDK::Tool
          # The result of rsm.entry.list: a row with the fields audience (String, nil), definition (String,
          # nil), entry (String, nil), last (String, nil), last_report (String, nil), reads (Array<String>),
          # repos (Array<String>), schedule (String, nil), subspaces (Array<String>).
          ListResult = ::Anfs::SDK::Result.define(
            audience: nil,
            definition: nil,
            entry: nil,
            last: nil,
            last_report: nil,
            reads: :array,
            repos: :array,
            schedule: nil,
            subspaces: :array
          )

          # The reports a space runs: ENTRY DEFINITION AUDIENCE READS LAST
          #
          # The store's space.yml's rsm.reports entries, each a definition with its
          # settings given again; LAST is where its last report ended (-: none yet).
          # The store: --store's or --space's, else the current directory's.
          #
          # Method rsm.entry.list (rsm entry list; aliases: ls). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param entry [String, Array<String>] Only the rows whose entry matches: globs (--entry=GLOBS)
          # @param definition [String, Array<String>] Only the rows whose definition matches: globs
          #   (--definition=GLOBS)
          # @param audience [String, Array<String>] Only the rows whose audience matches: globs
          #   (--audience=GLOBS)
          # @param reads [String, Array<String>] Only the rows whose reads matches: globs (--reads=GLOBS)
          # @param last [String, Array<String>] Only the rows whose last matches: globs (--last=GLOBS)
          # @param last_report [String, Array<String>] Only the rows whose last_report matches: globs
          #   (--last_report=GLOBS)
          # @param repos [String, Array<String>] Only the rows whose repos matches: globs (--repos=GLOBS)
          # @param subspaces [String, Array<String>] Only the rows whose subspaces matches: globs
          #   (--subspaces=GLOBS)
          # @param schedule [String, Array<String>] Only the rows whose schedule matches: globs
          #   (--schedule=GLOBS)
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
            store: nil,
            space: nil,
            yes: nil,
            entry: nil,
            definition: nil,
            audience: nil,
            reads: nil,
            last: nil,
            last_report: nil,
            repos: nil,
            subspaces: nil,
            schedule: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            pattern: nil,
            &
          )
            params = {
              "store" => store,
              "space" => space,
              "yes" => yes,
              "entry" => entry,
              "definition" => definition,
              "audience" => audience,
              "reads" => reads,
              "last" => last,
              "last_report" => last_report,
              "repos" => repos,
              "subspaces" => subspaces,
              "schedule" => schedule,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("rsm.entry.list", params, &)
          end
        end

        # rsm fact: 1 method
        class Fact < ::Anfs::SDK::Tool
          # The facts of an entry's window, gathered with no AI
          #
          # What its report would state: the claims, the evidence and the reconcile's
          # findings and scores. The window starts where the entry's last report ended
          # (else its since: setting) and ends now. --json: what the narrative gets.
          #
          # Method rsm.fact.list (rsm fact list; aliases: ls). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] The start: 2026-12-15, '2026-12-15 13:05 +08', 2d (when)
          # @param until [String, Numeric] The end (default now) (when)
          # @param repos [String, Numeric] Of the space's repos, comma-separated: a name or a clone's path
          #   (default: the entry's repos:) (names)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param entry [String, Numeric] (required; the argument entry; entry)
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            entry:,
            since: nil,
            until: nil,
            repos: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "since" => since,
              "until" => binding.local_variable_get(:until),
              "repos" => repos,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "entry" => entry
            }
            _call("rsm.fact.list", params, &)
          end
        end

        # rsm activity: 1 method
        class Activity < ::Anfs::SDK::Tool
          # What a space did in a window, with no entry and no reconcile
          #
          # The facts rsm gathers for a report, of the whole space: its repos'
          # commits grouped by their Dsm-Item: trailer, versions, branches not merged,
          # the store's items done, dropped and added, decisions, documents, what
          # waits on the owner, and the event log's. For other tools (cxm): --json.
          # The window: --since (default 7d) to --until (default now).
          #
          # Method rsm.activity.show (rsm activity show). Grant: read. Package: anfs/rsm.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] The start (default 7d): 2026-12-15, 2d (when)
          # @param until [String, Numeric] The end (default now) (when)
          # @param repos [String, Numeric] Of the space's repos, comma-separated (default all) (names)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            since: nil,
            until: nil,
            repos: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "since" => since,
              "until" => binding.local_variable_get(:until),
              "repos" => repos,
              "store" => store,
              "space" => space,
              "yes" => yes
            }
            _call("rsm.activity.show", params, &)
          end
        end

        # rsm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of rsm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of rsm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # Method rsm.config.list (rsm config list; aliases: ls). Grant: read. Package: anfs/rsm.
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
            _call("rsm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method rsm.config.show (rsm config show). Grant: read. Package: anfs/rsm.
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
            _call("rsm.config.show", params, &)
          end

          # Set settings in rsm.local.env (NAME=VALUE)
          #
          # Method rsm.config.update (rsm config update; aliases: set). Grant: write. Package: anfs/rsm.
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
            _call("rsm.config.update", params, &)
          end

          # Take settings out of rsm.local.env
          #
          # Method rsm.config.remove (rsm config remove; aliases: rm). Grant: write. Package: anfs/rsm.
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
            _call("rsm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method rsm.config.validate (rsm config validate). Grant: read. Package: anfs/rsm.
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
            _call("rsm.config.validate", params, &)
          end
        end

        # rsm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The rsm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of rsm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of rsm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method rsm.git.diff (rsm git diff). Grant: read. Package: anfs/rsm.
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
            _call("rsm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method rsm.git.status (rsm git status). Grant: read. Package: anfs/rsm.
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
            _call("rsm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method rsm.git.check (rsm git check). Grant: read. Package: anfs/rsm.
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
            _call("rsm.git.check", params, &)
          end

          # rsm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of rsm.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of rsm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method rsm.git.history.list (rsm git history list; aliases: ls). Grant: read. Package: anfs/rsm.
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
              _call("rsm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method rsm.git.history.show (rsm git history show). Grant: read. Package: anfs/rsm.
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
              _call("rsm.git.history.show", params, &)
            end
          end
        end
      end
    end
  end
end
