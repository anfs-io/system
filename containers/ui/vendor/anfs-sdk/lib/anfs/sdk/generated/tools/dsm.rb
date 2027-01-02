# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the document store manager: a space's document stores, records, documents, questions and
      # register
      #
      # The tool dsm (anfs/dsm). dsm: 5 methods, the groups item, document, attachment, decision,
      # record, view, question, notice, store, schema, fact, context, section, config, git, unit,
      # index.
      class Dsm < ::Anfs::SDK::Tool
        # The dsm item commands
        def item
          @item ||= Item.new(@client)
        end

        # The dsm document commands
        def document
          @document ||= Document.new(@client)
        end

        # The dsm attachment commands
        def attachment
          @attachment ||= Attachment.new(@client)
        end

        # The dsm decision commands
        def decision
          @decision ||= Decision.new(@client)
        end

        # The dsm record commands
        def record
          @record ||= Record.new(@client)
        end

        # The dsm view commands
        def view
          @view ||= View.new(@client)
        end

        # The dsm question commands
        def question
          @question ||= Question.new(@client)
        end

        # The dsm notice commands
        def notice
          @notice ||= Notice.new(@client)
        end

        # The dsm store commands
        def store
          @store ||= Store.new(@client)
        end

        # The dsm schema commands
        def schema
          @schema ||= Schema.new(@client)
        end

        # The dsm fact commands
        def fact
          @fact ||= Fact.new(@client)
        end

        # The dsm context commands
        def context
          @context ||= Context.new(@client)
        end

        # The dsm section commands
        def section
          @section ||= Section.new(@client)
        end

        # The dsm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The dsm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The dsm unit commands
        def unit
          @unit ||= Unit.new(@client)
        end

        # The dsm index commands
        def index
          @index ||= Index.new(@client)
        end

        # The result of dsm.search: a row with the fields date (String, nil), kind (String, nil), path
        # (String, nil), ref (String, nil), snippet (String, nil), state (String, nil), store (String, nil),
        # store_id (String, nil), title (String, nil), type (String, nil), unit_id (String, nil), url (String,
        # nil).
        SearchResult = ::Anfs::SDK::Result.define(
          date: nil,
          kind: nil,
          path: nil,
          ref: nil,
          snippet: nil,
          state: nil,
          store: nil,
          store_id: nil,
          title: nil,
          type: nil,
          unit_id: nil,
          url: nil
        )

        # The result of dsm.validate: a row with the fields detail (String, nil), field (String, nil), file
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

        # Look for words in the stores you see: MATCH TYPE STORE SNIPPET
        #
        # The source's store (DIR's, --store's, --space's, the current directory's) and
        # each store above it (its parent spaces' docs, up to the top; --here: only
        # its own), read from their indexes (FTS5): items (title, body, id and name),
        # units, documents, Q&A questions, commit subjects; and the event log's lines.
        # Each word is looked for as written (anfs-hw0r8 is a phrase), all of them;
        # word* is a prefix; OR and NOT in capitals are FTS5's; title:word and
        # body:word look in that field only. Letters and digits are what the index
        # holds: a word of neither (->>) is left out. The best matches first; what
        # matched is marked « » in SNIPPET. TYPE is item, unit, doc, qa, notice (the
        # register's, FORMAT.md 2.12), commit or event; filter by any key (--type
        # item,doc --kind bug --state ready), --since (2026-12-01, 7d:
        # what has a date). --json adds title, kind, state, unit, date, path, url (its
        # page in the anfs ui) and store_id. Every match, unless paged: --limit N, then
        # --after the page's next_cursor or --offset N (--json: {rows, total, offset,
        # next_cursor}).
        # --grep: the words are one regular expression (rg's, smart case), looked for
        # in the stores' files (items, units, documents, Q&A, notices; no commits or
        # events), unranked: each file once, its first matching line the SNIPPET, the
        # nearest store first. For regex, substrings and code tokens (ripgrep, rg).
        #
        # Method dsm.search (dsm search). Grant: read. Package: anfs/dsm.
        # Experimental: it may change or go in any release.
        #
        # @param here [Boolean] Only the source's own store, not the stores above it
        # @param grep [Boolean] The words as a regular expression, over the files (rg)
        # @param since [String, Numeric] Only what is dated since: 2026-12-01, or an age (7d, 2w) (date)
        # @param source [String, Numeric] The source (default: the current directory's project's) (dir)
        # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
        # @param space [String, Numeric] The source: this wsm space's document store (id)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
        # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
        # @param snippet [String, Array<String>] Only the rows whose snippet matches: globs (--snippet=GLOBS)
        # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
        # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
        # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
        # @param unit_id [String, Array<String>] Only the rows whose unit_id matches: globs (--unit_id=GLOBS)
        # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
        # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
        # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
        # @param store_id [String, Array<String>] Only the rows whose store_id matches: globs
        #   (--store_id=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
        #   result is then {rows, total, offset, next_cursor}
        # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
        # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
        #   not with after)
        # @param word [String, Numeric, Array<String, Numeric>] (required; the argument word...)
        # @return [Array<SearchResult>, Anfs::SDK::Page] a row each: the fields are SearchResult's; given
        # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def search(
          word:,
          here: nil,
          grep: nil,
          since: nil,
          source: nil,
          store: nil,
          space: nil,
          yes: nil,
          ref: nil,
          type: nil,
          snippet: nil,
          title: nil,
          kind: nil,
          state: nil,
          unit_id: nil,
          date: nil,
          path: nil,
          url: nil,
          store_id: nil,
          sort: nil,
          columns: nil,
          limit: nil,
          after: nil,
          offset: nil,
          &
        )
          params = {
            "here" => here,
            "grep" => grep,
            "since" => since,
            "source" => source,
            "store" => store,
            "space" => space,
            "yes" => yes,
            "ref" => ref,
            "type" => type,
            "snippet" => snippet,
            "title" => title,
            "kind" => kind,
            "state" => state,
            "unit_id" => unit_id,
            "date" => date,
            "path" => path,
            "url" => url,
            "store_id" => store_id,
            "sort" => sort,
            "columns" => columns,
            "limit" => limit,
            "after" => after,
            "offset" => offset,
            "word" => word
          }
          _call("dsm.search", params, &)
        end

        # What waits on the person in stores: STORE QUESTIONS NOTICES WAITING
        #
        # For each store given (--store, once per store): the open questions, the
        # notices its space owes a response or an action (dsm notice list's owed) and
        # the items waiting on the person (needs: person, not done or dropped, the
        # oldest first), each as a count and its first --limit rows, with the store's
        # version. The counts are count(*) on the store's index
        # (brought current first), not its lists: what the ui's rail and Home read in
        # place of every store's questions and notice list. --json: an array, a store
        # each, in the order asked: repo, store, version (source_head, then a hash of the
        # working tree's changes and of the repos' branches: it moves whenever the
        # store's records may have), source_head, dirty_hash, indexed_at (when the index
        # was last brought current), questions and notices ({count, rows}: questions'
        # record_id, id, prompt, asked_at, asked_by; notices' id, title, asker, role, date,
        # posted_at, register), waiting ({count, rows}: id, title, created, priority,
        # unit). A store that cannot be read is {repo, error}; the
        # others are still counted.
        #
        # Method dsm.count (dsm count). Grant: read. Package: anfs/dsm.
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
          _call("dsm.count", params, &)
        end

        # Bring the source's index current: what changed since it was read
        #
        # The index (anfs-adru2) is a SQLite database of the source in dsm's cache
        # ($XDG_CACHE_HOME/anfs/tools/dsm/<store id>.sqlite3), never in the repo: its items,
        # units and catalogs, documents, attachments, Q&A questions, the project's
        # commits (and their Dsm-Item trailers) and the event log's lines of its
        # spaces; bodies, titles, questions and commit subjects in FTS5. Each row is
        # stamped with the git blob (and commit) it came from. Git is the truth: it
        # holds nothing that cannot be read again, and deleting it loses nothing. Every
        # read (dsm list, the ui's lists) brings it current first, reading only what
        # changed; this does so now and says what it read: --json db, source, version
        # (the store's, as dsm count gives it: it moves whenever its records may have;
        # what a tool keeps what it derived from them under), read and the rows' counts.
        # --rebuild builds it from nothing; --check says whether it is current (exit 1
        # when not), changing nothing; --path prints its file.
        # dsm index show [dir]: per store (the source's and each above it; --here:
        # its own), its state: where it is, whether it is current, its schema, size
        # and rows by type, and its last build's time and kind; --json. Changes
        # nothing.
        #
        # Method dsm.index (dsm index). Grant: write. Package: anfs/dsm.
        # Experimental: it may change or go in any release.
        #
        # @param here [Boolean] With show: only the source's own store
        # @param rebuild [Boolean] Build it from nothing
        # @param check [Boolean] Only say whether it is current: exit 1 when it is not
        # @param path [Boolean] Print its database's path
        # @param store [String, Numeric] From anywhere: its id, wsm repository id or label (store)
        # @param space [String, Numeric] The source: this wsm space's document store (id)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param show [String, Numeric] (the argument [show])
        # @param dir [String, Numeric] (the argument [dir]; dir)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def index(
          here: nil,
          rebuild: nil,
          check: nil,
          path: nil,
          store: nil,
          space: nil,
          yes: nil,
          show: nil,
          dir: nil,
          &
        )
          params = {
            "here" => here,
            "rebuild" => rebuild,
            "check" => check,
            "path" => path,
            "store" => store,
            "space" => space,
            "yes" => yes,
            "show" => show,
            "dir" => dir
          }
          _call("dsm.index", params, &)
        end

        # Move a store to a later format's names, once
        #
        # --to 3.1 (FORMAT.md 11), on a format 3 store: the items' after_ids made
        # blocked_by_ids and the items' and units' **Blocked by:** markers **Waiting
        # on:** (the one name map's 3.1 rows, format/names3.tsv; nothing else
        # changes), and format: "3.1". --to 3.2, on a 3.1 store: each document
        # written before Quire 3 (type: <kind>) made Quire's document (type: document,
        # kind: <kind>; its units are wim migrate's), and format: "3.2". --to 4, on
        # a 3.2 store (FORMAT.md 1): store.yml at its root (its id and settings, from
        # .anfs/), every record, item or document, records/<id>-<slug>.md with its
        # attachments and questions beside it (a record with no id given one, a unit's
        # and a document's name its old one, each decision an id), created_at where a
        # record has none (its first commit's), every reference and link rewritten; one
        # commit of the whole store (it must be clean), its trailers --item's and
        # --trailer's; a step that fails puts the store back as it was. --to 5, on a 4
        # store: store.yml's schemas: from the kinds its records hold (each kind's
        # schema in the catalog; anfs/unit when it holds units), a quire.yml's item: and document:
        # moved under schemas: anfs/item and anfs/document and the file removed, and
        # format: "5"; one commit (the store clean). Again: nothing to do. -n says
        # what it would do.
        #
        # Method dsm.migrate (dsm migrate). Grant: write. Package: anfs/dsm.
        # Experimental: it may change or go in any release.
        #
        # @param to [String, Numeric] 3.1 (blocked by), 3.2 (a document is Quire's), 4 (store.yml and
        #   records/) or 5 (store.yml's schemas:) (version)
        # @param dry_run [Boolean] Say what it would do; change nothing
        # @param commit [Boolean] Commit it, one commit of only the paths it changed
        # @param trailer [String, Numeric, Array<String, Numeric>] A trailer for the commit's message (give it
        #   once per trailer) (text; repeatable)
        # @param item [String, Numeric, Array<String, Numeric>] With --commit (--to 4 and 5: always one
        #   commit): the item the migration is done for, as the commit's Dsm-Item: trailer (give it once per
        #   item) (id; repeatable)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param dir [String, Numeric] (the argument [dir]; dir)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def migrate(
          to: nil,
          dry_run: nil,
          commit: nil,
          trailer: nil,
          item: nil,
          yes: nil,
          dir: nil,
          &
        )
          params = {
            "to" => to,
            "dry_run" => dry_run,
            "commit" => commit,
            "trailer" => trailer && Array(trailer),
            "item" => item && Array(item),
            "yes" => yes,
            "dir" => dir
          }
          _call("dsm.migrate", params, &)
        end

        # The store against FORMAT.md: records, documents, register, glossaries
        #
        # The store's rules of FORMAT.md (its [lint: <rule>] marks, each a RULE)
        # over the store: DIR, --store's or --space's, else the current directory's:
        # its format, its records' files, ids, names and references, the markers
        # and links of every document, renames in git, the documents, the questions,
        # the register, the glossaries and the project's settings, and the work's:
        # each item's and unit's own, the units' lists of items, the feature
        # catalogs, tags, blocked_by_ids (refs, cycles), the units' decisions, needs:
        # and its marker, and with the store's repos done items whose commits are not
        # merged. THING is the file (file
        # and line in --json), STATUS fail (an error), warn (a warning) or ok: a
        # clean store's row, and an info (a rule the store set to it:
        # glossary.vocabulary), shown with -a, never an exit. The glossaries
        # (GLOSSARY.md, the tree's docs/concepts/glossary.md): their shape, and each
        # word they avoid in an open record, a standard, a guide or a consumers'
        # page. Exit 1 on a fail (--strict: a warn too).
        #
        # Method dsm.validate (dsm validate). Grant: read. Package: anfs/dsm.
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
          _call("dsm.validate", params, &)
        end

        # dsm item: 6 methods, the groups graph, stats, log
        class Item < ::Anfs::SDK::Tool
          # The dsm item graph commands
          def graph
            @graph ||= Graph.new(@client)
          end

          # The dsm item stats commands
          def stats
            @stats ||= Stats.new(@client)
          end

          # The dsm item log commands
          def log
            @log ||= Log.new(@client)
          end

          # The result of dsm.item.list: a row with the fields blocked (Boolean, nil), blocked_by_ids
          # (Array<String>), blocks (Array<String>), branches (Array<String>), closed_at (String, nil), commits
          # (Array<String>), created_at (String, nil), depth (Numeric, nil), done_tasks_count (Numeric, nil),
          # effective_epic_id (String, nil), epic_id (String, nil), external_blocked_by (Array<Object>, nil),
          # generated (Hash, nil), id (String, nil), kind (String, nil), merged (Numeric, nil), name (String,
          # nil), needs (String, nil), needs_at (Numeric, nil), needs_line (String, nil), objective (String,
          # nil), parent_id (String, nil), path (String, nil), priority (Numeric, nil), progress (String, nil),
          # refs (Array<Object>, nil), repo_names (Array<String>), rollup_count (Numeric, nil),
          # rollup_done_count (Numeric, nil), state (String, nil), status (String, nil), store (String, nil),
          # tags (Array<String>), tasks_count (Numeric, nil), title (String, nil), type (String, nil),
          # unblocks_count (Numeric, nil), unit_id (String, nil), unmerged (Numeric, nil), url (String, nil),
          # verified (Array<Object>, nil), version (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            blocked: nil,
            blocked_by_ids: :array,
            blocks: :array,
            branches: :array,
            closed_at: nil,
            commits: :array,
            created_at: nil,
            depth: nil,
            done_tasks_count: nil,
            effective_epic_id: nil,
            epic_id: nil,
            external_blocked_by: nil,
            generated: nil,
            id: nil,
            kind: nil,
            merged: nil,
            name: nil,
            needs: nil,
            needs_at: nil,
            needs_line: nil,
            objective: nil,
            parent_id: nil,
            path: nil,
            priority: nil,
            progress: nil,
            refs: nil,
            repo_names: :array,
            rollup_count: nil,
            rollup_done_count: nil,
            state: nil,
            status: nil,
            store: nil,
            tags: :array,
            tasks_count: nil,
            title: nil,
            type: nil,
            unblocks_count: nil,
            unit_id: nil,
            unmerged: nil,
            url: nil,
            verified: nil,
            version: nil
          )

          # The result of dsm.item.show: the object with the fields attached_to (String, nil), backlinks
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

          # The result of dsm.item.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # A document store's items: ITEM NAME KIND STATE PROGRESS UNIT TITLE
          #
          # The store is DIR, --store's or --space's, else the current directory's
          # (FORMAT.md). An item's NAME is the word it is said by (FORMAT.md 2.4);
          # STATE is written, each state in a category of its schema's workflow;
          # PROGRESS is what git says (repo_names:, else the space's tree): active,
          # merged, or -; a record of a rollup kind (an epic) has them derived from the
          # records under it: PROGRESS n/m done or dropped, STATE done when all are.
          # Filter by any key, a comma list each: --state ready,draft --needs person
          # --unit dsm, --epic_id falcon (an epic's items, its subtasks' too:
          # effective_epic_id); --sort=priority, --columns. --json has every key
          # (blocked, depth, unblocks_count, blocks: FORMAT.md 7.1; url; rollup_count,
          # rollup_done_count; version, update --if's). --up: the stores above too,
          # STORE after ID; --at: as a commit held them. A unit, a unit's features and
          # decisions are documents: dsm document list --kind unit.
          #
          # Method dsm.item.list (dsm item list; aliases: ls). Grant: read. Package: anfs/dsm.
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
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            _call("dsm.item.list", params, &)
          end

          # One item, unit or catalog row: its fields, what git says of it, its files
          #
          # REF is an id (anfs-7k3q), a name (falcon: the one item that has it, open or
          # closed, never reused), a path, a unit, or a row
          # of a unit's feature catalog (crm#deal-outcome: its item, else the row); a
          # document is dsm document show's. --json: list's keys, then commit_log (each commit:
          # sha, repo, subject, merged), files, documents (its typed attachments and the
          # documents naming it: path, kind, created_at, status, title, description,
          # relation), body and sections (the body's ## sections as text, by heading:
          # spec, plan, tasks, log, ...), fields (the front matter: its schema the
          # store's item, dsm schema show anfs/item); a unit's catalog, features (its
          # rows: dsm document list --kind feature has every column), items, documents and body. url: its page
          # in
          # the anfs ui (ANFS_DSM_UI_URL; a catalog's row: its unit's page); --url prints
          # only that. An id of another store on the machine
          # (by its prefix, or <store id>:<id>) is read from that store. refs: what it
          # names, backlinks: what names it (dsm record show's, FORMAT.md 2.11).
          # version: an item's file's blob, what update --if takes. An item's epic_id
          # and parent_id are its epic and parent (Epic:, Parent: with their names and
          # titles); one with no epic_id inherits its parent's (Epic: ... from its
          # parent; effective_epic_id, never written); an epic's items are those naming
          # it in epic_id, an item's children those naming it in parent_id. An epic
          # (the rollup capability, its schema's) shows its progress n/m, the items under it
          # (through epic_id, inherited, and its child epics) done or dropped of all
          # (rollup_count, rollup_done_count), and is done when they all are.
          #
          # Method dsm.item.show (dsm item show). Grant: read. Package: anfs/dsm.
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
            _call("dsm.item.show", params, &)
          end

          # A new item with a fresh id: records/<id>-<slug>.md
          #
          # Prints its path, then its link in the anfs ui when ANFS_DSM_UI_URL is set
          # (--json: id, path, url). Commit it with your paths (Dsm-Item: <id>), or --commit.
          # An active item is given a name (FORMAT.md 2.4): a word of dsm's list no
          # item has had (two or three once they are spent), unless --name gives one; one
          # another item has, open or closed (or an id, a unit's), is refused (73). An epic
          # (--kind epic) crosses units: its items name it, --field epic_id=<epic>. What
          # the store's store.yml validates is refused (1, naming the field). A kind in
          # none of the store's schemas is refused, naming dsm schema add. --from
          # <unit>#<slug>: a feature catalog's row becomes the item (a plan unless --kind
          # says): the feature its title, What its Spec, the row's priority, area and
          # Deferred; the row's Item cell then names it (one commit, the catalog's too).
          # Its research: dsm document create --attach <id>.
          #
          # Method dsm.item.create (dsm item create; aliases: new). Grant: write. Package: anfs/dsm.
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
            _call("dsm.item.create", params, &)
          end

          # Change an item's fields: state, kind, title, priority, unit_id or more
          #
          # Each FIELD=VALUE in one write and one commit with Dsm-Item: <id>, any field
          # of the item schema its kind has, checked by it (dsm schema show anfs/item
          # --store). state is the workflow's (the store.yml's states and moves over the
          # schema's): closed_at: and a line in its ## Log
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
          # or -, takes a field out; what store.yml validates is refused (1). Made active
          # again it keeps its name. Its unit's list is rewritten. --if VERSION: 75,
          # nothing written, when the item moved since. --json: {id, path, field, from,
          # to, commit, units, fields}. A refused value's error names its field.
          #
          # Method dsm.item.update (dsm item update; aliases: set). Grant: write. Package: anfs/dsm.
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
            _call("dsm.item.update", params, &)
          end

          # Close an item: its workflow's done state, or dropped with --drop
          #
          # The item's state moved to the first state of its schema's done category (or,
          # --drop, the dropped category's), as dsm item update state=<it> does: the
          # move checked against the workflow, closed_at set, a line in its ## Log (who,
          # --note), done refused while its commits are on a branch not merged, warned
          # of when none names it; a record of a rollup kind is closed by the records
          # under it (refused). One commit, Dsm-Item: <id>.
          #
          # Method dsm.item.close (dsm item close). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
          #   trailer) (text; repeatable)
          # @param drop [Boolean] Its dropped state, not done
          # @param note [String, Numeric] Why, one line (into the log and the commit's subject) (text)
          # @param if [String, Numeric] Only if the item is at this version (75 when not) (version)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def close(
            id:,
            store: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            drop: nil,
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
              "drop" => drop,
              "note" => note,
              "if" => binding.local_variable_get(:if),
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.item.close", params, &)
          end

          # Items against their own rules: front matter, type, id, title, kind, state
          #
          # Each item named (an id, or its file), or every one of the current
          # directory's store: the rules no other file is needed for (its front
          # matter, type, id, title, kind, state, fields). --staged: those git's index
          # changes, as staged (pre-commit's). The store's rules (refs, ids unique,
          # the prefix, blocked_by_ids, git) are dsm validate's.
          #
          # Method dsm.item.validate (dsm item validate). Grant: read. Package: anfs/dsm.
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
            _call("dsm.item.validate", params, &)
          end

          # dsm item graph: 1 method
          class Graph < ::Anfs::SDK::Tool
            # The result of dsm.item.graph.show: a row with the fields blocked (Boolean, nil), blocked_by_ids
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
            # Method dsm.item.graph.show (dsm item graph show). Grant: read. Package: anfs/dsm.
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
              _call("dsm.item.graph.show", params, &)
            end
          end

          # dsm item stats: 1 method
          class Stats < ::Anfs::SDK::Tool
            # The result of dsm.item.stats.show: the object with the fields answer_time (Hash), created
            # (Array<Hash>), done (Array<Hash>), dropped (Array<Hash>), lead_time (Hash), now (Hash), store
            # (String, nil), unblockers (Array<Hash>), unit_id (String, nil), weeks (Array<Hash>), window (Hash),
            # wip_age (Hash).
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
            # categories (dsm schema show anfs/item --store). --unit: every figure over
            # its items. The report facts read it.
            #
            # Method dsm.item.stats.show (dsm item stats show). Grant: read. Package: anfs/dsm.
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
              _call("dsm.item.stats.show", params, &)
            end
          end

          # dsm item log: 1 method
          class Log < ::Anfs::SDK::Tool
            # Add a line to an item's log: what happened
            #
            # The line goes in ITEM's ## Log (FORMAT.md 2.5) under today's entry, newest
            # first (the section and the entry made when missing), --more's text indented
            # under it; a line its log has already changes nothing (a retry). One commit,
            # as update's: Dsm-Item: ITEM, and each --trailer. Its prose is yours to write
            # by hand; its state is dsm item update's.
            #
            # Method dsm.item.log.create (dsm item log create; aliases: new). Grant: write. Package: anfs/dsm.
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
              _call("dsm.item.log.create", params, &)
            end
          end
        end

        # dsm document: 6 methods
        class Document < ::Anfs::SDK::Tool
          # The result of dsm.document.list: a row with the fields area (String, nil), attached_kind (String,
          # nil), attached_to (String, nil), by (String, nil), created_at (String, nil), date (String, nil),
          # decision_ids (Array<String>), deferred (Boolean, nil), description (String, nil), done (String,
          # nil), fields (Hash, nil), file (String, nil), frozen (Boolean, nil), generated (String, nil), id
          # (String, nil), item_id (String, nil), item_ids (Array<String>), items (String, nil), justifies
          # (Array<String>), kind (String, nil), line (Numeric, nil), linked_from (Array<String>), n (Numeric,
          # nil), name (String, nil), objective (String, nil), open (String, nil), p (String, nil), part_id
          # (String, nil), path (String, nil), priority (Numeric, nil), progress (String, nil), ref (String,
          # nil), refs (Hash, nil), slug (String, nil), state (String, nil), status (String, nil), superseded_by
          # (Array<String>), superseded_ids (Array<String>), supersedes (Array<String>), tags (Array<String>),
          # title (String, nil), type (String, nil), typed (Boolean, nil), unit_id (String, nil), updated
          # (String, nil), url (String, nil), verified (String, nil), what (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            area: nil,
            attached_kind: nil,
            attached_to: nil,
            by: nil,
            created_at: nil,
            date: nil,
            decision_ids: :array,
            deferred: nil,
            description: nil,
            done: nil,
            fields: nil,
            file: nil,
            frozen: nil,
            generated: nil,
            id: nil,
            item_id: nil,
            item_ids: :array,
            items: nil,
            justifies: :array,
            kind: nil,
            line: nil,
            linked_from: :array,
            n: nil,
            name: nil,
            objective: nil,
            open: nil,
            p: nil,
            part_id: nil,
            path: nil,
            priority: nil,
            progress: nil,
            ref: nil,
            refs: nil,
            slug: nil,
            state: nil,
            status: nil,
            superseded_by: :array,
            superseded_ids: :array,
            supersedes: :array,
            tags: :array,
            title: nil,
            type: nil,
            typed: nil,
            unit_id: nil,
            updated: nil,
            url: nil,
            verified: nil,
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
            "record" => %w[
              path kind date status unit_id title created_at description item_ids attached_to
              attached_kind decision_ids superseded_ids superseded_by justifies linked_from
              updated generated verified tags typed frozen file url fields
            ].freeze,
            "unit" => %w[
              id state items open done objective type kind name title description created_at
              generated verified tags refs path url
            ].freeze
          }.freeze

          # The result of dsm.document.show: the object with the fields attached_to (String, nil), backlinks
          # (Array<Hash>), blob (String, nil), body (String, nil), branches (Array<String>), commit (String,
          # nil), commit_log (Array<Hash>), created_at (String, nil), decision_ids (Array<String>),
          # decision_makers (String, nil), description (String, nil), documents (Array<Hash>), fields (Hash),
          # files (Array<String>), frozen (Boolean, nil), generated (String, nil), id (String, nil), item_ids
          # (Array<String>), justifies (Array<String>), kind (String, nil), linked_from (Array<String>),
          # links_to (Array<String>), name (String, nil), path (String, nil), refs (Array<Hash>), sections
          # (Hash), status (String, nil), superseded_by (Array<String>), superseded_ids (Array<String>), tags
          # (Array<String>), title (String, nil), type (String, nil), unit_id (String, nil), updated (String,
          # nil), url (String, nil), verified (String, nil), version (String, nil).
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
            blob: nil,
            body: nil,
            branches: :array,
            commit: nil,
            commit_log: ::Anfs::SDK::Result.many(
              merged: nil,
              repo: nil,
              sha: nil,
              subject: nil
            ),
            created_at: nil,
            decision_ids: :array,
            decision_makers: nil,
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
            fields: nil,
            files: :array,
            frozen: nil,
            generated: nil,
            id: nil,
            item_ids: :array,
            justifies: :array,
            kind: nil,
            linked_from: :array,
            links_to: :array,
            name: nil,
            path: nil,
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
            sections: nil,
            status: nil,
            superseded_by: :array,
            superseded_ids: :array,
            tags: :array,
            title: nil,
            type: nil,
            unit_id: nil,
            updated: nil,
            url: nil,
            verified: nil,
            version: nil
          )

          # The result of dsm.document.validate: a row with the fields detail (String, nil), field (String,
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

          # The store's documents: DOCUMENT KIND DATE STATUS UNIT TITLE
          #
          # Every document of the source (FORMAT.md 2.9): a .md file of the document
          # type (type: document; dsm schema show anfs/document), its kind in its front matter or
          # by its place (an item's .research.md, adr/, standards/, notes/). Logs and
          # transcripts (kept as written: raw) only when --kind names them, or with
          # --all. Filter by any key, a comma list each: --kind review --unit records
          # --status accepted --tags proposal; --sort=-date. --json adds created_at,
          # description, item_ids, attached_to and attached_kind (the record it is an
          # attachment of), decision_ids, superseded_ids, superseded_by, justifies,
          # linked_from, updated
          # (its last commit), generated, verified, tags, typed (false: by its place
          # only), frozen (an accepted ADR), file and url (its page in the anfs ui);
          # --front-matter: fields, each one's front matter whole (a tool's own keys).
          # --kind of a kind whose schema names index or part (a unit, its features, its
          # decisions: anfs/unit) lists those with their own columns: unit (UNIT STATE
          # ITEMS OPEN DONE OBJECTIVE: OPEN its items open, DONE done or dropped),
          # feature (a unit's catalog, a row per feature in build order, FORMAT.md 2.7:
          # ITEM UNIT RANK PRIORITY STATE PROGRESS FEATURE AREA; --unit one unit's) or
          # decision (the units' ### D<n>., newest first: DECISION DATE STATUS UNIT
          # TITLE; ref <its file>#d<n>; the ADRs are dsm decision list's).
          #
          # Method dsm.document.list (dsm document list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Logs and transcripts too
          # @param front_matter [Boolean] Each one's front matter whole, in --json's fields
          # @param at [String, Numeric] The units, features or decisions at the store's commit rev (rev)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param unit_id [String, Array<String>] Only the rows whose unit_id matches: globs (--unit_id=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param created_at [String, Array<String>] Only the rows whose created_at matches: globs
          #   (--created_at=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param item_ids [String, Array<String>] Only the rows whose item_ids matches: globs
          #   (--item_ids=GLOBS)
          # @param attached_to [String, Array<String>] Only the rows whose attached_to matches: globs
          #   (--attached_to=GLOBS)
          # @param attached_kind [String, Array<String>] Only the rows whose attached_kind matches: globs
          #   (--attached_kind=GLOBS)
          # @param decision_ids [String, Array<String>] Only the rows whose decision_ids matches: globs
          #   (--decision_ids=GLOBS)
          # @param superseded_ids [String, Array<String>] Only the rows whose superseded_ids matches: globs
          #   (--superseded_ids=GLOBS)
          # @param superseded_by [String, Array<String>] Only the rows whose superseded_by matches: globs
          #   (--superseded_by=GLOBS)
          # @param justifies [String, Array<String>] Only the rows whose justifies matches: globs
          #   (--justifies=GLOBS)
          # @param linked_from [String, Array<String>] Only the rows whose linked_from matches: globs
          #   (--linked_from=GLOBS)
          # @param updated [String, Array<String>] Only the rows whose updated matches: globs (--updated=GLOBS)
          # @param generated [String, Array<String>] Only the rows whose generated matches: globs
          #   (--generated=GLOBS)
          # @param verified [String, Array<String>] Only the rows whose verified matches: globs
          #   (--verified=GLOBS)
          # @param tags [String, Array<String>] Only the rows whose tags matches: globs (--tags=GLOBS)
          # @param typed [String, Array<String>] Only the rows whose typed matches: globs (--typed=GLOBS)
          # @param frozen [String, Array<String>] Only the rows whose frozen matches: globs (--frozen=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param fields [String, Array<String>] Only the rows whose fields matches: globs (--fields=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param items [String, Array<String>] Only the rows whose items matches: globs (--items=GLOBS)
          # @param open [String, Array<String>] Only the rows whose open matches: globs (--open=GLOBS)
          # @param done [String, Array<String>] Only the rows whose done matches: globs (--done=GLOBS)
          # @param objective [String, Array<String>] Only the rows whose objective matches: globs
          #   (--objective=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param refs [String, Array<String>] Only the rows whose refs matches: globs (--refs=GLOBS)
          # @param item_id [String, Array<String>] Only the rows whose item_id matches: globs (--item_id=GLOBS)
          # @param n [String, Array<String>] Only the rows whose n matches: globs (--n=GLOBS)
          # @param priority [String, Array<String>] Only the rows whose priority matches: globs
          #   (--priority=GLOBS)
          # @param progress [String, Array<String>] Only the rows whose progress matches: globs
          #   (--progress=GLOBS)
          # @param area [String, Array<String>] Only the rows whose area matches: globs (--area=GLOBS)
          # @param slug [String, Array<String>] Only the rows whose slug matches: globs (--slug=GLOBS)
          # @param what [String, Array<String>] Only the rows whose what matches: globs (--what=GLOBS)
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param deferred [String, Array<String>] Only the rows whose deferred matches: globs
          #   (--deferred=GLOBS)
          # @param p [String, Array<String>] Only the rows whose p matches: globs (--p=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param supersedes [String, Array<String>] Only the rows whose supersedes matches: globs
          #   (--supersedes=GLOBS)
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
            all: nil,
            front_matter: nil,
            at: nil,
            store: nil,
            space: nil,
            yes: nil,
            path: nil,
            kind: nil,
            date: nil,
            status: nil,
            unit_id: nil,
            title: nil,
            created_at: nil,
            description: nil,
            item_ids: nil,
            attached_to: nil,
            attached_kind: nil,
            decision_ids: nil,
            superseded_ids: nil,
            superseded_by: nil,
            justifies: nil,
            linked_from: nil,
            updated: nil,
            generated: nil,
            verified: nil,
            tags: nil,
            typed: nil,
            frozen: nil,
            file: nil,
            url: nil,
            fields: nil,
            id: nil,
            state: nil,
            items: nil,
            open: nil,
            done: nil,
            objective: nil,
            type: nil,
            name: nil,
            refs: nil,
            item_id: nil,
            n: nil,
            priority: nil,
            progress: nil,
            area: nil,
            slug: nil,
            what: nil,
            ref: nil,
            deferred: nil,
            p: nil,
            line: nil,
            by: nil,
            supersedes: nil,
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
              "all" => all,
              "front_matter" => front_matter,
              "at" => at,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "path" => path,
              "kind" => kind,
              "date" => date,
              "status" => status,
              "unit_id" => unit_id,
              "title" => title,
              "created_at" => created_at,
              "description" => description,
              "item_ids" => item_ids,
              "attached_to" => attached_to,
              "attached_kind" => attached_kind,
              "decision_ids" => decision_ids,
              "superseded_ids" => superseded_ids,
              "superseded_by" => superseded_by,
              "justifies" => justifies,
              "linked_from" => linked_from,
              "updated" => updated,
              "generated" => generated,
              "verified" => verified,
              "tags" => tags,
              "typed" => typed,
              "frozen" => frozen,
              "file" => file,
              "url" => url,
              "fields" => fields,
              "id" => id,
              "state" => state,
              "items" => items,
              "open" => open,
              "done" => done,
              "objective" => objective,
              "type" => type,
              "name" => name,
              "refs" => refs,
              "item_id" => item_id,
              "n" => n,
              "priority" => priority,
              "progress" => progress,
              "area" => area,
              "slug" => slug,
              "what" => what,
              "ref" => ref,
              "deferred" => deferred,
              "p" => p,
              "line" => line,
              "by" => by,
              "supersedes" => supersedes,
              "part_id" => part_id,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            _call("dsm.document.list", params, &)
          end

          # One document: its fields, files, what names it and what it names
          #
          # REF is a document's id, name or path (FORMAT.md 2.9; an attachment's too),
          # or a unit (its catalog, its items, its documents: the index and part
          # capabilities), or a row of a unit's catalog (<unit>#<slug>). --json: dsm
          # show's keys for a document; a unit's or a row's as dsm item show's.
          #
          # Method dsm.document.show (dsm document show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param url [Boolean] Print only its link in the anfs ui (ANFS_DSM_UI_URL)
          # @param front_matter [Boolean] Print only its front matter, as JSON
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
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
            front_matter: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "url" => url,
              "front_matter" => front_matter,
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "ref" => ref
            }
            _call("dsm.document.show", params, &)
          end

          # Change a document's fields: its workflow's state, title, tags or more
          #
          # Each FIELD=VALUE in one write and one commit (Dsm-Item: --items', else its
          # item_ids'), any field of its kind's schema, checked by it (dsm schema show
          # anfs/document --store). Its workflow's field (status: an ADR's proposed to
          # accepted, a standard's draft to stable; a unit's state) moves only as its
          # schema's workflow gives (each state in a category), and a kind with the log
          # capability gets a line in its ## Log (--note). A frozen document (an
          # accepted ADR) keeps its body: a new one supersedes it. Empty, or -, takes a
          # field out. --json: {id, path, field, from, to, commit}.
          #
          # Method dsm.document.update (dsm document update; aliases: set). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
          #   trailer) (text; repeatable)
          # @param note [String, Numeric] Why, one line (into the log and the commit's subject) (text)
          # @param if [String, Numeric] Only if its file is this blob (75 when not) (blob)
          # @param items [String, Numeric] The commit's Dsm-Item: trailers (comma-separated) (ids)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric] (required; the argument ref; ref)
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...;
          #   assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            ref:,
            assignment:,
            store: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            note: nil,
            if: nil,
            items: nil,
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
              "items" => items,
              "space" => space,
              "yes" => yes,
              "ref" => ref,
              "assignment" => assignment
            }
            _call("dsm.document.update", params, &)
          end

          # Rewrite the documents' generated parts: each unit's list of its items
          #
          # Method dsm.document.render (dsm document render). Grant: write. Package: anfs/dsm.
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
            _call("dsm.document.render", params, &)
          end

          # A new document at its kind's home, its front matter written
          #
          # Quire's document of --kind's kind: adr (adr/, or docs.adr: the next number,
          # status proposed, today's date, MADR's sections), standard (standards/, draft),
          # guide (guides/), glossary (GLOSSARY.md: FORMAT.md 2.13), note (notes/), or the
          # project's (docs.types). --from: the document whole, as a tool writes it (a
          # generated kind too: release, context), checked by Quire's rules for its kind;
          # --name its file (default: the title's slug). Prints its path, then its ui link
          # (--json: path, kind, url, commit). -n: where it would write, nothing written
          # (--json: exists too; 73 as the write). --attach <kind> <id> [description]:
          # the record's attachment beside it (-n, --from, --replace, --commit as above).
          #
          # Method dsm.document.create (dsm document create; aliases: new). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param kind [String, Numeric] adr standard guide glossary note, the project's (kind)
          # @param attach [String, Numeric] research, review or findings: of the id given (kind)
          # @param from [String, Numeric] The whole document, front matter too (- is stdin) (file)
          # @param name [String, Numeric] Its file's name at its kind's home (<name>.md) (name)
          # @param replace [Boolean] Write over the document of that name
          # @param dry_run [Boolean] Say where it would write; write nothing
          # @param commit [Boolean] Commit it, Dsm-Item: per --items id or --attach's
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param unit [String, Numeric] The unit it belongs to (a standard: its owner) (unit)
          # @param items [String, Numeric] The items it concerns or came from (comma-separated) (ids)
          # @param description [String, Numeric] One sentence: what it says, or concluded (text)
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
            attach: nil,
            from: nil,
            name: nil,
            replace: nil,
            dry_run: nil,
            commit: nil,
            message: nil,
            trailer: nil,
            unit: nil,
            items: nil,
            description: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            title: nil,
            &
          )
            params = {
              "kind" => kind,
              "attach" => attach,
              "from" => from,
              "name" => name,
              "replace" => replace,
              "dry_run" => dry_run,
              "commit" => commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "unit" => unit,
              "items" => items,
              "description" => description,
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "title" => title
            }
            _call("dsm.document.create", params, &)
          end

          # Its docs against their rules: those named, or every one
          #
          # Each document named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method dsm.document.validate (dsm document validate). Grant: read. Package: anfs/dsm.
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
          # @param document [String, Numeric, Array<String, Numeric>] (the argument [document...])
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
            document: nil,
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
              "document" => document
            }
            _call("dsm.document.validate", params, &)
          end
        end

        # dsm attachment: 1 method
        class Attachment < ::Anfs::SDK::Tool
          # The result of dsm.attachment.show: the object with the fields content (String, nil), path (String,
          # nil), size (Numeric, nil), type (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            content: nil,
            path: nil,
            size: nil,
            type: nil
          )

          # One file of a record or a document: its type, size and bytes
          #
          # PATH is a file inside the store (relative to it, or absolute in it) that a
          # record or a document has (FORMAT.md 1, 2.9): in items/ or units/, named for
          # its record, or in the directory beside a document of the same name (notes/x/
          # beside notes/x.md); never one outside it, in a dot-directory, or through a
          # link that leaves it (1). Its type is its extension's: png, jpg, jpeg, gif,
          # webp, svg (else 64). Over ANFS_DSM_ATTACHMENT_MAX bytes it is refused (1). --json:
          # path, type (its media type), size, and content, its bytes in base64, which
          # the ui serves a document's images from.
          #
          # Method dsm.attachment.show (dsm attachment show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param path [String, Numeric] (required; the argument path; path)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            path:,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "path" => path
            }
            _call("dsm.attachment.show", params, &)
          end
        end

        # dsm decision: 1 method
        class Decision < ::Anfs::SDK::Tool
          # The result of dsm.decision.list: a row with the fields by (String, nil), date (String, nil), id
          # (String, nil), justifies (Array<String>), kind (String, nil), line (Numeric, nil), path (String,
          # nil), ref (String, nil), status (String, nil), superseded_by (Array<String>), supersedes
          # (Array<String>), title (String, nil), unit_id (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            by: nil,
            date: nil,
            id: nil,
            justifies: :array,
            kind: nil,
            line: nil,
            path: nil,
            ref: nil,
            status: nil,
            superseded_by: :array,
            supersedes: :array,
            title: nil,
            unit_id: nil
          )

          # The ADRs, newest first: DECISION DATE STATUS UNIT TITLE
          #
          # The source's ADRs (adr/, or store.yml's docs.adr; FORMAT.md 3); the
          # units' decisions (### D<n>.) are wim decision list's. --json adds ref (its
          # path), kind (adr), path, line, by, supersedes, superseded_by and justifies
          # (the standards it justifies).
          #
          # Method dsm.decision.list (dsm decision list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param unit_id [String, Array<String>] Only the rows whose unit_id matches: globs (--unit_id=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param line [String, Array<String>] Only the rows whose line matches: globs (--line=GLOBS)
          # @param by [String, Array<String>] Only the rows whose by matches: globs (--by=GLOBS)
          # @param supersedes [String, Array<String>] Only the rows whose supersedes matches: globs
          #   (--supersedes=GLOBS)
          # @param superseded_by [String, Array<String>] Only the rows whose superseded_by matches: globs
          #   (--superseded_by=GLOBS)
          # @param justifies [String, Array<String>] Only the rows whose justifies matches: globs
          #   (--justifies=GLOBS)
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
            store: nil,
            space: nil,
            yes: nil,
            id: nil,
            date: nil,
            status: nil,
            unit_id: nil,
            title: nil,
            ref: nil,
            kind: nil,
            path: nil,
            line: nil,
            by: nil,
            supersedes: nil,
            superseded_by: nil,
            justifies: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            dir: nil,
            &
          )
            params = {
              "store" => store,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "date" => date,
              "status" => status,
              "unit_id" => unit_id,
              "title" => title,
              "ref" => ref,
              "kind" => kind,
              "path" => path,
              "line" => line,
              "by" => by,
              "supersedes" => supersedes,
              "superseded_by" => superseded_by,
              "justifies" => justifies,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            _call("dsm.decision.list", params, &)
          end
        end

        # dsm record: 9 methods
        class Record < ::Anfs::SDK::Tool
          # The result of dsm.record.list: a row with the fields blob (String, nil), body (String, nil), commit
          # (String, nil), done_tasks_count (Numeric, nil), fields (Hash, nil), file (String, nil), files
          # (Array<String>), git (Hash, nil), id (String, nil), links (Hash, nil), markers (Hash, nil), name
          # (String, nil), path (String, nil), store (String, nil), tasks_count (Numeric, nil), text (String,
          # nil), title (String, nil), type (String, nil), url (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            blob: nil,
            body: nil,
            commit: nil,
            done_tasks_count: nil,
            fields: nil,
            file: nil,
            files: :array,
            git: nil,
            id: nil,
            links: nil,
            markers: nil,
            name: nil,
            path: nil,
            store: nil,
            tasks_count: nil,
            text: nil,
            title: nil,
            type: nil,
            url: nil
          )

          # The result of dsm.record.show: the object with the fields attached_to (String, nil), backlinks
          # (Array<Hash>), blob (String, nil), body (String, nil), branches (Array<String>), commit (String,
          # nil), commit_log (Array<Hash>), created_at (String, nil), decision_ids (Array<String>),
          # decision_makers (String, nil), description (String, nil), documents (Array<Hash>), fields (Hash),
          # files (Array<String>), frozen (Boolean, nil), generated (String, nil), id (String, nil), item_ids
          # (Array<String>), justifies (Array<String>), kind (String, nil), linked_from (Array<String>),
          # links_to (Array<String>), name (String, nil), path (String, nil), refs (Array<Hash>), sections
          # (Hash), status (String, nil), superseded_by (Array<String>), superseded_ids (Array<String>), tags
          # (Array<String>), title (String, nil), type (String, nil), unit_id (String, nil), updated (String,
          # nil), url (String, nil), verified (String, nil), version (String, nil).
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
            blob: nil,
            body: nil,
            branches: :array,
            commit: nil,
            commit_log: ::Anfs::SDK::Result.many(
              merged: nil,
              repo: nil,
              sha: nil,
              subject: nil
            ),
            created_at: nil,
            decision_ids: :array,
            decision_makers: nil,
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
            fields: nil,
            files: :array,
            frozen: nil,
            generated: nil,
            id: nil,
            item_ids: :array,
            justifies: :array,
            kind: nil,
            linked_from: :array,
            links_to: :array,
            name: nil,
            path: nil,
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
            sections: nil,
            status: nil,
            superseded_by: :array,
            superseded_ids: :array,
            tags: :array,
            title: nil,
            type: nil,
            unit_id: nil,
            updated: nil,
            url: nil,
            verified: nil,
            version: nil
          )

          # The result of dsm.record.resolve: a row with the fields fields (Hash, nil), id (String, nil), own
          # (Boolean, nil), path (String, nil), ref (String, nil), status (String, nil), store (String, nil),
          # store_id (String, nil), type (String, nil).
          ResolveResult = ::Anfs::SDK::Result.define(
            fields: nil,
            id: nil,
            own: nil,
            path: nil,
            ref: nil,
            status: nil,
            store: nil,
            store_id: nil,
            type: nil
          )

          # The records of the types dsm keeps: RECORD TYPE NAME TITLE
          #
          # The source's (DIR, --store's, --space's, else the current directory's), from
          # its index, by path. --type: those types only (a type or its noun; a comma
          # list). --where KEY=V[,V...]: those whose front matter KEY is one of
          # the values (a list: holds one; KEY=: has none); again: each. --keys:
          # those keys only in fields, and body (its body) and git (what git says of
          # it: commits, each commit of the store's repos whose Dsm-Item: names it,
          # its id, its name or <id>#<anchor>: {repo, sha, merged, subject, ref};
          # branches, those whose names name it, repo:branch), text (its file as it
          # is) and files (its files beside it: file, part, text), those two with
          # --json alone. --json: id, type, name
          # (the word it is said by), title, path, url, store, fields (its
          # front matter), markers (its bold markers: **Name:** paragraphs, each its
          # text and line), done_tasks_count and tasks_count (## Tasks), links (its link
          # fields' ids), commit and blob (what it was read from), file (its path in
          # the store). --up: the stores
          # above too, nearest first; --at: as the store's commit rev held them.
          #
          # Method dsm.record.list (dsm list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param sql [String, Numeric] A tool's SQL over the index, read-only (- stdin; README, The index)
          #   (file)
          # @param view [String, Numeric] A tool's view's rows, --json (dsm view list) (tool)
          # @param where [String, Numeric, Array<String, Numeric>] Only those whose KEY is one of the values
          #   (KEY=: none); once per key (key=values; repeatable)
          # @param keys [String, Numeric] Only these front matter keys in fields; body, git, text, files: those
          #   too (keys)
          # @param up [Boolean] The stores above it too, to the top (each row's store)
          # @param at [String, Numeric] The records at the store's commit rev (no git) (rev)
          # @param store [String, Numeric] From anywhere: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param fields [String, Array<String>] Only the rows whose fields matches: globs (--fields=GLOBS)
          # @param markers [String, Array<String>] Only the rows whose markers matches: globs (--markers=GLOBS)
          # @param done_tasks_count [String, Array<String>] Only the rows whose done_tasks_count matches: globs
          #   (--done_tasks_count=GLOBS)
          # @param tasks_count [String, Array<String>] Only the rows whose tasks_count matches: globs
          #   (--tasks_count=GLOBS)
          # @param links [String, Array<String>] Only the rows whose links matches: globs (--links=GLOBS)
          # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
          # @param blob [String, Array<String>] Only the rows whose blob matches: globs (--blob=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param body [String, Array<String>] Only the rows whose body matches: globs (--body=GLOBS)
          # @param git [String, Array<String>] Only the rows whose git matches: globs (--git=GLOBS)
          # @param text [String, Array<String>] Only the rows whose text matches: globs (--text=GLOBS)
          # @param files [String, Array<String>] Only the rows whose files matches: globs (--files=GLOBS)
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
            sql: nil,
            view: nil,
            where: nil,
            keys: nil,
            up: nil,
            at: nil,
            store: nil,
            space: nil,
            yes: nil,
            id: nil,
            type: nil,
            name: nil,
            title: nil,
            path: nil,
            url: nil,
            fields: nil,
            markers: nil,
            done_tasks_count: nil,
            tasks_count: nil,
            links: nil,
            commit: nil,
            blob: nil,
            file: nil,
            body: nil,
            git: nil,
            text: nil,
            files: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            dir: nil,
            &
          )
            params = {
              "sql" => sql,
              "view" => view,
              "where" => where && Array(where),
              "keys" => keys,
              "up" => up,
              "at" => at,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "type" => type,
              "name" => name,
              "title" => title,
              "path" => path,
              "url" => url,
              "fields" => fields,
              "markers" => markers,
              "done_tasks_count" => done_tasks_count,
              "tasks_count" => tasks_count,
              "links" => links,
              "commit" => commit,
              "blob" => blob,
              "file" => file,
              "body" => body,
              "git" => git,
              "text" => text,
              "files" => files,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            _call("dsm.record.list", params, &)
          end

          # One record or document: its fields, files, documents and refs
          #
          # REF is an id, a name (the one record that has it: never reused), a path or
          # <id>#<anchor>; a document's (an attachment's too)
          # path (FORMAT.md 2.9) is the document (its fields, what names it; --front-
          # matter: its front matter whole, as JSON). A record's --json: id,
          # name, type, path, url, title, blob, commit, branches and
          # commit_log (what git says of it), files (its attachments beside it),
          # documents, refs, backlinks, body, sections (its ## sections by heading),
          # fields (its front matter) and version (the store's, as dsm index --json
          # gives it). --text: its file as it is.
          #
          # Method dsm.record.show (dsm show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param text [Boolean] Print its file as it is
          # @param url [Boolean] Print only its link in the anfs ui (ANFS_DSM_UI_URL)
          # @param front_matter [Boolean] Print only a document's front matter, as JSON
          # @param up [Boolean] Look for REF in the stores above too, nearest first
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric] (required; the argument ref; ref)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            ref:,
            text: nil,
            url: nil,
            front_matter: nil,
            up: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "text" => text,
              "url" => url,
              "front_matter" => front_matter,
              "up" => up,
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "ref" => ref
            }
            _call("dsm.record.show", params, &)
          end

          # A new record of a type dsm keeps, placed by its declaration
          #
          # KEY=VALUE: its front matter's values (as update's), written by dsm after
          # type: (its type's noun) in the order given; --body-from: its body; --from:
          # its text whole (front matter and body), the values set on it. dsm places
          # it (the type's place:), gives its id (the store's prefix and a hash; a
          # named type's: --name, else its front matter's id) and its name by the
          # type's alias: rule (an empty name field is given a word no record has, two
          # or three once the words are spent), and writes generated: for an agent
          # (ANFS_ACTOR). 73: its file is there, or a given name is held. Prints its
          # path, then its link in the anfs ui; --json: id, type, name, path, url, commit.
          #
          # Method dsm.record.create (dsm create; aliases: new). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param type [String, Numeric] The record's type (dsm record list --type) (type)
          # @param from [String, Numeric] Its text whole, front matter too (- is stdin) (file)
          # @param body_from [String, Numeric] Its body (- is stdin) (file)
          # @param slug [String, Numeric] Its file's slug (default: its title's) (slug)
          # @param name [String, Numeric] Its name (a named type's: its id) (name)
          # @param words [String, Numeric] The words its name is given from (default: core's) (file)
          # @param commit [Boolean] Commit it
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param items [String, Numeric] The commit's Dsm-Item: trailers (default: its id; --commit) (ids)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (the argument [assignment...];
          #   assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            type: nil,
            from: nil,
            body_from: nil,
            slug: nil,
            name: nil,
            words: nil,
            commit: nil,
            message: nil,
            items: nil,
            trailer: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            assignment: nil,
            &
          )
            params = {
              "type" => type,
              "from" => from,
              "body_from" => body_from,
              "slug" => slug,
              "name" => name,
              "words" => words,
              "commit" => commit,
              "message" => message,
              "items" => items,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "assignment" => assignment
            }
            _call("dsm.record.create", params, &)
          end

          # Change a record: its front matter, its body, or its text whole
          #
          # KEY=VALUE sets a front matter key (VALUE as YAML: done, "a: b", [a, b],
          # JSON; written in dsm's form: flow lists and maps, a reference's map
          # {store_id, record_id}; a key it lacks goes before generated:), KEY= takes
          # it out; --from: its text whole (front matter and body, its id kept);
          # --body-from: its body (below the front matter). --if BLOB: refused (75)
          # when its file is no longer that blob (what was read is stale). Its name
          # made right by its type's rule (one another record has refused, 73; an
          # empty one given a word). A title changed renames its file by its type's
          # place: (the new title's slug, in its directory; one there already refused,
          # 73), the old path's deletion in its commit. Written, not committed: dsm
          # record commit, or --commit. --json: id, type, name, path, blob, commit,
          # changed, moved_from (the old path, when renamed). --no-refresh: the record
          # found in the index as it is (a batch of writes, its own --if each: dsm index
          # once after it), brought current only when it is not there.
          #
          # Method dsm.record.update (dsm update; aliases: set). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param from [String, Numeric] Its text whole (- is stdin) (file)
          # @param no_refresh [Boolean] Find it in the index as it is (a batch: dsm index after)
          # @param body_from [String, Numeric] Its body (- is stdin) (file)
          # @param if [String, Numeric] Only if its file is this blob (75 when not) (blob)
          # @param words [String, Numeric] The words its name is given from (default: core's) (file)
          # @param commit [Boolean] Commit it
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param items [String, Numeric] The commit's Dsm-Item: trailers (default: its id; --commit) (ids)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric] (required; the argument ref; ref)
          # @param assignment [String, Numeric, Array<String, Numeric>] (the argument [assignment...];
          #   assignment)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            ref:,
            from: nil,
            no_refresh: nil,
            body_from: nil,
            if: nil,
            words: nil,
            commit: nil,
            message: nil,
            items: nil,
            trailer: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            assignment: nil,
            &
          )
            params = {
              "from" => from,
              "no_refresh" => no_refresh,
              "body_from" => body_from,
              "if" => binding.local_variable_get(:if),
              "words" => words,
              "commit" => commit,
              "message" => message,
              "items" => items,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "ref" => ref,
              "assignment" => assignment
            }
            _call("dsm.record.update", params, &)
          end

          # Where references are: REF STATUS STORE RECORD TYPE
          #
          # Each REF (an id, <store>:<id>, an id of another store by its prefix:
          # FORMAT.md 2.11) as the source's store resolves it: STATUS found, missing
          # (no such record), nostore (its store is not on this machine) or ambiguous
          # (a bare id whose prefix is several stores'). --json adds own (the source's
          # own store), store_id, path and fields (its front matter).
          #
          # Method dsm.record.resolve (dsm resolve). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param own [String, Array<String>] Only the rows whose own matches: globs (--own=GLOBS)
          # @param store_id [String, Array<String>] Only the rows whose store_id matches: globs
          #   (--store_id=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param fields [String, Array<String>] Only the rows whose fields matches: globs (--fields=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param ref_arg [String, Numeric, Array<String, Numeric>] (required; the argument ref...; ref)
          # @return [Array<ResolveResult>, Anfs::SDK::Page] a row each: the fields are ResolveResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def resolve(
            ref_arg:,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            ref: nil,
            status: nil,
            id: nil,
            type: nil,
            own: nil,
            store_id: nil,
            path: nil,
            fields: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "ref" => ref,
              "status" => status,
              "id" => id,
              "type" => type,
              "own" => own,
              "store_id" => store_id,
              "path" => path,
              "fields" => fields,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "ref_arg" => ref_arg
            }
            _call("dsm.record.resolve", params, &)
          end

          # Commit records in one commit, a Dsm-Item: per item
          #
          # Each REF a record (id, name, path) or a file of the store; git add, then
          # git commit --only of their files, with -m's subject and a Dsm-Item:
          # trailer per id of --items (default: the records named). --json: commit,
          # paths. --no-refresh: the records found in the index as it is (record update's).
          #
          # Method dsm.record.commit (dsm commit). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param no_refresh [Boolean] Find them in the index as it is (record update's)
          # @param message [String, Numeric] The commit's subject (text)
          # @param items [String, Numeric] Its Dsm-Item: trailers (comma-separated; default: the records named)
          #   (ids)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer (give it once per trailer)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric, Array<String, Numeric>] (required; the argument ref...; ref)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def commit(
            ref:,
            no_refresh: nil,
            message: nil,
            items: nil,
            trailer: nil,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "no_refresh" => no_refresh,
              "message" => message,
              "items" => items,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "ref" => ref
            }
            _call("dsm.record.commit", params, &)
          end

          # Ask the person questions about a record, answered beside it in the ui
          #
          # A round of questions in <id>.qa.yml beside the record (FORMAT.md 2.10: any
          # record with an id), numbered on from its last (Q1, Q2, ...: the record's
          # prose refers to them): one
          # from --question (--type bool, select, multi or text, the default; --options
          # a,b,c for select and multi), or every one of --from FILE (- is stdin; YAML: a
          # list of {prompt, type, options}, or {questions: [...]}). One commit of the
          # file with Dsm-Item: <id>, then a question.asked event. Prints the ids and
          # the record's link in the anfs ui (ANFS_DSM_UI_URL), where the answer panel is;
          # then run dsm wait <id> in the background. --json: {id, path, round,
          # questions, commit, url}.
          #
          # Method dsm.record.ask (dsm ask). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
          #   trailer) (text; repeatable)
          # @param question [String, Numeric] The question (one; more with --from) (text)
          # @param type [String, Numeric] bool, select, multi or text (the default) (type)
          # @param options [String, Numeric] select's and multi's choices, comma-separated (list)
          # @param from [String, Numeric] The questions as YAML (- is stdin) (file)
          # @param by [String, Numeric] Who asks (default ANFS_ACTOR, else human:<user>) (actor)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ask(
            id:,
            store: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            question: nil,
            type: nil,
            options: nil,
            from: nil,
            by: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "question" => question,
              "type" => type,
              "options" => options,
              "from" => from,
              "by" => by,
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.record.ask", params, &)
          end

          # Answer a record's question: the one write path, the ui's and yours
          #
          # Writes the answer into the record's <id>.qa.yml: value (bool true or false;
          # select one of its options; multi a comma list of them, - for none; text
          # any), answered_by and answered_at, state answered; --note a note (alone it
          # changes only the note; - takes it out); --discuss sends it back to a
          # conversation (state discuss, a value optional); --withdraw takes it back
          # (the asker's). One commit with Dsm-Item: <id>, then a question.answered
          # event (data: question, state, round), which wakes dsm wait. --json:
          # {id, question, path, state, commit}.
          #
          # Method dsm.record.answer (dsm answer). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (once per
          #   trailer) (text; repeatable)
          # @param note [String, Numeric] A note with it (free text) (text)
          # @param discuss [Boolean] Send it back to a conversation: state discuss
          # @param withdraw [Boolean] Take the question back: state withdrawn
          # @param by [String, Numeric] Who answers (default ANFS_ACTOR, else human:<user>) (actor)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @param question [String, Numeric] (required; the argument question; question)
          # @param value [String, Numeric] (the argument [value])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def answer(
            id:,
            question:,
            store: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            note: nil,
            discuss: nil,
            withdraw: nil,
            by: nil,
            space: nil,
            yes: nil,
            value: nil,
            &
          )
            params = {
              "store" => store,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "note" => note,
              "discuss" => discuss,
              "withdraw" => withdraw,
              "by" => by,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "question" => question,
              "value" => value
            }
            _call("dsm.record.answer", params, &)
          end

          # Wait until a record's questions are answered
          #
          # Waits for the questions open now: exit 0 once all of them (--answered any:
          # one) are no longer open (answered, to discuss or withdrawn), 1 at the
          # timeout; 0 at once when none is open. Built to run as a background
          # command. Woken by the question.answered and question.asked events of the
          # record (the source's space), any source.pulled, and a change of the file (a
          # pull); the file is read again then, never on a timer. Then prints those
          # questions (--json: dsm question list's rows).
          #
          # Method dsm.record.wait (dsm wait). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param answered [String, Numeric] all (the default) or any (which)
          # @param timeout [String, Numeric] Give up after this long (default 3600) (secs)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def wait(
            id:,
            store: nil,
            answered: nil,
            timeout: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "answered" => answered,
              "timeout" => timeout,
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.record.wait", params, &)
          end
        end

        # dsm view: 1 method
        class View < ::Anfs::SDK::Tool
          # The result of dsm.view.list: a row with the fields file (String, nil), package (String, nil), rows
          # (String, nil), tool (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            file: nil,
            package: nil,
            rows: nil,
            tool: nil
          )

          # The views the installed packages declare: TOOL PACKAGE FROM
          #
          # A package's meta.dsm.view (its package.yml): its SQL over the index and the
          # view whose rows dsm record list --view <tool> gives (FROM), named for the
          # package (anfs/wim's is wim); its kinds: the same SQL's view of another kind,
          # named <package>.<kind> (wim.units). --json: tool, package, rows and file
          # (the SQL's path).
          #
          # Method dsm.view.list (dsm view list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param tool [String, Array<String>] Only the rows whose tool matches: globs (--tool=GLOBS)
          # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
          # @param rows [String, Array<String>] Only the rows whose rows matches: globs (--rows=GLOBS)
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
            yes: nil,
            tool: nil,
            package: nil,
            rows: nil,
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
              "yes" => yes,
              "tool" => tool,
              "package" => package,
              "rows" => rows,
              "file" => file,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("dsm.view.list", params, &)
          end
        end

        # dsm question: 3 methods
        class Question < ::Anfs::SDK::Tool
          # The result of dsm.question.show: the object with the fields answered_at (String, nil), answered_by
          # (String, nil), asked_at (String, nil), asked_by (String, nil), id (String, nil), item_state (String,
          # nil), kind (String, nil), note (String, nil), options (Array<String>), prompt (String, nil),
          # record_id (String, nil), round (Numeric, nil), session_id (String, nil), state (String, nil), title
          # (String, nil), unit_id (String, nil), url (String, nil), value (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            answered_at: nil,
            answered_by: nil,
            asked_at: nil,
            asked_by: nil,
            id: nil,
            item_state: nil,
            kind: nil,
            note: nil,
            options: :array,
            prompt: nil,
            record_id: nil,
            round: nil,
            session_id: nil,
            state: nil,
            title: nil,
            unit_id: nil,
            url: nil,
            value: nil
          )

          # The result of dsm.question.validate: a row with the fields detail (String, nil), field (String,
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

          # Questions of a source or record: QUESTION ITEM STATE TYPE ANSWER PROMPT
          #
          # Every record's <id>.qa.yml's questions, the oldest asked first. --state
          # open,discuss filters. --json: a row per question: item (the record's id),
          # title, item_state (its state: field), unit, url (the record's page), file,
          # round, id, prompt, type, options, state,
          # value (true/false, a string, a list), note, asked_by, session, asked_at,
          # answered_by, answered_at.
          #
          # Method dsm.question.list (dsm question list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param state [String, Numeric] Only these: open, answered, discuss, withdrawn (comma-separated)
          #   (states)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (the argument [id]; id)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            store: nil,
            state: nil,
            space: nil,
            yes: nil,
            id: nil,
            &
          )
            params = {
              "store" => store,
              "state" => state,
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.question.list", params, &)
          end

          # One question: its prompt, its choices, its answer and who gave it
          #
          # Record ID's question QUESTION (Q<n>), from its <id>.qa.yml: its fields as
          # dsm question list's row, the record's title and state, its link in the
          # anfs ui (the record's page, where the answer panel is). --json: the row.
          #
          # Method dsm.question.show (dsm question show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Its id, wsm repository id or label (default: here) (store)
          # @param space [String, Numeric] The source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @param question [String, Numeric] (required; the argument question; question)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            id:,
            question:,
            store: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "question" => question
            }
            _call("dsm.question.show", params, &)
          end

          # Its questions against their rules: those named, or every one
          #
          # Each question named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method dsm.question.validate (dsm question validate). Grant: read. Package: anfs/dsm.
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
          # @param question [String, Numeric, Array<String, Numeric>] (the argument [question...]; question)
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
            question: nil,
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
              "question" => question
            }
            _call("dsm.question.validate", params, &)
          end
        end

        # dsm notice: 7 methods
        class Notice < ::Anfs::SDK::Tool
          # The result of dsm.notice.list: a row with the fields asker (String, nil), audience (Array<String>),
          # comments_due_on (String, nil), consulted_ids (Array<String>), date (String, nil), document (String,
          # nil), expires_on (String, nil), id (String, nil), in_force (Boolean, nil), informed_ids
          # (Array<String>), owed (Boolean, nil), path (String, nil), pending (Numeric, nil), posted_at (String,
          # nil), poster_id (String, nil), register (String, nil), responsible_ids (Array<String>), role
          # (String, nil), state (String, nil), status (String, nil), summary (String, nil), superseded_by
          # (Array<String>), superseded_id (String, nil), title (String, nil), url (String, nil), visible
          # (Boolean, nil), written (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            asker: nil,
            audience: :array,
            comments_due_on: nil,
            consulted_ids: :array,
            date: nil,
            document: nil,
            expires_on: nil,
            id: nil,
            in_force: nil,
            informed_ids: :array,
            owed: nil,
            path: nil,
            pending: nil,
            posted_at: nil,
            poster_id: nil,
            register: nil,
            responsible_ids: :array,
            role: nil,
            state: nil,
            status: nil,
            summary: nil,
            superseded_by: :array,
            superseded_id: nil,
            title: nil,
            url: nil,
            visible: nil,
            written: nil
          )

          # The result of dsm.notice.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Post a notice to the register: what everyone is expected to know
          #
          # Written to the register the asking space resolves to (its dsm.stores.register,
          # up the tree; the top's document store by default) as notices/<id>.yml, an id with
          # the register's prefix; one commit with Dsm-Item: <id>, then a
          # notice.posted event. --summary is what it says, enough to act on without
          # the document; --document the canonical one, {store, id} (FORMAT.md 2.11).
          # --audience all (the default) or spaces; RACI: --responsible must act (an item
          # of theirs whose refs: names the notice), --consulted must respond (dsm
          # notice respond), --informed are told; the poster is accountable. Anyone
          # may inform; naming a space Responsible or Consulted needs authority over it:
          # the poster is it or above it, or its space.yml (or one above it) grants it
          # (dsm.notices.demand). --comment-by (or --proposed): a proposal, final with
          # dsm notice finalize; else final now. --supersedes: an earlier notice, out of
          # force once this one is final. --expires: in force through that day.
          #
          # Method dsm.notice.post (dsm notice post). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] A store (any of its names): its space asks (store)
          # @param summary [String, Numeric] What it says (markdown) (text)
          # @param document [String, Numeric] The canonical document: {store: S, id: X}, S:X or an id (ref)
          # @param audience [String, Numeric] all (the default), or spaces, comma-separated (spaces)
          # @param responsible [String, Numeric] Must act on it (comma-separated) (spaces)
          # @param consulted [String, Numeric] Must respond to it (comma-separated) (spaces)
          # @param informed [String, Numeric] Told; nothing owed (comma-separated) (spaces)
          # @param comment_by [String, Numeric] A proposal, open for comment until then (YYYY-MM-DD) (date)
          # @param proposed [Boolean] A proposal with no comment period
          # @param supersedes [String, Numeric] The notice this one replaces (id)
          # @param expires [String, Numeric] In force through this day (YYYY-MM-DD) (date)
          # @param no_commit [Boolean] Write the files; commit nothing
          # @param message [String, Numeric] The commit's subject (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param title [String, Numeric, Array<String, Numeric>] (required; the argument title...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def post(
            title:,
            store: nil,
            summary: nil,
            document: nil,
            audience: nil,
            responsible: nil,
            consulted: nil,
            informed: nil,
            comment_by: nil,
            proposed: nil,
            supersedes: nil,
            expires: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "summary" => summary,
              "document" => document,
              "audience" => audience,
              "responsible" => responsible,
              "consulted" => consulted,
              "informed" => informed,
              "comment_by" => comment_by,
              "proposed" => proposed,
              "supersedes" => supersedes,
              "expires" => expires,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "space" => space,
              "yes" => yes,
              "title" => title
            }
            _call("dsm.notice.post", params, &)
          end

          # The register, in order: NOTICE STATE DATE POSTED_BY ROLE STATUS TITLE
          #
          # Every notice of the asking space's register as posted, oldest first:
          # proposals, final notices, withdrawals, supersessions. STATE is proposed,
          # final, withdrawn, superseded (a final notice supersedes it) or expired (past
          # its expires). ROLE and STATUS are the asking space's: responsible (pending,
          # acknowledged, commented, acting, done), consulted (pending, acknowledged,
          # commented), informed, accountable (the poster). --in-force: final, not
          # superseded or expired, and visible to the asking space (the audience is all,
          # or it, a space above it or below it is named): what a newcomer reads first.
          # --json adds summary, audience, responsible_ids, consulted_ids, informed_ids,
          # comments_due_on, expires_on, superseded_id, superseded_by, document, visible, in_force, owed (a
          # response or action due from the asking space), pending (the addressed
          # spaces still pending), written (the state as written), path, url, asker
          # (the asking space) and register.
          #
          # Method dsm.notice.list (dsm notice list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] A store (any of its names): its space asks (store)
          # @param in_force [Boolean] Only what is in force for the asking space
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param poster_id [String, Array<String>] Only the rows whose poster_id matches: globs
          #   (--poster_id=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param summary [String, Array<String>] Only the rows whose summary matches: globs (--summary=GLOBS)
          # @param posted_at [String, Array<String>] Only the rows whose posted_at matches: globs
          #   (--posted_at=GLOBS)
          # @param audience [String, Array<String>] Only the rows whose audience matches: globs
          #   (--audience=GLOBS)
          # @param responsible_ids [String, Array<String>] Only the rows whose responsible_ids matches: globs
          #   (--responsible_ids=GLOBS)
          # @param consulted_ids [String, Array<String>] Only the rows whose consulted_ids matches: globs
          #   (--consulted_ids=GLOBS)
          # @param informed_ids [String, Array<String>] Only the rows whose informed_ids matches: globs
          #   (--informed_ids=GLOBS)
          # @param comments_due_on [String, Array<String>] Only the rows whose comments_due_on matches: globs
          #   (--comments_due_on=GLOBS)
          # @param expires_on [String, Array<String>] Only the rows whose expires_on matches: globs
          #   (--expires_on=GLOBS)
          # @param superseded_id [String, Array<String>] Only the rows whose superseded_id matches: globs
          #   (--superseded_id=GLOBS)
          # @param superseded_by [String, Array<String>] Only the rows whose superseded_by matches: globs
          #   (--superseded_by=GLOBS)
          # @param document [String, Array<String>] Only the rows whose document matches: globs
          #   (--document=GLOBS)
          # @param visible [String, Array<String>] Only the rows whose visible matches: globs (--visible=GLOBS)
          # @param owed [String, Array<String>] Only the rows whose owed matches: globs (--owed=GLOBS)
          # @param pending [String, Array<String>] Only the rows whose pending matches: globs (--pending=GLOBS)
          # @param written [String, Array<String>] Only the rows whose written matches: globs (--written=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param asker [String, Array<String>] Only the rows whose asker matches: globs (--asker=GLOBS)
          # @param register [String, Array<String>] Only the rows whose register matches: globs
          #   (--register=GLOBS)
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
            in_force: nil,
            space: nil,
            yes: nil,
            id: nil,
            state: nil,
            date: nil,
            poster_id: nil,
            role: nil,
            status: nil,
            title: nil,
            summary: nil,
            posted_at: nil,
            audience: nil,
            responsible_ids: nil,
            consulted_ids: nil,
            informed_ids: nil,
            comments_due_on: nil,
            expires_on: nil,
            superseded_id: nil,
            superseded_by: nil,
            document: nil,
            visible: nil,
            owed: nil,
            pending: nil,
            written: nil,
            path: nil,
            url: nil,
            asker: nil,
            register: nil,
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
              "in_force" => in_force,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "state" => state,
              "date" => date,
              "poster_id" => poster_id,
              "role" => role,
              "status" => status,
              "title" => title,
              "summary" => summary,
              "posted_at" => posted_at,
              "audience" => audience,
              "responsible_ids" => responsible_ids,
              "consulted_ids" => consulted_ids,
              "informed_ids" => informed_ids,
              "comments_due_on" => comments_due_on,
              "expires_on" => expires_on,
              "superseded_id" => superseded_id,
              "superseded_by" => superseded_by,
              "document" => document,
              "visible" => visible,
              "owed" => owed,
              "pending" => pending,
              "written" => written,
              "path" => path,
              "url" => url,
              "asker" => asker,
              "register" => register,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("dsm.notice.list", params, &)
          end

          # One notice: what it says, and each addressed space's status
          #
          # Its fields, its summary, then RACI: each space, its role and its status, read
          # from the responses (notices/<id>.qa.yml) and the items whose refs: name it
          # (every store's index), never kept by hand; Named by: everything that names
          # it. --json: list's keys, plus statuses (space, role, status, question,
          # response, items), questions, uptake, file, register, register_repo.
          #
          # Method dsm.notice.show (dsm notice show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] A store (any of its names): its space asks (store)
          # @param url [Boolean] Print only its link in the anfs ui (ANFS_DSM_UI_URL)
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            id:,
            store: nil,
            url: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "url" => url,
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.notice.show", params, &)
          end

          # Respond to a notice as a Responsible or Consulted space
          #
          # Acknowledges it (--ack no takes that back) with --comment, a comment (- takes
          # it out); --discuss asks to talk it over. Written into notices/<id>.qa.yml
          # (the question of the asking space, or --question's: the ui's answer panel),
          # one commit with Dsm-Item: <id>, then a notice.responded event. A
          # Responsible space acts through an item of its own whose refs: names the
          # notice: that is its acting and done.
          #
          # Method dsm.notice.respond (dsm notice respond). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] A store (any of its names): its space asks (store)
          # @param comment [String, Numeric] A comment with it (- takes it out) (text)
          # @param ack [String, Numeric] Acknowledged: yes (the default) or no (yesno)
          # @param discuss [Boolean] Ask to talk it over
          # @param question [String, Numeric] The question answered (Q<n>), in place of the asking space's (q)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def respond(
            id:,
            store: nil,
            comment: nil,
            ack: nil,
            discuss: nil,
            question: nil,
            no_commit: nil,
            trailer: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "comment" => comment,
              "ack" => ack,
              "discuss" => discuss,
              "question" => question,
              "no_commit" => no_commit,
              "trailer" => trailer && Array(trailer),
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.notice.respond", params, &)
          end

          # Make a proposal final: in force from now
          #
          # The poster's (or a space above it). Held while its comment period is open
          # and a Consulted space has not responded. One commit, then notice.finalized.
          #
          # Method dsm.notice.finalize (dsm notice finalize). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] A store (any of its names): its space asks (store)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def finalize(
            id:,
            store: nil,
            no_commit: nil,
            trailer: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "no_commit" => no_commit,
              "trailer" => trailer && Array(trailer),
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.notice.finalize", params, &)
          end

          # Withdraw a notice: out of force, kept in the register
          #
          # The poster's (or a space above it). One commit, then notice.withdrawn.
          #
          # Method dsm.notice.withdraw (dsm notice withdraw). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] A store (any of its names): its space asks (store)
          # @param reason [String, Numeric] Why (text)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id; id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def withdraw(
            id:,
            store: nil,
            reason: nil,
            no_commit: nil,
            trailer: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "store" => store,
              "reason" => reason,
              "no_commit" => no_commit,
              "trailer" => trailer && Array(trailer),
              "space" => space,
              "yes" => yes,
              "id" => id
            }
            _call("dsm.notice.withdraw", params, &)
          end

          # Its register against their rules: those named, or every one
          #
          # Each notice named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method dsm.notice.validate (dsm notice validate). Grant: read. Package: anfs/dsm.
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
          # @param notice [String, Numeric, Array<String, Numeric>] (the argument [notice...]; notice)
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
            notice: nil,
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
              "notice" => notice
            }
            _call("dsm.notice.validate", params, &)
          end
        end

        # dsm store: 5 methods
        class Store < ::Anfs::SDK::Tool
          # The result of dsm.store.list: a row with the fields above (Array<String>), deprecated
          # (Array<String>), file (String, nil), format (String, nil), id (String, nil), ids (Array<String>),
          # kind (String, nil), prefix (String, nil), repos (Array<String>), rules (Hash, nil), settings
          # (String, nil), source (String, nil), source_id (String, nil), space (String, nil), spaces (Hash,
          # nil), store (String, nil), up (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            above: :array,
            deprecated: :array,
            file: nil,
            format: nil,
            id: nil,
            ids: :array,
            kind: nil,
            prefix: nil,
            repos: :array,
            rules: nil,
            settings: nil,
            source: nil,
            source_id: nil,
            space: nil,
            spaces: nil,
            store: nil,
            up: nil
          )

          # The result of dsm.store.show: the object with the fields above (Array<Hash>), adr (Hash), deprecated
          # (Array<String>), docs (String, nil), file (String, nil), for_space (String, nil), format (String,
          # nil), id (String, nil), id_pattern (String, nil), kind (String, nil), planned (Array<String>),
          # prefix (String, nil), priorities (Hash), register (String, nil), repos (Array<Hash>), rules (Hash),
          # settings (String, nil), source (Hash), space (String, nil), store (String, nil), unresolved
          # (Array<Hash>).
          #
          # ShowResult::AboveItem: id (String, nil), path (String, nil), source_id (String, nil), space (String,
          # nil), store (String, nil).
          #
          # ShowResult::Adr: dir (String, nil), pattern (String, nil).
          #
          # ShowResult::ReposItem: common (String, nil), id (String, nil), path (String, nil).
          #
          # ShowResult::Source: id (String, nil), path (String, nil).
          #
          # ShowResult::UnresolvedItem: id (String, nil), severity (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            above: ::Anfs::SDK::Result.many(
              id: nil,
              path: nil,
              source_id: nil,
              space: nil,
              store: nil
            ),
            adr: ::Anfs::SDK::Result.one(
              dir: nil,
              pattern: nil
            ),
            deprecated: :array,
            docs: nil,
            file: nil,
            for_space: nil,
            format: nil,
            id: nil,
            id_pattern: nil,
            kind: nil,
            planned: :array,
            prefix: nil,
            priorities: nil,
            register: nil,
            repos: ::Anfs::SDK::Result.many(
              common: nil,
              id: nil,
              path: nil
            ),
            rules: nil,
            settings: nil,
            source: ::Anfs::SDK::Result.one(
              id: nil,
              path: nil
            ),
            space: nil,
            store: nil,
            unresolved: ::Anfs::SDK::Result.many(
              id: nil,
              severity: nil
            )
          )

          # The document stores: STORE SPACE KIND SOURCE REPOS
          #
          # Found through wsm (wsm ls, wsm repo list): the repository each space's
          # space.yml names in dsm.stores (docs:, register:) is a store, named by its
          # prefix (its store.yml). KIND is docs, or register (a register that is
          # no space's docs: store.yml and notices/). REPOS are the
          # repos whose commits count for its items: its space's tree (each repository
          # by the nearest store up the tree), its source: entries among them. --json's up is
          # the store above it (its parent space's docs), above every one up to the top;
          # spaces each installed space that reads it as its docs (its own, or the nearest
          # up the tree): its dir and its register; deprecated the old keys it is read from (unmigrated: no
          # store.yml yet,
          # dsm migrate). A store whose settings cannot be read is a warning naming it,
          # and is left out; so is an id that names no repo (dsm validate). --json's
          # rules are the store's rules, declared (the id and name grammars, each record
          # kind's place and the pattern its paths match), what any client applies and
          # never copies; their version moves when one of them does (dsm help stores).
          #
          # Method dsm.store.list (dsm store list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] Only this store: its id, wsm repository id or label (store)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Array<String>] Only the rows whose space matches: globs (--space=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param repos [String, Array<String>] Only the rows whose repos matches: globs (--repos=GLOBS)
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
          # @param settings [String, Array<String>] Only the rows whose settings matches: globs
          #   (--settings=GLOBS)
          # @param source_id [String, Array<String>] Only the rows whose source_id matches: globs
          #   (--source_id=GLOBS)
          # @param prefix [String, Array<String>] Only the rows whose prefix matches: globs (--prefix=GLOBS)
          # @param ids [String, Array<String>] Only the rows whose ids matches: globs (--ids=GLOBS)
          # @param deprecated [String, Array<String>] Only the rows whose deprecated matches: globs
          #   (--deprecated=GLOBS)
          # @param up [String, Array<String>] Only the rows whose up matches: globs (--up=GLOBS)
          # @param above [String, Array<String>] Only the rows whose above matches: globs (--above=GLOBS)
          # @param spaces [String, Array<String>] Only the rows whose spaces matches: globs (--spaces=GLOBS)
          # @param format [String, Array<String>] Only the rows whose format matches: globs (--format=GLOBS)
          # @param rules [String, Array<String>] Only the rows whose rules matches: globs (--rules=GLOBS)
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
            yes: nil,
            space: nil,
            kind: nil,
            source: nil,
            repos: nil,
            id: nil,
            file: nil,
            settings: nil,
            source_id: nil,
            prefix: nil,
            ids: nil,
            deprecated: nil,
            up: nil,
            above: nil,
            spaces: nil,
            format: nil,
            rules: nil,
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
              "yes" => yes,
              "space" => space,
              "kind" => kind,
              "source" => source,
              "repos" => repos,
              "id" => id,
              "file" => file,
              "settings" => settings,
              "source_id" => source_id,
              "prefix" => prefix,
              "ids" => ids,
              "deprecated" => deprecated,
              "up" => up,
              "above" => above,
              "spaces" => spaces,
              "format" => format,
              "rules" => rules,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("dsm.store.list", params, &)
          end

          # Make a space's document store: its repository, store.yml, records/
          #
          # Make SPACE's document store (FORMAT.md 1): its repository REPO (default
          # store) declared and cloned by wsm repo create, its remote the space's
          # source's host and owner, named store-<its id> (--url another; nothing is
          # sent to it: you make it, then push); in it store.yml (its id, format 5,
          # its prefix: --prefix, else the space's name when it is one; its schemas:
          # anfs/unit and --schemas', each found first), index.md
          # (OKF's bundle, with its license), GLOSSARY.md and records/, one commit;
          # then the space's dsm block names it (wsm section set ... --commit). A
          # repository the space has already, no store yet, is made one in place. A
          # space with a store already is refused
          #
          # Method dsm.store.create (dsm store create; aliases: new). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param url [String, Numeric] The store's remote (default: the space's source's host and owner,
          #   store-<id>) (URL)
          # @param prefix [String, Numeric] Its store prefix (default: the space's name, when it is one)
          #   (prefix)
          # @param license [String, Numeric] index.md's license (default proprietary) (license)
          # @param schemas [String, Numeric, Array<String, Numeric>] Its schemas beside anfs/unit (dsm schema
          #   list) (address,; repeatable)
          # @param item [String, Numeric, Array<String, Numeric>] The item it is made for, as the commit's
          #   Dsm-Item: trailer (give it once per item) (id; repeatable)
          # @param trailer [String, Numeric, Array<String, Numeric>] A trailer for the commit's message (give it
          #   once per trailer) (text; repeatable)
          # @param dry_run [Boolean] Say what it would do; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param space [String, Numeric] The space (wsm ls's SPACE or id) (required; the argument space)
          # @param repo [String, Numeric] The store's directory in the space (default store) (the argument
          #   [repo])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            space:,
            url: nil,
            prefix: nil,
            license: nil,
            schemas: nil,
            item: nil,
            trailer: nil,
            dry_run: nil,
            yes: nil,
            repo: nil,
            &
          )
            params = {
              "url" => url,
              "prefix" => prefix,
              "license" => license,
              "schemas" => schemas && Array(schemas),
              "item" => item && Array(item),
              "trailer" => trailer && Array(trailer),
              "dry_run" => dry_run,
              "yes" => yes,
              "space" => space,
              "repo" => repo
            }
            _call("dsm.store.create", params, &)
          end

          # One document store: its space, id, settings and repos
          #
          # Above: the stores above it, nearest first (its parent spaces' docs), which a
          # reader in it reads too. Docs and Register: the stores the space resolves to
          # (--space's, else the store's own; a space with none reads its parent's).
          # Repos: each one whose commits count for its items, with its clone here and
          # its git common directory; Unresolved: the ids that name no repo here;
          # Planned: the repos to come (planned:); Priorities: what each priority means
          # (priorities:); adr: where its decision records are (FORMAT.md 2.6);
          # Deprecated: the old keys it is read from. STORE: any of its names (its id,
          # its wsm repository id, its label), or a space (the store it reads). --space
          # in place of STORE: the store that space reads; --path: the store a file is
          # in (exit 1 when none); none: the current directory's, as dsm list finds it
          # (its files, or a repo whose commits count for it).
          #
          # Method dsm.store.show (dsm store show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param path [String, Numeric] The store this file is in (it need not exist yet) (file)
          # @param space [String, Numeric] The store the wsm space reads (its own, else the nearest up the tree)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] A store (its id, wsm repository id or label), or a space (the
          #   argument [store]; store)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            path: nil,
            space: nil,
            yes: nil,
            store: nil,
            &
          )
            params = {
              "path" => path,
              "space" => space,
              "yes" => yes,
              "store" => store
            }
            _call("dsm.store.show", params, &)
          end

          # Print a document store's directory
          #
          # Its clone (dsm store list's SOURCE): STORE any of its names (its id, its
          # wsm repository id, its label: dsm store list's STORE) or a space (the store
          # it reads: its own, else the nearest up the tree). None: the current directory's, as dsm store show
          # finds it. A store
          # not found: exit 1
          #
          # Method dsm.store.path (dsm store path). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] A store's name, or a space (the argument [store]; store)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            store: nil,
            &
          )
            params = {
              "yes" => yes,
              "store" => store
            }
            _call("dsm.store.path", params, &)
          end

          # Go to a document store's directory; none: the current directory's
          #
          # Where dsm store path says, through the shell function core's shell init
          # gives dsm: a program cannot change its shell's directory. None: the
          # current directory's store
          #
          # Method dsm.store.cd (dsm store cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] A store's name, or a space (the argument [store]; store)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            store: nil,
            &
          )
            params = {
              "yes" => yes,
              "store" => store
            }
            _call("dsm.store.cd", params, &)
          end
        end

        # dsm schema: 7 methods
        class Schema < ::Anfs::SDK::Tool
          # The result of dsm.schema.list: a row with the fields declared (Hash, nil), dir (String, nil), hash_
          # (String, nil; on the wire: hash), how (String, nil), kinds (Array<String>), schema (String, nil),
          # source (String, nil), status (String, nil), version (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            declared: nil,
            dir: nil,
            hash_: nil,
            how: nil,
            kinds: :array,
            schema: nil,
            source: nil,
            status: nil,
            version: nil
          )

          # The result of dsm.schema.show: the object with the fields address (String, nil), capabilities
          # (Hash), categories (Array<String>), default_kind (String, nil), default_state (String, nil), depends
          # (Array<String>), description (String, nil), fields (Array<String>), kind (String, nil), kinds
          # (Array<String>), moves (Hash), required (Array<String>), schema (Hash), schemas (Array<String>),
          # source (String, nil), states (Array<Hash>), store (Hash), tags (Array<Hash>), type (String, nil), ui
          # (Hash), validates (Hash), version (String, nil).
          #
          # ShowResult::StatesItem: category (String, nil), name (String, nil).
          #
          # ShowResult::TagsItem: means (String, nil), on (String, nil), tag (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            address: nil,
            capabilities: nil,
            categories: :array,
            default_kind: nil,
            default_state: nil,
            depends: :array,
            description: nil,
            fields: :array,
            kind: nil,
            kinds: :array,
            moves: nil,
            required: :array,
            schema: nil,
            schemas: :array,
            source: nil,
            states: ::Anfs::SDK::Result.many(
              category: nil,
              name: nil
            ),
            store: nil,
            tags: ::Anfs::SDK::Result.many(
              means: nil,
              on: nil,
              tag: nil
            ),
            type: nil,
            ui: nil,
            validates: nil,
            version: nil
          )

          # The result of dsm.schema.resolve: a row with the fields dir (String, nil), schema (String, nil),
          # source (String, nil).
          ResolveResult = ::Anfs::SDK::Result.define(
            dir: nil,
            schema: nil,
            source: nil
          )

          # The result of dsm.schema.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # The catalog's schemas: SCHEMA VERSION KINDS
          #
          # Each schemas/<name>/ of the sources (anfs source ls) with a schema.yml and
          # a schema.json, addressed <org>/<name>. --store: the store's set instead,
          # what it reads: the core (anfs/record, anfs/item, anfs/document), those its
          # store.yml's schemas: names and what they depend on, each with STATUS ok, or
          # missing (no source here has it) and HOW (core, listed, depends; unnamed: a
          # store.yml with no schemas: reads the core and anfs/unit, report, release,
          # context and adr). --json: each schema's content hash too (its two files'),
          # and with --store what the store declares over it (its store.yml's entry):
          # what a client keeps a schema's model and a store's values by.
          #
          # Method dsm.schema.list (dsm schema list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param store [String, Numeric] The store's set: its id, wsm repository id or label (store)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param schema [String, Array<String>] Only the rows whose schema matches: globs (--schema=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param kinds [String, Array<String>] Only the rows whose kinds matches: globs (--kinds=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param how [String, Array<String>] Only the rows whose how matches: globs (--how=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param hash [String, Array<String>] Only the rows whose hash matches: globs (--hash=GLOBS)
          # @param declared [String, Array<String>] Only the rows whose declared matches: globs
          #   (--declared=GLOBS)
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
            yes: nil,
            schema: nil,
            version: nil,
            kinds: nil,
            status: nil,
            how: nil,
            source: nil,
            dir: nil,
            hash: nil,
            declared: nil,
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
              "yes" => yes,
              "schema" => schema,
              "version" => version,
              "kinds" => kinds,
              "status" => status,
              "how" => how,
              "source" => source,
              "dir" => dir,
              "hash" => hash,
              "declared" => declared,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("dsm.schema.list", params, &)
          end

          # One schema: its head, kinds, states, capabilities and fields
          #
          # Its fields merged down what it builds on (depends:), kept to its kinds (or
          # --kind's): a kind's own fields, the record's and its type's. --store: as the
          # store applies it (what its store.yml's schemas: adds: states, moves,
          # validates). ui: its display hints (the ui's generic pages: label, icon, title,
          # columns, facets, sort). --json: the whole.
          #
          # Method dsm.schema.show (dsm schema show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param kind [String, Numeric] One kind of it (kind)
          # @param store [String, Numeric] As this store applies it (store)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param address [String, Numeric] The schema (<org>/<name>: dsm schema list) (required; the argument
          #   address; address)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            address:,
            kind: nil,
            store: nil,
            yes: nil,
            &
          )
            params = {
              "kind" => kind,
              "store" => store,
              "yes" => yes,
              "address" => address
            }
            _call("dsm.schema.show", params, &)
          end

          # The schemas an address needs, in dependency order: SCHEMA DIR
          #
          # Each one's depends: through the sources' catalog (anfs_resolve, the packages'
          # rule): a cycle refused; one no source here has: its name and the sources
          # searched.
          #
          # Method dsm.schema.resolve (dsm schema resolve). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param schema [String, Array<String>] Only the rows whose schema matches: globs (--schema=GLOBS)
          # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param address [String, Numeric, Array<String, Numeric>] The schemas (<org>/<name>) (required; the
          #   argument address...; address)
          # @return [Array<ResolveResult>, Anfs::SDK::Page] a row each: the fields are ResolveResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def resolve(
            address:,
            yes: nil,
            schema: nil,
            dir: nil,
            source: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "yes" => yes,
              "schema" => schema,
              "dir" => dir,
              "source" => source,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "address" => address
            }
            _call("dsm.schema.resolve", params, &)
          end

          # Make a schema in a source: schemas/<name>/schema.yml and schema.json
          #
          # Built on --on (default anfs/document): its depends: and schema.json's allOf
          # $ref name it, the head to fill in (dsm schema validate). Nothing is added to
          # a store: dsm schema add does, once it is written.
          #
          # Method dsm.schema.create (dsm schema create; aliases: new). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The source to write it in (anfs source ls) (org/label)
          # @param on [String, Numeric] The schema it builds on (default anfs/document) (address)
          # @param dry_run [Boolean] Say what it would do; write nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] Its name (a-z, 0-9, ., _ and -) (required; the argument name)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            name:,
            source: nil,
            on: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "source" => source,
              "on" => on,
              "dry_run" => dry_run,
              "yes" => yes,
              "name" => name
            }
            _call("dsm.schema.create", params, &)
          end

          # Add schemas to a store: its store.yml's schemas:, one commit
          #
          # Each resolved first (refused when a source here lacks it, or one it needs);
          # one the store has, or the core: said, nothing done. The store.yml alone is
          # committed (--item: a Dsm-Item: trailer each). A store of format 4 (no
          # schemas: yet) is refused: dsm migrate --to 5 writes them.
          #
          # Method dsm.schema.add (dsm schema add). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param item [String, Numeric, Array<String, Numeric>] An item the commit is for (give it once per
          #   item) (id; repeatable)
          # @param trailer [String, Numeric, Array<String, Numeric>] A trailer for the commit's message (give it
          #   once per trailer) (text; repeatable)
          # @param dry_run [Boolean] Say what it would do; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] The store (its id, wsm repository id or label), or a space (required;
          #   the argument store; store)
          # @param address [String, Numeric, Array<String, Numeric>] The schemas (<org>/<name>) (required; the
          #   argument address...; address)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def add(
            store:,
            address:,
            item: nil,
            trailer: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "item" => item && Array(item),
              "trailer" => trailer && Array(trailer),
              "dry_run" => dry_run,
              "yes" => yes,
              "store" => store,
              "address" => address
            }
            _call("dsm.schema.add", params, &)
          end

          # Take a schema out of a store: its store.yml's schemas:, one commit
          #
          # Refused while a record of a kind that leaves with it remains (the first ten
          # named, the count); the core is never removed.
          #
          # Method dsm.schema.remove (dsm schema remove; aliases: rm). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param item [String, Numeric, Array<String, Numeric>] An item the commit is for (give it once per
          #   item) (id; repeatable)
          # @param trailer [String, Numeric, Array<String, Numeric>] A trailer for the commit's message (give it
          #   once per trailer) (text; repeatable)
          # @param dry_run [Boolean] Say what it would do; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] The store (its id, wsm repository id or label), or a space (required;
          #   the argument store; store)
          # @param address [String, Numeric] The schema (<org>/<name>) (required; the argument address; address)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            store:,
            address:,
            item: nil,
            trailer: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "item" => item && Array(item),
              "trailer" => trailer && Array(trailer),
              "dry_run" => dry_run,
              "yes" => yes,
              "store" => store,
              "address" => address
            }
            _call("dsm.schema.remove", params, &)
          end

          # Schemas against their rules: those named, or every one of the catalog
          #
          # Each one named (<org>/<name>, or its directory), or every one: the head
          # (name its directory's, a semantic version, a description, depends: as
          # addresses), its behaviours' keys, capabilities the engine has, schema.json
          # JSON core's schema library reads, its $id its address, allOf $ref and
          # depends: naming the same, every schema it needs found and no cycle, its
          # store: declarations equal the kinds register's (until the fold), and a
          # warning for each JSON Schema key dsm's readers do not read.
          #
          # Method dsm.schema.validate (dsm schema validate). Grant: read. Package: anfs/dsm.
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
          # @param schema [String, Numeric, Array<String, Numeric>] (the argument [schema...]; schema)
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
            schema: nil,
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
              "schema" => schema
            }
            _call("dsm.schema.validate", params, &)
          end
        end

        # dsm fact: 2 methods
        class Fact < ::Anfs::SDK::Tool
          # The facts of an entry's window: claims, evidence, the reconcile, the draft
          #
          # What a report of the window states, with no AI: what the store claims (items
          # done, dropped, added, decisions, what waits on the owner), what the repos show
          # (commits by their Dsm-Item: trailer, versions, branches not merged, events),
          # the reconcile of the two (findings, each with its fix, and the counted
          # scores), and the report's draft: report (its front matter, the fields
          # anfs/report declares), heading and appendix. The window starts where the
          # entry's last report ended (--since-first with none) and ends now; with no
          # --entry, --since (default 7d) to now: what a space did (the context keeper
          # reads it). nothing: true when nothing was done. --json: what a report skill
          # reads (skills/weekly-summary).
          #
          # Method dsm.fact.list (dsm fact list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param entry [String, Numeric] The reports it continues (where the last ended) (name)
          # @param definition [String, Numeric] The report's definition (a skill) (address)
          # @param reads [String, Numeric] space, subspaces, or both (default space) (what)
          # @param since [String, Numeric] The start (default: the last end, else 7d) (when)
          # @param until [String, Numeric] The end (default now) (when)
          # @param since_first [String, Numeric] The start with no report yet (default 7d) (when)
          # @param release [String, Numeric] A release's window: '<name> <version>' (text)
          # @param repos [String, Numeric] Only these repos: names or paths (names)
          # @param subspaces [String, Numeric] Only these spaces below (names)
          # @param subspace_report [String, Numeric] Only their reports of this definition (addr)
          # @param severity [String, Numeric] Weights: <check>=blocking|minor,... (list)
          # @param store [String, Numeric] The store: its id or label (store)
          # @param title [String, Numeric] The report's title (default: the entry) (text)
          # @param appendix [String, Numeric] findings, counts or none (default findings) (what)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            entry: nil,
            definition: nil,
            reads: nil,
            since: nil,
            until: nil,
            since_first: nil,
            release: nil,
            repos: nil,
            subspaces: nil,
            subspace_report: nil,
            severity: nil,
            store: nil,
            title: nil,
            appendix: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "entry" => entry,
              "definition" => definition,
              "reads" => reads,
              "since" => since,
              "until" => binding.local_variable_get(:until),
              "since_first" => since_first,
              "release" => release,
              "repos" => repos,
              "subspaces" => subspaces,
              "subspace_report" => subspace_report,
              "severity" => severity,
              "store" => store,
              "title" => title,
              "appendix" => appendix,
              "space" => space,
              "yes" => yes
            }
            _call("dsm.fact.list", params, &)
          end

          # The reconcile of an entry's window: findings and counted scores
          #
          # The claims of the window's records against the evidence of its repos, each
          # difference a finding with one fix (claim, untrailered, unknown-item,
          # undocumented, silent), weighted blocking or minor. Exit 1 when a finding
          # --fail-on counts (blocking, the default; all; none). vrm's gate reads it.
          #
          # Method dsm.fact.reconcile (dsm fact reconcile). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param entry [String, Numeric] The reports it continues (where the last ended) (name)
          # @param definition [String, Numeric] The report's definition (a skill) (address)
          # @param reads [String, Numeric] space, subspaces, or both (default space) (what)
          # @param since [String, Numeric] The start (default: the last end, else 7d) (when)
          # @param until [String, Numeric] The end (default now) (when)
          # @param since_first [String, Numeric] The start with no report yet (default 7d) (when)
          # @param release [String, Numeric] A release's window: '<name> <version>' (text)
          # @param repos [String, Numeric] Only these repos: names or paths (names)
          # @param subspaces [String, Numeric] Only these spaces below (names)
          # @param subspace_report [String, Numeric] Only their reports of this definition (addr)
          # @param severity [String, Numeric] Weights: <check>=blocking|minor,... (list)
          # @param store [String, Numeric] The store: its id or label (store)
          # @param fail_on [String, Numeric] blocking (default), all or none (what)
          # @param space [String, Numeric] The document store of this space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reconcile(
            entry: nil,
            definition: nil,
            reads: nil,
            since: nil,
            until: nil,
            since_first: nil,
            release: nil,
            repos: nil,
            subspaces: nil,
            subspace_report: nil,
            severity: nil,
            store: nil,
            fail_on: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "entry" => entry,
              "definition" => definition,
              "reads" => reads,
              "since" => since,
              "until" => binding.local_variable_get(:until),
              "since_first" => since_first,
              "release" => release,
              "repos" => repos,
              "subspaces" => subspaces,
              "subspace_report" => subspace_report,
              "severity" => severity,
              "store" => store,
              "fail_on" => fail_on,
              "space" => space,
              "yes" => yes
            }
            _call("dsm.fact.reconcile", params, &)
          end
        end

        # dsm context: 4 methods
        class Context < ::Anfs::SDK::Tool
          # Gather a space's facts into a context record, when they changed
          #
          # The window's facts with no AI, --since (default 14d) to now: what the space
          # did (dsm fact list's commits, items done and added, decisions, events), the
          # items open and what waits on the person, the latest report of each entry,
          # what its repos are made of (their files at HEAD, the detectors). A record of
          # kind context (anfs/context) is written and committed in the store only when
          # their digest differs from the latest record's. --json: space, record, path,
          # changed, digest, window (the routine's skill step reads it). Each run is an
          # event: context.gathered.
          #
          # Method dsm.context.gather (dsm context gather). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param since [String, Numeric] The window's length before now (default 14d) (when)
          # @param repos [String, Numeric] Only these repos: names or paths, comma-separated (names)
          # @param events [String, Numeric] Only these event types counted, comma-separated (types)
          # @param dry_run [Boolean] Gather and say what would be written; write nothing
          # @param space [String, Numeric] The space (default: the current directory's) (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def gather(
            since: nil,
            repos: nil,
            events: nil,
            dry_run: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "since" => since,
              "repos" => repos,
              "events" => events,
              "dry_run" => dry_run,
              "space" => space,
              "yes" => yes
            }
            _call("dsm.context.gather", params, &)
          end

          # A space's latest context record: its facts, window and summary
          #
          # --json: space, store, record, path, digest, window, definition (the settings
          # it was gathered with), summary ({by, at, text}), facts (store, activity,
          # events, composition, reports) and context (CONTEXT.md's path): what the
          # context keeper reads before it writes the summary.
          #
          # Method dsm.context.show (dsm context show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space (default: the current directory's) (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            space: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "yes" => yes
            }
            _call("dsm.context.show", params, &)
          end

          # Write the summary at the top of a space's latest context record
          #
          # From a file, or - for stdin: at most 4000 characters, its writer the actor
          # (agent:<session>, else human:<user>). The record is rewritten and committed
          # in the store; dsm context render then writes CONTEXT.md from it.
          #
          # Method dsm.context.update (dsm context update; aliases: set). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param summary [String, Numeric] The summary's text: a file, or - for stdin (file)
          # @param space [String, Numeric] The space (default: the current directory's) (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            summary: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "summary" => summary,
              "space" => space,
              "yes" => yes
            }
            _call("dsm.context.update", params, &)
          end

          # Write CONTEXT.md from a space's latest context record
          #
          # Beside the space's space.yml, in its source (AGENTS.md points to it), cut to
          # --max-lines, written only when it differs; --commit commits it there. Each
          # write is an event: context.rendered.
          #
          # Method dsm.context.render (dsm context render). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param max_lines [String, Numeric] Its length at most, 10 to 400 (default 60) (n)
          # @param dry_run [Boolean] Print it; write nothing
          # @param space [String, Numeric] The space (default: the current directory's) (id)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def render(
            max_lines: nil,
            dry_run: nil,
            space: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "max_lines" => max_lines,
              "dry_run" => dry_run,
              "space" => space,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes
            }
            _call("dsm.context.render", params, &)
          end
        end

        # dsm section: 1 method
        class Section < ::Anfs::SDK::Tool
          # This tool's block of a new space's space.yml
          #
          # The space-sections contract (lib/anfs/sections.sh): wsm create calls it
          # for its block, keyed by its package's name; the ui's wizard calls it
          # over RPC. --questions prints what it asks and the block its defaults
          # make; otherwise it prints the block from --answers, or asked at the
          # terminal with -i. It writes nothing.
          #
          # Method dsm.section.show (dsm section show). Grant: read. Package: anfs/dsm.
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
            _call("dsm.section.show", params, &)
          end
        end

        # dsm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of dsm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of dsm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # Method dsm.config.list (dsm config list; aliases: ls). Grant: read. Package: anfs/dsm.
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
            _call("dsm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method dsm.config.show (dsm config show). Grant: read. Package: anfs/dsm.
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
            _call("dsm.config.show", params, &)
          end

          # Set settings in dsm.local.env (NAME=VALUE)
          #
          # Method dsm.config.update (dsm config update; aliases: set). Grant: write. Package: anfs/dsm.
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
            _call("dsm.config.update", params, &)
          end

          # Take settings out of dsm.local.env
          #
          # Method dsm.config.remove (dsm config remove; aliases: rm). Grant: write. Package: anfs/dsm.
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
            _call("dsm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method dsm.config.validate (dsm config validate). Grant: read. Package: anfs/dsm.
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
            _call("dsm.config.validate", params, &)
          end
        end

        # dsm git: 3 methods, the groups history, branch
        class Git < ::Anfs::SDK::Tool
          # The dsm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The dsm git branch commands
          def branch
            @branch ||= Branch.new(@client)
          end

          # The result of dsm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of dsm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method dsm.git.diff (dsm git diff). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The store's source (default: the current directory's project's)
          #   (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The store's source: this wsm space's document store (id)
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
            source: nil,
            store: nil,
            space: nil,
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
              "source" => source,
              "store" => store,
              "space" => space,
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
            _call("dsm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method dsm.git.status (dsm git status). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The store's source (default: the current directory's project's)
          #   (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The store's source: this wsm space's document store (id)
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
            source: nil,
            store: nil,
            space: nil,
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
              "source" => source,
              "store" => store,
              "space" => space,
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
            _call("dsm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method dsm.git.check (dsm git check). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param source [String, Numeric] The store's source (default: the current directory's project's)
          #   (dir)
          # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
          # @param space [String, Numeric] The store's source: this wsm space's document store (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param git_hook [String, Numeric] (required; the argument git-hook; git-hook)
          # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            git_hook:,
            source: nil,
            store: nil,
            space: nil,
            yes: nil,
            arg: nil,
            &
          )
            params = {
              "source" => source,
              "store" => store,
              "space" => space,
              "yes" => yes,
              "git_hook" => git_hook,
              "arg" => arg
            }
            _call("dsm.git.check", params, &)
          end

          # dsm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of dsm.git.history.list: a row with the fields author (String, nil), commit (String,
            # nil), date (String, nil), files (Array<String>), items (Array<String>), repository (String, nil),
            # sha (String, nil), store (Boolean, nil), subject (String, nil), time (Numeric, nil).
            ListResult = ::Anfs::SDK::Result.define(
              author: nil,
              commit: nil,
              date: nil,
              files: :array,
              items: :array,
              repository: nil,
              sha: nil,
              store: nil,
              subject: nil,
              time: nil
            )

            # The result of dsm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # The repos whose commits count for its items (its space's tree, its
            # sources: dsm store show's Repos) and the store itself, each on its default
            # branch, no merges: REPOSITORY COMMIT DATE ITEMS SUBJECT. ITEMS are the
            # items its Dsm-Item: trailers name, as progress reads them (an id; a
            # catalog's row, <unit>#<slug>, as its item; the store's map of its commits
            # from before dsm). A trailer is read in any paragraph of only Key: value
            # lines after the subject, not only git's last. NAME: only the commits
            # naming it (comma-separated, several). --trailer KEY[=VALUE]: only those
            # with the trailer (the key in any case), each one given, as the index
            # keeps them. --since and --until: git's times (2026-12-01, "2 weeks ago",
            # @<epoch>). --json also: sha, time, author, store (the store's own
            # commit), files.
            #
            # Method dsm.git.history.list (dsm git history list; aliases: ls). Grant: read. Package: anfs/dsm.
            # Experimental: it may change or go in any release.
            #
            # @param source [String, Numeric] The store's source (default: the current directory's project's)
            #   (dir)
            # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
            # @param space [String, Numeric] The store's source: this wsm space's document store (id)
            # @param rev [String, Numeric] The commits git log lists for it (default HEAD) (rev)
            # @param trailer [String, Numeric, Array<String, Numeric>] Only commits with this trailer, KEY or
            #   KEY=VALUE (key; repeatable)
            # @param since [String, Numeric] Made at or after it (time)
            # @param until [String, Numeric] Made before it (time)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param repository [String, Array<String>] Only the rows whose repository matches: globs
            #   (--repository=GLOBS)
            # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
            # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
            # @param items [String, Array<String>] Only the rows whose items matches: globs (--items=GLOBS)
            # @param subject [String, Array<String>] Only the rows whose subject matches: globs (--subject=GLOBS)
            # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
            # @param time [String, Array<String>] Only the rows whose time matches: globs (--time=GLOBS)
            # @param author [String, Array<String>] Only the rows whose author matches: globs (--author=GLOBS)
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
              source: nil,
              store: nil,
              space: nil,
              rev: nil,
              trailer: nil,
              since: nil,
              until: nil,
              yes: nil,
              repository: nil,
              commit: nil,
              date: nil,
              items: nil,
              subject: nil,
              sha: nil,
              time: nil,
              author: nil,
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
                "source" => source,
                "store" => store,
                "space" => space,
                "rev" => rev,
                "trailer" => trailer && Array(trailer),
                "since" => since,
                "until" => binding.local_variable_get(:until),
                "yes" => yes,
                "repository" => repository,
                "commit" => commit,
                "date" => date,
                "items" => items,
                "subject" => subject,
                "sha" => sha,
                "time" => time,
                "author" => author,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "name" => name
              }
              _call("dsm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method dsm.git.history.show (dsm git history show). Grant: read. Package: anfs/dsm.
            # Experimental: it may change or go in any release.
            #
            # @param source [String, Numeric] The store's source (default: the current directory's project's)
            #   (dir)
            # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
            # @param space [String, Numeric] The store's source: this wsm space's document store (id)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param commit [String, Numeric] (required; the argument commit)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              commit:,
              source: nil,
              store: nil,
              space: nil,
              yes: nil,
              &
            )
              params = {
                "source" => source,
                "store" => store,
                "space" => space,
                "yes" => yes,
                "commit" => commit
              }
              _call("dsm.git.history.show", params, &)
            end
          end

          # dsm git branch: 1 method
          class Branch < ::Anfs::SDK::Tool
            # The result of dsm.git.branch.list: a row with the fields branch (String, nil), commit (String, nil),
            # records (Array<String>), repository (String, nil), sha (String, nil), unmerged (Array<String>).
            ListResult = ::Anfs::SDK::Result.define(
              branch: nil,
              commit: nil,
              records: :array,
              repository: nil,
              sha: nil,
              unmerged: :array
            )

            # The branches of the store's repos: REPOSITORY BRANCH COMMIT RECORDS UNMERGED
            #
            # Each branch but the default of each repo whose commits count for the store
            # (dsm store show's Repos): RECORDS the ids its name holds (each word with
            # the next: anfs-7k3q-cloud-init names anfs-7k3q), UNMERGED those its commits
            # not on the default branch name (their Dsm-Item:). ID: only the branches
            # naming it either way.
            #
            # Method dsm.git.branch.list (dsm git branch list; aliases: ls). Grant: read. Package: anfs/dsm.
            # Experimental: it may change or go in any release.
            #
            # @param source [String, Numeric] The store's source (default: the current directory's project's)
            #   (dir)
            # @param store [String, Numeric] The store: its id, wsm repository id or label (store)
            # @param space [String, Numeric] The store's source: this wsm space's document store (id)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param repository [String, Array<String>] Only the rows whose repository matches: globs
            #   (--repository=GLOBS)
            # @param branch [String, Array<String>] Only the rows whose branch matches: globs (--branch=GLOBS)
            # @param commit [String, Array<String>] Only the rows whose commit matches: globs (--commit=GLOBS)
            # @param records [String, Array<String>] Only the rows whose records matches: globs (--records=GLOBS)
            # @param unmerged [String, Array<String>] Only the rows whose unmerged matches: globs
            #   (--unmerged=GLOBS)
            # @param sha [String, Array<String>] Only the rows whose sha matches: globs (--sha=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param id [String, Numeric] (the argument [id]; id)
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              source: nil,
              store: nil,
              space: nil,
              yes: nil,
              repository: nil,
              branch: nil,
              commit: nil,
              records: nil,
              unmerged: nil,
              sha: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              id: nil,
              &
            )
              params = {
                "source" => source,
                "store" => store,
                "space" => space,
                "yes" => yes,
                "repository" => repository,
                "branch" => branch,
                "commit" => commit,
                "records" => records,
                "unmerged" => unmerged,
                "sha" => sha,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "id" => id
              }
              _call("dsm.git.branch.list", params, &)
            end
          end
        end

        # dsm unit: 1 method
        class Unit < ::Anfs::SDK::Tool
          # The result of dsm.unit.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # changes, as staged (pre-commit's). Its items' list is dsm validate's.
          #
          # Method dsm.unit.validate (dsm unit validate). Grant: read. Package: anfs/dsm.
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
            _call("dsm.unit.validate", params, &)
          end
        end

        # dsm index: 1 method
        class Index < ::Anfs::SDK::Tool
          # The result of dsm.index.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # The index against its store's files and schemas: read only
          #
          # Walks the store's files and its schemas on its own (never through the
          # loader) and compares them with the index as it is: its schema; the store's
          # schemas the index's (each one's hash); every record of every kind the
          # schemas declare in records, its type's table and its kind's; no row
          # without its file; each row's blob its file's. Every finding's fix is dsm
          # index --rebuild. DIR: the store (default: this directory's).
          #
          # Method dsm.index.validate (dsm index validate). Grant: read. Package: anfs/dsm.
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
          # @param dir [String, Numeric] (the argument [dir]; dir)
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
            dir: nil,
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
              "dir" => dir
            }
            _call("dsm.index.validate", params, &)
          end
        end
      end
    end
  end
end
