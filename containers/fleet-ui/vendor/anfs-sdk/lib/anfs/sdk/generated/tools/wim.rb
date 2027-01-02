# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the work item manager: a document store's items and units, their progress and graph
      #
      # The tool wim (anfs/wim). wim: 4 methods, the groups item, graph, stats, type, log, git, unit,
      # config.
      class Wim < ::Anfs::SDK::Tool
        # The wim item commands
        def item
          @item ||= Item.new(@client)
        end

        # The wim graph commands
        def graph
          @graph ||= Graph.new(@client)
        end

        # The wim stats commands
        def stats
          @stats ||= Stats.new(@client)
        end

        # The wim type commands
        def type
          @type ||= Type.new(@client)
        end

        # The wim log commands
        def log
          @log ||= Log.new(@client)
        end

        # The wim git commands
        def git
          @git ||= Git.new(@client)
        end

        # The wim unit commands
        def unit
          @unit ||= Unit.new(@client)
        end

        # The wim config commands
        def config
          @config ||= Config.new(@client)
        end

        # The result of wim.validate: a row with the fields detail (String, nil), field (String, nil), file
        # (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String, nil),
        # thing (String, nil), tool (String, nil).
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

        # The items waiting on the person in many stores, in one call: STORE WAITING
        #
        # For each store given (--store, once per store): the items waiting on the
        # person (needs: person, not done or dropped), as a count and its first
        # --limit rows (the questions and notices are dsm count's). --json: an array,
        # a store each, in the order asked: repo, store, waiting ({count, rows}: id,
        # title, created, priority, unit), the oldest first. A store that cannot be
        # read is {repo, error}; the others are still counted.
        #
        # Method wim.count (wim count). Grant: read. Package: anfs/wim.
        # Experimental: it may change or go in any release.
        #
        # @param store [String, Numeric, Array<String, Numeric>] One store each (its id, wsm repository id or
        #   label) (store; repeatable)
        # @param limit [String, Numeric] The first n rows of each list (default 5; 0: counts only) (n)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def count(
          store: nil,
          limit: nil,
          yes: nil,
          &
        )
          params = {
            "store" => store && Array(store),
            "limit" => limit,
            "yes" => yes
          }
          _call("wim.count", params, &)
        end

        # Rewrite the generated parts of the units: each one's list of its items
        #
        # Method wim.render (wim render). Grant: write. Package: anfs/wim.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say which units would change; write nothing
        # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
        # @param space [String, Numeric] The source: this wsm space's document store (id)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param dir [String, Numeric] (the argument [dir]; dir)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def render(
          dry_run: nil,
          store: nil,
          space: nil,
          yes: nil,
          dir: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "store" => store,
            "space" => space,
            "yes" => yes,
            "dir" => dir
          }
          _call("wim.render", params, &)
        end

        # Move the store's units to Quire 3: type: document, kind: unit
        #
        # Each unit written type: unit (before Quire 3) is written type: document,
        # kind: unit (Quire's document: wim type show document), nothing else
        # changed; one commit (Dsm-Item: --item's, else each unit's), or none with
        # --no-commit. A unit that cannot be written is said and the rest moved; the
        # store's index is brought current once, after (its failure said, the move
        # kept); the commit takes the units an earlier run moved and left uncommitted.
        # -n: the plan, nothing written. A store moved already: nothing to do. wim
        # validate fails a unit not moved, naming this.
        #
        # Method wim.migrate (wim migrate). Grant: write. Package: anfs/wim.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] The units it would move; write nothing
        # @param item [String, Numeric] The item the move is for (its Dsm-Item:; default each unit) (id)
        # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
        # @param no_commit [Boolean] Write the file; commit nothing
        # @param message [String, Numeric] The commit's subject (default: what changed) (text)
        # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
        #   trailer) (text; repeatable)
        # @param space [String, Numeric] The source: this wsm space's document store (id)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param dir [String, Numeric] (the argument [dir]; dir)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def migrate(
          dry_run: nil,
          item: nil,
          store: nil,
          no_commit: nil,
          message: nil,
          trailer: nil,
          space: nil,
          yes: nil,
          dir: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "item" => item,
            "store" => store,
            "no_commit" => no_commit,
            "message" => message,
            "trailer" => trailer && Array(trailer),
            "space" => space,
            "yes" => yes,
            "dir" => dir
          }
          _call("wim.migrate", params, &)
        end

        # The work's rules over a store: items, units, catalogs, the graph
        #
        # The rules of FORMAT.md that are the work's (its [lint: <rule>] marks, each
        # a RULE) over the store: DIR, --store's or --space's, else the current
        # directory's: each item's and unit's own, the units' lists of items, the
        # feature catalogs, tags, blocked_by_ids (refs, cycles), the units' decisions, needs:
        # and its marker, and with the store's repos done items whose commits are not
        # merged. The store's own rules (its files, ids, links, refs, documents, the
        # register, the glossaries) are dsm validate's. THING is the file (file and
        # line in --json), STATUS fail (an error), warn (a warning) or ok: a clean
        # store's row. Exit 1 on a fail (--strict: a warn too).
        #
        # Method wim.validate (wim validate). Grant: read. Package: anfs/wim.
        # Experimental: it may change or go in any release.
        #
        # @param all [Boolean] Every row, the ok ones too
        # @param strict [Boolean] A warning fails too (exit 1)
        # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
        # @param space [String, Numeric] The store: this wsm space's document store (id)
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
        # @param dir [String, Numeric] (the argument [dir]; dir)
        # @return [Array<ValidateResult>, Anfs::SDK::Page] a row each: the fields are ValidateResult's; given
        # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def validate(
          all: nil,
          strict: nil,
          store: nil,
          space: nil,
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
          dir: nil,
          &
        )
          params = {
            "all" => all,
            "strict" => strict,
            "store" => store,
            "space" => space,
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
            "dir" => dir
          }
          _call("wim.validate", params, &)
        end

        # wim item: 5 methods
        class Item < ::Anfs::SDK::Tool
          # The result of wim.item.list: a row with the fields area (String, nil), blocked (Boolean, nil),
          # blocked_by_ids (Array<String>), blocks (Array<String>), branches (Array<String>), by (String, nil),
          # closed_at (String, nil), commits (Array<String>), created_at (String, nil), date (String, nil),
          # deferred (Boolean, nil), depth (Numeric, nil), description (String, nil), done (String, nil),
          # done_tasks_count (Numeric, nil), effective_epic_id (String, nil), epic_id (String, nil),
          # external_blocked_by (Array<Object>, nil), generated (Hash, nil), id (String, nil), item_id (String,
          # nil), item_ids (Array<String>), items (String, nil), kind (String, nil), line (Numeric, nil), merged
          # (Numeric, nil), n (Numeric, nil), name (String, nil), needs (String, nil), needs_at (Numeric, nil),
          # needs_line (String, nil), objective (String, nil), open (String, nil), p (String, nil), parent_id
          # (String, nil), part_id (String, nil), path (String, nil), priority (Numeric, nil), progress (String,
          # nil), ref (String, nil), refs (Array<Object>, nil), repo_names (Array<String>), rollup_count
          # (Numeric, nil), rollup_done_count (Numeric, nil), slug (String, nil), state (String, nil), status
          # (String, nil), store (String, nil), superseded_by (Array<String>), supersedes (Array<String>), tags
          # (Array<String>), tasks_count (Numeric, nil), title (String, nil), type (String, nil), unblocks_count
          # (Numeric, nil), unit_id (String, nil), unmerged (Numeric, nil), url (String, nil), verified
          # (Array<Object>, nil), version (String, nil), what (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            area: nil,
            blocked: nil,
            blocked_by_ids: :array,
            blocks: :array,
            branches: :array,
            by: nil,
            closed_at: nil,
            commits: :array,
            created_at: nil,
            date: nil,
            deferred: nil,
            depth: nil,
            description: nil,
            done: nil,
            done_tasks_count: nil,
            effective_epic_id: nil,
            epic_id: nil,
            external_blocked_by: nil,
            generated: nil,
            id: nil,
            item_id: nil,
            item_ids: :array,
            items: nil,
            kind: nil,
            line: nil,
            merged: nil,
            n: nil,
            name: nil,
            needs: nil,
            needs_at: nil,
            needs_line: nil,
            objective: nil,
            open: nil,
            p: nil,
            parent_id: nil,
            part_id: nil,
            path: nil,
            priority: nil,
            progress: nil,
            ref: nil,
            refs: nil,
            repo_names: :array,
            rollup_count: nil,
            rollup_done_count: nil,
            slug: nil,
            state: nil,
            status: nil,
            store: nil,
            superseded_by: :array,
            supersedes: :array,
            tags: :array,
            tasks_count: nil,
            title: nil,
            type: nil,
            unblocks_count: nil,
            unit_id: nil,
            unmerged: nil,
            url: nil,
            verified: nil,
            version: nil,
            what: nil
          )
          ListResult.kinds = {
            "decision" => %w[
              id date status unit_id title type kind description created_at item_ids generated
              verified tags refs ref by supersedes path line superseded_by part_id
            ].freeze,
            "feature" => %w[
              item_id unit_id n priority state progress title area type kind id description
              created_at item_ids generated verified tags refs slug what ref deferred done p
              path line
            ].freeze,
            "item" => %w[
              id name kind state progress unit_id title type epic_id parent_id blocked_by_ids
              external_blocked_by needs created_at closed_at repo_names objective priority
              refs generated verified tags status path needs_line needs_at blocks merged
              unmerged branches commits done_tasks_count tasks_count url store blocked depth
              unblocks_count version effective_epic_id rollup_count rollup_done_count
            ].freeze,
            "unit" => %w[
              id state items open done objective type kind name title description created_at
              generated verified tags refs path url
            ].freeze
          }.freeze

          # The result of wim.item.show: the object with the fields attached_to (String, nil), backlinks
          # (Array<Hash>), blocked (Boolean, nil), blocked_by_ids (Array<String>), blocks (Array<String>), body
          # (String, nil), branches (Array<String>), catalog (String, nil), children (Array<String>), closed_at
          # (String, nil), commit_log (Array<Hash>), commits (Array<String>), created_at (String, nil),
          # decision_ids (Array<String>), decision_makers (String, nil), depth (Numeric, nil), description
          # (String, nil), documents (Array<Hash>), done_tasks_count (Numeric, nil), effective_epic_id (String,
          # nil), epic_id (String, nil), features (Array<Hash>), fields (Hash), files (Array<String>), frozen
          # (Boolean, nil), generated (String, nil), id (String, nil), items (Array<String>), justifies
          # (Array<String>), kind (String, nil), linked_from (Array<String>), links_to (Array<String>), merged
          # (Numeric, nil), name (String, nil), needs (String, nil), needs_at (Numeric, nil), needs_line
          # (String, nil), parent_id (String, nil), path (String, nil), priority (Numeric, nil), progress
          # (String, nil), refs (Array<Hash>), repo_names (Array<String>), rollup_count (Numeric, nil),
          # rollup_done_count (Numeric, nil), sections (Hash), state (String, nil), status (String, nil),
          # superseded_by (Array<String>), superseded_ids (Array<String>), tags (Array<String>), tasks_count
          # (Numeric, nil), title (String, nil), type (String, nil), unblocks_count (Numeric, nil), unit_id
          # (String, nil), unmerged (Numeric, nil), updated (String, nil), url (String, nil), verified (String,
          # nil), version (String, nil).
          #
          # ShowResult::BacklinksItem: id (String, nil), path (String, nil), repo (String, nil), state (String,
          # nil), store (String, nil), store_id (String, nil), title (String, nil), type (String, nil), url
          # (String, nil), via (String, nil).
          #
          # ShowResult::CommitLogItem: merged (Boolean, nil), repo (String, nil), sha (String, nil), subject
          # (String, nil).
          #
          # ShowResult::DocumentsItem: attached_to (String, nil), created_at (String, nil), description (String,
          # nil), kind (String, nil), path (String, nil), relation (String, nil), status (String, nil), title
          # (String, nil).
          #
          # ShowResult::FeaturesItem: feature (String, nil), item (String, nil), priority (String, nil),
          # progress (String, nil), slug (String, nil), state (String, nil).
          #
          # ShowResult::Fields: blocked_by_ids (Array<String>), closed_at (String), created_at (String), epic_id
          # (String), external_blocked_by (Array<Hash>), generated (Hash), id (String), kind (String), name
          # (String), needs (Object), objective (String), parent_id (String), priority (Integer), refs
          # (Array<Hash, String>), repo_names (Array<String>), state (String), status (String), tags
          # (Array<String>), title (String), type (String), unit_id (String), verified (Array<Hash>).
          #
          # ShowResult::Fields::ExternalBlockedByItem: record_id (String), store_id (String).
          #
          # ShowResult::Fields::Generated: at (String), by (String).
          #
          # ShowResult::Fields::VerifiedItem: at (String), by (String).
          #
          # ShowResult::RefsItem: ambiguous (Boolean, nil), id (String, nil), path (String, nil), repo (String,
          # nil), resolved (Boolean, nil), state (String, nil), store (String, nil), store_id (String, nil),
          # title (String, nil), type (String, nil), url (String, nil), via (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            attached_to: nil,
            backlinks: ::Anfs::SDK::Result.many(
              id: nil,
              path: nil,
              repo: nil,
              state: nil,
              store: nil,
              store_id: nil,
              title: nil,
              type: nil,
              url: nil,
              via: nil
            ),
            blocked: nil,
            blocked_by_ids: :array,
            blocks: :array,
            body: nil,
            branches: :array,
            catalog: nil,
            children: :array,
            closed_at: nil,
            commit_log: ::Anfs::SDK::Result.many(
              merged: nil,
              repo: nil,
              sha: nil,
              subject: nil
            ),
            commits: :array,
            created_at: nil,
            decision_ids: :array,
            decision_makers: nil,
            depth: nil,
            description: nil,
            documents: ::Anfs::SDK::Result.many(
              attached_to: nil,
              created_at: nil,
              description: nil,
              kind: nil,
              path: nil,
              relation: nil,
              status: nil,
              title: nil
            ),
            done_tasks_count: nil,
            effective_epic_id: nil,
            epic_id: nil,
            features: ::Anfs::SDK::Result.many(
              feature: nil,
              item: nil,
              priority: nil,
              progress: nil,
              slug: nil,
              state: nil
            ),
            fields: ::Anfs::SDK::Result.one(
              blocked_by_ids: :array,
              closed_at: nil,
              created_at: nil,
              epic_id: nil,
              external_blocked_by: ::Anfs::SDK::Result.many(
                record_id: nil,
                store_id: nil
              ),
              generated: ::Anfs::SDK::Result.one(
                at: nil,
                by: nil
              ),
              id: nil,
              kind: nil,
              name: nil,
              needs: nil,
              objective: nil,
              parent_id: nil,
              priority: nil,
              refs: :array,
              repo_names: :array,
              state: nil,
              status: nil,
              tags: :array,
              title: nil,
              type: nil,
              unit_id: nil,
              verified: ::Anfs::SDK::Result.many(
                at: nil,
                by: nil
              )
            ),
            files: :array,
            frozen: nil,
            generated: nil,
            id: nil,
            items: :array,
            justifies: :array,
            kind: nil,
            linked_from: :array,
            links_to: :array,
            merged: nil,
            name: nil,
            needs: nil,
            needs_at: nil,
            needs_line: nil,
            parent_id: nil,
            path: nil,
            priority: nil,
            progress: nil,
            refs: ::Anfs::SDK::Result.many(
              ambiguous: nil,
              id: nil,
              path: nil,
              repo: nil,
              resolved: nil,
              state: nil,
              store: nil,
              store_id: nil,
              title: nil,
              type: nil,
              url: nil,
              via: nil
            ),
            repo_names: :array,
            rollup_count: nil,
            rollup_done_count: nil,
            sections: nil,
            state: nil,
            status: nil,
            superseded_by: :array,
            superseded_ids: :array,
            tags: :array,
            tasks_count: nil,
            title: nil,
            type: nil,
            unblocks_count: nil,
            unit_id: nil,
            unmerged: nil,
            updated: nil,
            url: nil,
            verified: nil,
            version: nil
          )

          # The result of wim.item.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # A document store's records: ITEM NAME KIND STATE PROGRESS UNIT TITLE
          #
          # The store is DIR, --store's or --space's, else the current directory's (FORMAT.md).
          # Its items, or with --kind the records of a kind of Quire's document that wim
          # keeps, each with its kind's columns: unit (UNIT STATE ITEMS OPEN DONE
          # OBJECTIVE; OPEN the items draft or ready, DONE done or dropped), feature (a
          # unit's catalog, a row per feature in build order, FORMAT.md 2.7: ITEM UNIT
          # RANK PRIORITY STATE PROGRESS FEATURE AREA; --unit one unit's) or decision
          # (the units' ### D<n>., newest first: DECISION DATE STATUS UNIT TITLE; ref
          # <its file>#d<n>; the ADRs are dsm decision list's). An item's NAME is
          # the word it is said by (FORMAT.md 2.4); STATE is written; PROGRESS is what
          # git says (repo_names:, else the space's tree): active, merged, or -; an
          # epic's are derived from the items under it: PROGRESS n/m done or dropped,
          # STATE done when all are. Filter by any key, a comma list each: --state
          # ready,draft --needs person --unit dsm, --epic_id falcon (an epic's items, its
          # subtasks' too: effective_epic_id); --sort=priority, --columns. --json has every
          # key (blocked, depth, unblocks_count, blocks: FORMAT.md 7.1; url; rollup_count,
          # rollup_done_count; version, update --if's). --up: the stores above too, STORE
          # after ID; --at: as a commit held them (items and units).
          #
          # Method wim.item.list (wim list; aliases: ls). Grant: read. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param unblocked [Boolean] What can start: its last open state, nothing in its way
          # @param blocked_by [String, Numeric] Only those blocked by one of these (blocked_by_ids; globs) (ids)
          # @param up [Boolean] The stores above it too, to the top (each row's store)
          # @param at [String, Numeric] The records at the store's commit rev (no progress) (rev)
          # @param store [String, Numeric] From anywhere: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param progress [String, Array<String>] Only the rows whose progress matches: globs
          #   (--progress=GLOBS)
          # @param unit_id [String, Array<String>] Only the rows whose unit_id matches: globs (--unit_id=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param epic_id [String, Array<String>] Only the rows whose epic_id matches: globs (--epic_id=GLOBS)
          # @param parent_id [String, Array<String>] Only the rows whose parent_id matches: globs
          #   (--parent_id=GLOBS)
          # @param blocked_by_ids [String, Array<String>] Only the rows whose blocked_by_ids matches: globs
          #   (--blocked_by_ids=GLOBS)
          # @param external_blocked_by [String, Array<String>] Only the rows whose external_blocked_by matches:
          #   globs (--external_blocked_by=GLOBS)
          # @param needs [String, Array<String>] Only the rows whose needs matches: globs (--needs=GLOBS)
          # @param created_at [String, Array<String>] Only the rows whose created_at matches: globs
          #   (--created_at=GLOBS)
          # @param closed_at [String, Array<String>] Only the rows whose closed_at matches: globs
          #   (--closed_at=GLOBS)
          # @param repo_names [String, Array<String>] Only the rows whose repo_names matches: globs
          #   (--repo_names=GLOBS)
          # @param objective [String, Array<String>] Only the rows whose objective matches: globs
          #   (--objective=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param refs [String, Array<String>] Only the rows whose refs matches: globs (--refs=GLOBS)
          # @param generated [String, Array<String>] Only the rows whose generated matches: globs
          #   (--generated=GLOBS)
          # @param verified [String, Array<String>] Only the rows whose verified matches: globs
          #   (--verified=GLOBS)
          # @param tags [String, Array<String>] Only the rows whose tags matches: globs (--tags=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param needs_line [String, Array<String>] Only the rows whose needs_line matches: globs
          #   (--needs_line=GLOBS)
          # @param needs_at [String, Array<String>] Only the rows whose needs_at matches: globs
          #   (--needs_at=GLOBS)
          # @param blocks [String, Array<String>] Only the rows whose blocks matches: globs (--blocks=GLOBS)
          # @param merged [String, Array<String>] Only the rows whose merged matches: globs (--merged=GLOBS)
          # @param unmerged [String, Array<String>] Only the rows whose unmerged matches: globs
          #   (--unmerged=GLOBS)
          # @param branches [String, Array<String>] Only the rows whose branches matches: globs
          #   (--branches=GLOBS)
          # @param commits [String, Array<String>] Only the rows whose commits matches: globs (--commits=GLOBS)
          # @param done_tasks_count [String, Array<String>] Only the rows whose done_tasks_count matches: globs
          #   (--done_tasks_count=GLOBS)
          # @param tasks_count [String, Array<String>] Only the rows whose tasks_count matches: globs
          #   (--tasks_count=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param blocked [String, Array<String>] Only the rows whose blocked matches: globs (--blocked=GLOBS)
          # @param depth [String, Array<String>] Only the rows whose depth matches: globs (--depth=GLOBS)
          # @param unblocks_count [String, Array<String>] Only the rows whose unblocks_count matches: globs
          #   (--unblocks_count=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param effective_epic_id [String, Array<String>] Only the rows whose effective_epic_id matches:
          #   globs (--effective_epic_id=GLOBS)
          # @param rollup_count [String, Array<String>] Only the rows whose rollup_count matches: globs
          #   (--rollup_count=GLOBS)
          # @param rollup_done_count [String, Array<String>] Only the rows whose rollup_done_count matches:
          #   globs (--rollup_done_count=GLOBS)
          # @param items [String, Array<String>] Only the rows whose items matches: globs (--items=GLOBS)
          # @param open [String, Array<String>] Only the rows whose open matches: globs (--open=GLOBS)
          # @param done [String, Array<String>] Only the rows whose done matches: globs (--done=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param item_id [String, Array<String>] Only the rows whose item_id matches: globs (--item_id=GLOBS)
          # @param n [String, Array<String>] Only the rows whose n matches: globs (--n=GLOBS)
          # @param area [String, Array<String>] Only the rows whose area matches: globs (--area=GLOBS)
          # @param item_ids [String, Array<String>] Only the rows whose item_ids matches: globs
          #   (--item_ids=GLOBS)
          # @param slug [String, Array<String>] Only the rows whose slug matches: globs (--slug=GLOBS)
          # @param what [String, Array<String>] Only the rows whose what matches: globs (--what=GLOBS)
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param deferred [String, Array<String>] Only the rows whose deferred matches: globs
          #   (--deferred=GLOBS)
          # @param p [String, Array<String>] Only the rows whose p matches: globs (--p=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param supersedes [String, Array<String>] Only the rows whose supersedes matches: globs
          #   (--supersedes=GLOBS)
          # @param superseded_by [String, Array<String>] Only the rows whose superseded_by matches: globs
          #   (--superseded_by=GLOBS)
          # @param part_id [String, Array<String>] Only the rows whose part_id matches: globs (--part_id=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param dir [String, Numeric] (the argument [dir]; dir)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            unblocked: nil,
            blocked_by: nil,
            up: nil,
            at: nil,
            store: nil,
            space: nil,
            yes: nil,
            id: nil,
            name: nil,
            kind: nil,
            state: nil,
            progress: nil,
            unit_id: nil,
            title: nil,
            type: nil,
            epic_id: nil,
            parent_id: nil,
            blocked_by_ids: nil,
            external_blocked_by: nil,
            needs: nil,
            created_at: nil,
            closed_at: nil,
            repo_names: nil,
            objective: nil,
            priority: nil,
            refs: nil,
            generated: nil,
            verified: nil,
            tags: nil,
            status: nil,
            path: nil,
            needs_line: nil,
            needs_at: nil,
            blocks: nil,
            merged: nil,
            unmerged: nil,
            branches: nil,
            commits: nil,
            done_tasks_count: nil,
            tasks_count: nil,
            url: nil,
            blocked: nil,
            depth: nil,
            unblocks_count: nil,
            version: nil,
            effective_epic_id: nil,
            rollup_count: nil,
            rollup_done_count: nil,
            items: nil,
            open: nil,
            done: nil,
            description: nil,
            item_id: nil,
            n: nil,
            area: nil,
            item_ids: nil,
            slug: nil,
            what: nil,
            ref: nil,
            deferred: nil,
            p: nil,
            line: nil,
            date: nil,
            by: nil,
            supersedes: nil,
            superseded_by: nil,
            part_id: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            dir: nil,
            &
          )
            params = {
              "unblocked" => unblocked,
              "blocked_by" => blocked_by,
              "up" => up,
              "at" => at,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "name" => name,
              "kind" => kind,
              "state" => state,
              "progress" => progress,
              "unit_id" => unit_id,
              "title" => title,
              "type" => type,
              "epic_id" => epic_id,
              "parent_id" => parent_id,
              "blocked_by_ids" => blocked_by_ids,
              "external_blocked_by" => external_blocked_by,
              "needs" => needs,
              "created_at" => created_at,
              "closed_at" => closed_at,
              "repo_names" => repo_names,
              "objective" => objective,
              "priority" => priority,
              "refs" => refs,
              "generated" => generated,
              "verified" => verified,
              "tags" => tags,
              "status" => status,
              "path" => path,
              "needs_line" => needs_line,
              "needs_at" => needs_at,
              "blocks" => blocks,
              "merged" => merged,
              "unmerged" => unmerged,
              "branches" => branches,
              "commits" => commits,
              "done_tasks_count" => done_tasks_count,
              "tasks_count" => tasks_count,
              "url" => url,
              "blocked" => blocked,
              "depth" => depth,
              "unblocks_count" => unblocks_count,
              "version" => version,
              "effective_epic_id" => effective_epic_id,
              "rollup_count" => rollup_count,
              "rollup_done_count" => rollup_done_count,
              "items" => items,
              "open" => open,
              "done" => done,
              "description" => description,
              "item_id" => item_id,
              "n" => n,
              "area" => area,
              "item_ids" => item_ids,
              "slug" => slug,
              "what" => what,
              "ref" => ref,
              "deferred" => deferred,
              "p" => p,
              "line" => line,
              "date" => date,
              "by" => by,
              "supersedes" => supersedes,
              "superseded_by" => superseded_by,
              "part_id" => part_id,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            _call("wim.item.list", params, &)
          end

          # One item, unit or catalog row: its fields, what git says of it, its files
          #
          # REF is an id (anfs-7k3q), a name (falcon: the one item that has it, open or
          # closed, never reused), a path, a unit, or a row
          # of a unit's feature catalog (crm#deal-outcome: its item, else the row); a
          # document is dsm show's. --json: list's keys, then commit_log (each commit:
          # sha, repo, subject, merged), files, documents (its typed attachments and the
          # documents naming it: path, kind, created_at, status, title, description,
          # relation), body and sections (the body's ## sections as text, by heading:
          # spec, plan, tasks, log, ...), fields (the front matter: its schema Quire's
          # item, quire show item); a unit's catalog, features (its rows: wim
          # list --kind feature has every column), items, documents and body. url: its page in
          # the anfs ui (ANFS_DSM_UI_URL; a catalog's row: its unit's page); --url prints
          # only that. An id of another store on the machine
          # (by its prefix, or <store id>:<id>) is read from that store. refs: what it
          # names, backlinks: what names it (dsm record show's, FORMAT.md 2.11).
          # version: an item's file's blob, what update --if takes. An item's epic_id
          # and parent_id are its epic and parent (Epic:, Parent: with their names and
          # titles); one with no epic_id inherits its parent's (Epic: ... from its
          # parent; effective_epic_id, never written); an epic's items are those naming
          # it in epic_id, an item's children those naming it in parent_id. An epic
          # (the rollup capability, Quire's) shows its progress n/m, the items under it
          # (through epic_id, inherited, and its child epics) done or dropped of all
          # (rollup_count, rollup_done_count), and is done when they all are.
          #
          # Method wim.item.show (wim show). Grant: read. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param url [Boolean] Print only its link in the anfs ui (ANFS_DSM_UI_URL)
          # @param source [String, Numeric] The source (default: the current directory's project's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric] (required; the argument ref; ref)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            ref:,
            url: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "url" => url,
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "ref" => ref
            }
            _call("wim.item.show", params, &)
          end

          # A new item with a fresh id: records/<id>-<slug>.md
          #
          # Prints its path, then its link in the anfs ui when ANFS_DSM_UI_URL is set
          # (--json: id, path, url). Commit it with your paths (Dsm-Item: <id>), or --commit.
          # An active item is given a name (FORMAT.md 2.4): a word of dsm's list no
          # item has had (two or three once they are spent), unless --name gives one; one
          # another item has, open or closed (or an id, a unit's), is refused (73). An epic
          # (--kind epic) crosses units: its items name it, --field epic_id=<epic>. What
          # the store's quire.yml validates is refused (1, naming the field). --from
          # <unit>#<slug>: a feature catalog's row becomes the item (a plan unless --kind
          # says): the feature its title, What its Spec, the row's priority, area and
          # Deferred; the row's Item cell then names it (one commit, the catalog's too).
          # Its research: dsm document create --attach <id>.
          #
          # Method wim.item.create (wim create; aliases: new). Grant: write. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param kind [String, Numeric] plan, bug, idea (the default), task or epic (kind)
          # @param from [String, Numeric] A feature catalog's row, <unit>#<slug>, made the item (row)
          # @param unit [String, Numeric] The unit it belongs to (unit)
          # @param state [String, Numeric] One of the store's (draft, the default) (state)
          # @param blocked_by [String, Numeric] Items to be done first (comma-separated) (ids)
          # @param needs [String, Numeric] person: a step only the person can take (who)
          # @param body [String, Numeric] Its Markdown under the title (- is stdin) (file)
          # @param name [String, Numeric] The word it is said by (FORMAT.md 2.4) (word)
          # @param field [String, Numeric, Array<String, Numeric>] priority tags repo_names epic_id parent_id
          #   ... (key=value; repeatable)
          # @param commit [Boolean] Commit it and its unit's list (Dsm-Item: <id>)
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param title [String, Numeric, Array<String, Numeric>] (the argument [title...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            kind: nil,
            from: nil,
            unit: nil,
            state: nil,
            blocked_by: nil,
            needs: nil,
            body: nil,
            name: nil,
            field: nil,
            commit: nil,
            message: nil,
            trailer: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            title: nil,
            &
          )
            params = {
              "kind" => kind,
              "from" => from,
              "unit" => unit,
              "state" => state,
              "blocked_by" => blocked_by,
              "needs" => needs,
              "body" => body,
              "name" => name,
              "field" => field && Array(field),
              "commit" => commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "title" => title
            }
            _call("wim.item.create", params, &)
          end

          # Change an item's fields: state, kind, title, priority, unit_id or more
          #
          # Each FIELD=VALUE in one write and one commit with Dsm-Item: <id>, any field
          # of Quire's item schema its kind has, checked by it (wim type show). state is
          # the store's (quire.yml's, its moves): closed_at: and a line in its ## Log
          # (who, --note); done refused while its commits are on a branch not merged,
          # warned of when none names it; an epic's done is derived (refused). kind by
          # the new kind's rules (a field it cannot have, its parent_id, the items
          # naming it: refused, naming them; give field=- with it), logged; a kind with
          # sections (plan: Spec, Plan, Tasks) gets those it lacks before its ## Log.
          # title one line of at most 100: the heading that was it follows, its file
          # renamed by the store's place in the same commit. unit_id a unit;
          # blocked_by_ids items, comma-separated; name (FORMAT.md 2.4); epic_id an epic
          # (id or name); parent_id its own kind (never a cycle). verified is the
          # person's review: true (by human:<user>) or an actor, an entry {by, at}
          # added; a field only the person writes is refused to an agent (77). Empty,
          # or -, takes a field out; what quire.yml validates is refused (1). Made active
          # again it keeps its name. Its unit's list is rewritten. --if VERSION: 75,
          # nothing written, when the item moved since. --json: {id, path, field, from,
          # to, commit, units, fields}. A refused value's error names its field.
          #
          # Method wim.item.update (wim update; aliases: set). Grant: write. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
          #   trailer) (text; repeatable)
          # @param note [String, Numeric] Why, one line (into the log and the commit's subject) (text)
          # @param if [String, Numeric] Only if the item is at this version (75 when not) (version)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...;
          #   assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            id:,
            assignment:,
            store: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            note: nil,
            if: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "note" => note,
              "if" => binding.local_variable_get(:if),
              "space" => space,
              "yes" => yes,
              "id" => id,
              "assignment" => assignment
            }
            _call("wim.item.update", params, &)
          end

          # Items against their own rules: front matter, type, id, title, kind, state
          #
          # Each item named (an id, or its file), or every one of the current
          # directory's store: the rules no other file is needed for (its front
          # matter, type, id, title, kind, state, fields). --staged: those git's index
          # changes, as staged (pre-commit's). The store's rules (refs, ids unique,
          # the prefix, blocked_by_ids, git) are wim validate's.
          #
          # Method wim.item.validate (wim item validate). Grant: read. Package: anfs/wim.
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
          # @param item [String, Numeric, Array<String, Numeric>] (the argument [item...]; item)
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
            item: nil,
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
              "item" => item
            }
            _call("wim.item.validate", params, &)
          end
        end

        # wim graph: 1 method
        class Graph < ::Anfs::SDK::Tool
          # The result of wim.graph.show: a row with the fields blocked (Boolean, nil), blocked_by_ids
          # (Array<String>), cycle (Boolean, nil), depth (Numeric, nil), id (String, nil), in_scope (Boolean,
          # nil), path (String, nil), priority (Numeric, nil), ready_next_ids (Array<String>), reason (String,
          # nil), recommended (Boolean, nil), root (Boolean, nil), state (String, nil), store (String, nil),
          # title (String, nil), unblocks_count (Numeric, nil), unit_id (String, nil), url (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            blocked: nil,
            blocked_by_ids: :array,
            cycle: nil,
            depth: nil,
            id: nil,
            in_scope: nil,
            path: nil,
            priority: nil,
            ready_next_ids: :array,
            reason: nil,
            recommended: nil,
            root: nil,
            state: nil,
            store: nil,
            title: nil,
            unblocks_count: nil,
            unit_id: nil,
            url: nil
          )

          # The blocked-by graph as layers: ITEM DEPTH STATE UNBLOCKS TITLE
          #
          # A row per item, by DEPTH (the open items before it: 0 can start), then by
          # UNBLOCKS (the open items waiting on it, through others too; most first). ID:
          # its graph both ways, its closed items last with no depth; --unit: the unit's
          # open items with an edge and what they wait on (--unit chooses the graph, not
          # its rows); neither: every open item with an edge; --all: every open item.
          # Next: ID TITLE (why) ends the text: list --unblocked's head among the rows in
          # scope. --format mermaid: a Mermaid flowchart (blocked dashed, closed faded).
          # --json adds blocked_by_ids, blocked, cycle, unit_id, priority, root, path,
          # url, store, ready_next_ids (the open items whose only open entry it is),
          # in_scope, recommended and reason. No critical path is weighed.
          #
          # Method wim.graph.show (wim graph show). Grant: read. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every open item, with an edge or none
          # @param format [String, Numeric] text (the default: the rows) or mermaid (form)
          # @param source [String, Numeric] The source (default: the current directory's project's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param depth [String, Array<String>] Only the rows whose depth matches: globs (--depth=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param unblocks_count [String, Array<String>] Only the rows whose unblocks_count matches: globs
          #   (--unblocks_count=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param blocked_by_ids [String, Array<String>] Only the rows whose blocked_by_ids matches: globs
          #   (--blocked_by_ids=GLOBS)
          # @param blocked [String, Array<String>] Only the rows whose blocked matches: globs (--blocked=GLOBS)
          # @param cycle [String, Array<String>] Only the rows whose cycle matches: globs (--cycle=GLOBS)
          # @param unit_id [String, Array<String>] Only the rows whose unit_id matches: globs (--unit_id=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param root [String, Array<String>] Only the rows whose root matches: globs (--root=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param ready_next_ids [String, Array<String>] Only the rows whose ready_next_ids matches: globs
          #   (--ready_next_ids=GLOBS)
          # @param in_scope [String, Array<String>] Only the rows whose in_scope matches: globs
          #   (--in_scope=GLOBS)
          # @param recommended [String, Array<String>] Only the rows whose recommended matches: globs
          #   (--recommended=GLOBS)
          # @param reason [String, Array<String>] Only the rows whose reason matches: globs (--reason=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param id_arg [String, Numeric] (the argument [id]; id)
          # @return [Array<ShowResult>, Anfs::SDK::Page] a row each: the fields are ShowResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            all: nil,
            format: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            id: nil,
            depth: nil,
            state: nil,
            unblocks_count: nil,
            title: nil,
            blocked_by_ids: nil,
            blocked: nil,
            cycle: nil,
            unit_id: nil,
            priority: nil,
            root: nil,
            path: nil,
            url: nil,
            ready_next_ids: nil,
            in_scope: nil,
            recommended: nil,
            reason: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            id_arg: nil,
            &
          )
            params = {
              "all" => all,
              "format" => format,
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "depth" => depth,
              "state" => state,
              "unblocks_count" => unblocks_count,
              "title" => title,
              "blocked_by_ids" => blocked_by_ids,
              "blocked" => blocked,
              "cycle" => cycle,
              "unit_id" => unit_id,
              "priority" => priority,
              "root" => root,
              "path" => path,
              "url" => url,
              "ready_next_ids" => ready_next_ids,
              "in_scope" => in_scope,
              "recommended" => recommended,
              "reason" => reason,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "id_arg" => id_arg
            }
            _call("wim.graph.show", params, &)
          end
        end

        # wim stats: 1 method
        class Stats < ::Anfs::SDK::Tool
          # The result of wim.stats.show: the object with the fields answer_time (Hash), created (Array<Hash>),
          # done (Array<Hash>), dropped (Array<Hash>), lead_time (Hash), now (Hash), store (String, nil),
          # unblockers (Array<Hash>), unit_id (String, nil), weeks (Array<Hash>), window (Hash), wip_age (Hash).
          #
          # ShowResult::AnswerTime: count (Integer), median_hours (Numeric, nil), p85_hours (Numeric, nil).
          #
          # ShowResult::CreatedItem: id (String), kind (String, nil), name (String, nil), state (String, nil),
          # title (String), unit_id (String, nil).
          #
          # ShowResult::DoneItem: id (String), kind (String, nil), name (String, nil), state (String, nil),
          # title (String), unit_id (String, nil).
          #
          # ShowResult::DroppedItem: id (String), kind (String, nil), name (String, nil), state (String, nil),
          # title (String), unit_id (String, nil).
          #
          # ShowResult::LeadTime: buckets (Array<Hash>), count (Integer), median_days (Numeric, nil), p85_days
          # (Numeric, nil), without_commits (Integer).
          #
          # ShowResult::LeadTime::BucketsItem: bucket (String), count (Integer).
          #
          # ShowResult::Now: active (Integer), blocked (Integer), open (Integer), questions (Integer), ready_now
          # (Integer), states (Hash), waiting (Integer).
          #
          # ShowResult::UnblockersItem: id (String), ready_next_ids (Array<String>), state (String, nil), title
          # (String), unblocks_count (Integer).
          #
          # ShowResult::WeeksItem: created (Integer), done (Integer), dropped (Integer), open (Integer), start
          # (String), week (String).
          #
          # ShowResult::Window: days (Integer), since (String), until (String).
          #
          # ShowResult::WipAge: buckets (Array<Hash>), count (Integer), median_days (Numeric, nil), p85_days
          # (Numeric, nil), without_commits (Integer).
          #
          # ShowResult::WipAge::BucketsItem: bucket (String), count (Integer).
          ShowResult = ::Anfs::SDK::Result.define(
            answer_time: ::Anfs::SDK::Result.one(
              count: nil,
              median_hours: nil,
              p85_hours: nil
            ),
            created: ::Anfs::SDK::Result.many(
              id: nil,
              kind: nil,
              name: nil,
              state: nil,
              title: nil,
              unit_id: nil
            ),
            done: ::Anfs::SDK::Result.many(
              id: nil,
              kind: nil,
              name: nil,
              state: nil,
              title: nil,
              unit_id: nil
            ),
            dropped: ::Anfs::SDK::Result.many(
              id: nil,
              kind: nil,
              name: nil,
              state: nil,
              title: nil,
              unit_id: nil
            ),
            lead_time: ::Anfs::SDK::Result.one(
              buckets: ::Anfs::SDK::Result.many(
                bucket: nil,
                count: nil
              ),
              count: nil,
              median_days: nil,
              p85_days: nil,
              without_commits: nil
            ),
            now: ::Anfs::SDK::Result.one(
              active: nil,
              blocked: nil,
              open: nil,
              questions: nil,
              ready_now: nil,
              states: nil,
              waiting: nil
            ),
            store: nil,
            unblockers: ::Anfs::SDK::Result.many(
              id: nil,
              ready_next_ids: :array,
              state: nil,
              title: nil,
              unblocks_count: nil
            ),
            unit_id: nil,
            weeks: ::Anfs::SDK::Result.many(
              created: nil,
              done: nil,
              dropped: nil,
              open: nil,
              start: nil,
              week: nil
            ),
            window: ::Anfs::SDK::Result.one(
              days: nil,
              since: nil,
              until: nil
            ),
            wip_age: ::Anfs::SDK::Result.one(
              buckets: ::Anfs::SDK::Result.many(
                bucket: nil,
                count: nil
              ),
              count: nil,
              median_days: nil,
              p85_days: nil,
              without_commits: nil
            )
          )

          # What a store's items say now and over a window, counted once
          #
          # Now: open (a count per state), waiting on the person, open questions,
          # blocked, ready now (list --unblocked's), active. Over the window (--since:
          # <n>d, the n whole days to --until's, 14d by default; a date; an instant, as
          # given; or all): its ISO weeks (created, done, dropped, open at the week's end),
          # the items created, done and dropped, lead time (days from an item's first
          # trailered commit to its close), work-in-progress age, answer time (hours),
          # the top 10 unblockers. Created and closed are when a commit made them (dsm's
          # record of each field's changes), done and dropped the states of those
          # categories (wim type show). --unit: every figure over its items. dsm's
          # facts read it (dsm fact list).
          #
          # Method wim.stats.show (wim stats show). Grant: read. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param unit [String, Numeric] Only the unit's items (unit)
          # @param since [String, Numeric] The window's start: <n>d, a date, a time or all (default 14d) (when)
          # @param until [String, Numeric] The window's end: a date or a time (default today) (when)
          # @param source [String, Numeric] The source (default: the current directory's project's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            unit: nil,
            since: nil,
            until: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "unit" => unit,
              "since" => since,
              "until" => binding.local_variable_get(:until),
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes
            }
            _call("wim.stats.show", params, &)
          end
        end

        # wim type: 1 method
        class Type < ::Anfs::SDK::Tool
          # The result of wim.type.show: the object with the fields capabilities (Hash), categories
          # (Array<String>), default_kind (String, nil), default_state (String, nil), description (String, nil),
          # fields (Array<String>), kinds (Array<String>), lifecycles (Hash), name (String, nil), schema (Hash),
          # states (Array<Hash>), tags (Array<Hash>), title (String, nil), version (Numeric, nil).
          #
          # ShowResult::StatesItem: category (String, nil), name (String, nil).
          #
          # ShowResult::TagsItem: means (String, nil), on (String, nil), tag (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            capabilities: nil,
            categories: :array,
            default_kind: nil,
            default_state: nil,
            description: nil,
            fields: :array,
            kinds: :array,
            lifecycles: nil,
            name: nil,
            schema: nil,
            states: ::Anfs::SDK::Result.many(
              category: nil,
              name: nil
            ),
            tags: ::Anfs::SDK::Result.many(
              means: nil,
              on: nil,
              tag: nil
            ),
            title: nil,
            version: nil
          )

          # A document type of a store: its kinds, states, fields and schema
          #
          # The document type a store's records are (Quire's: QUIRE.md in anfs/quire): its
          # items (item, the default) or the documents wim keeps, a unit and its parts
          # (document), as the store applies it (its quire.yml: its model): the kinds, its
          # workflow states each in a category (open, active, done, dropped), the
          # kinds' lifecycles and capabilities, the defaults, the tags with a meaning and
          # its fields. --json is quire show <type>'s object, the store's lists in it, the
          # schema whole (x-quire-association, $defs). The SDK's models read it once per
          # store.
          #
          # Method wim.type.show (wim type show). Grant: read. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source (default: the current directory's project's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param type [String, Numeric] (the argument [type]; type)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            type: nil,
            &
          )
            params = {
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "type" => type
            }
            _call("wim.type.show", params, &)
          end
        end

        # wim log: 1 method
        class Log < ::Anfs::SDK::Tool
          # Add a line to an item's log: what happened
          #
          # The line goes in ITEM's ## Log (FORMAT.md 2.5) under today's entry, newest
          # first (the section and the entry made when missing), --more's text indented
          # under it; a line its log has already changes nothing (a retry). One commit,
          # as update's: Dsm-Item: ITEM, and each --trailer. Its prose is yours to write
          # by hand; its state is wim update's.
          #
          # Method wim.log.create (wim log create; aliases: new). Grant: write. Package: anfs/wim.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
          #   trailer) (text; repeatable)
          # @param more [String, Numeric] More text under the line (- is stdin) (file)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param item [String, Numeric] (required; the argument item; item)
          # @param text [String, Numeric, Array<String, Numeric>] (required; the argument text...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            item:,
            text:,
            store: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            more: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "more" => more,
              "space" => space,
              "yes" => yes,
              "item" => item,
              "text" => text
            }
            _call("wim.log.create", params, &)
          end
        end

        # wim git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The wim git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of wim.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of wim.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method wim.git.diff (wim git diff). Grant: read. Package: anfs/wim.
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
            _call("wim.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method wim.git.status (wim git status). Grant: read. Package: anfs/wim.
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
            _call("wim.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method wim.git.check (wim git check). Grant: read. Package: anfs/wim.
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
            _call("wim.git.check", params, &)
          end

          # wim git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of wim.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of wim.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method wim.git.history.list (wim git history list; aliases: ls). Grant: read. Package: anfs/wim.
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
              _call("wim.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method wim.git.history.show (wim git history show). Grant: read. Package: anfs/wim.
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
              _call("wim.git.history.show", params, &)
            end
          end
        end

        # wim unit: 1 method
        class Unit < ::Anfs::SDK::Tool
          # The result of wim.unit.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Units against their own rules: front matter, type, id, objective, state
          #
          # Each unit named (its id, or its file), or every one of the current
          # directory's store: the rules no other file is needed for (its front
          # matter, type, id, objective, state, fields). --staged: those git's index
          # changes, as staged (pre-commit's). Its items' list is wim validate's.
          #
          # Method wim.unit.validate (wim unit validate). Grant: read. Package: anfs/wim.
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
          # @param unit [String, Numeric, Array<String, Numeric>] (the argument [unit...]; unit)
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
            unit: nil,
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
              "unit" => unit
            }
            _call("wim.unit.validate", params, &)
          end
        end

        # wim config: 1 method
        class Config < ::Anfs::SDK::Tool
          # The result of wim.config.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method wim.config.validate (wim config validate). Grant: read. Package: anfs/wim.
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
            _call("wim.config.validate", params, &)
          end
        end
      end
    end
  end
end
