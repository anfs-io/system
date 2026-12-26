# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the document store manager: a space's docs stores, their records, documents, questions and
      # register
      #
      # The tool dsm (anfs/dsm). dsm: 4 methods, the groups doc, decision, record, notice, store,
      # section, config, validate, git.
      class Dsm < ::Anfs::SDK::Tool
        # The dsm doc commands
        def doc
          @doc ||= Doc.new(@client)
        end

        # The dsm decision commands
        def decision
          @decision ||= Decision.new(@client)
        end

        # The dsm record commands
        def record
          @record ||= Record.new(@client)
        end

        # The dsm notice commands
        def notice
          @notice ||= Notice.new(@client)
        end

        # The dsm store commands
        def store
          @store ||= Store.new(@client)
        end

        # The dsm section commands
        def section
          @section ||= Section.new(@client)
        end

        # The dsm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The dsm validate commands
        def validate
          @validate ||= Validate.new(@client)
        end

        # The dsm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The result of dsm.search: a row with the fields date (String, nil), kind (String, nil), path
        # (String, nil), ref (String, nil), snippet (String, nil), state (String, nil), store (String, nil),
        # store_id (String, nil), title (String, nil), type (String, nil), unit (String, nil), url (String,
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
          unit: nil,
          url: nil
        )

        # Look for words in the stores you see: MATCH TYPE STORE SNIPPET
        #
        # The source's store (DIR's, --repo's, --space's, the current directory's) and
        # each store above it (its parent spaces' docs, up to the top; --here: only
        # its own), read from their indexes (FTS5): items (title, body, id and aliases),
        # units, documents, Q&A questions, commit subjects; and the event log's lines.
        # Each word is looked for as written (anfs-hw0r8 is a phrase), all of them;
        # word* is a prefix; OR and NOT in capitals are FTS5's; title:word and
        # body:word look in that field only. Letters and digits are what the index
        # holds: a word of neither (->>) is left out. The best matches first; what
        # matched is marked « » in SNIPPET. TYPE is item, unit, doc, qa, notice (the
        # register's, FORMAT.md 2.12), commit or event; filter by any key (--type
        # item,doc --kind bug --store anfs --state ready), --since (2026-12-01, 7d:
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
        # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs: wsm repo list) (id)
        # @param space [String, Numeric] The source: the docs store of this wsm space (id)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
        # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
        # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
        # @param snippet [String, Array<String>] Only the rows whose snippet matches: globs (--snippet=GLOBS)
        # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
        # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
        # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
        # @param unit [String, Array<String>] Only the rows whose unit matches: globs (--unit=GLOBS)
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
          repo: nil,
          space: nil,
          yes: nil,
          ref: nil,
          type: nil,
          store: nil,
          snippet: nil,
          title: nil,
          kind: nil,
          state: nil,
          unit: nil,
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
            "repo" => repo,
            "space" => space,
            "yes" => yes,
            "ref" => ref,
            "type" => type,
            "store" => store,
            "snippet" => snippet,
            "title" => title,
            "kind" => kind,
            "state" => state,
            "unit" => unit,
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
          call("dsm.search", params, &)
        end

        # What waits on the person in many stores, in one call: STORE QUESTIONS NOTICES
        #
        # For each store given (--repo, once per store): the open questions and the
        # notices its space owes a response or an action (dsm notice list's owed),
        # each as a count and its first --limit rows, with the store's version (the
        # items waiting: wim count). The counts are count(*) on the store's index
        # (brought current first), not its lists: what the ui's rail and Home read in
        # place of every store's questions and notice list. --json: an array, a store
        # each, in the order asked: repo, store, version (src_head, then a hash of the
        # working tree's changes and of the repos' branches: it moves whenever the
        # store's records may have), src_head, dirty_hash, indexed_at (when the index
        # was last brought current), questions and notices ({count, rows}: questions'
        # item, id, prompt, asked_at, asked_by; notices' id, title, asker, role, date,
        # posted_at, register). A store that cannot be read is {repo, error}; the
        # others are still counted.
        #
        # Method dsm.count (dsm count). Grant: read. Package: anfs/dsm.
        # Experimental: it may change or go in any release.
        #
        # @param repo [String, Numeric, Array<String, Numeric>] A store, as a wsm repository id (anfs/docs);
        #   once per store (id; repeatable)
        # @param limit [String, Numeric] The first n rows of each list (default 5; 0: counts only) (n)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def count(
          repo: nil,
          limit: nil,
          yes: nil,
          &
        )
          params = {
            "repo" => repo && Array(repo),
            "limit" => limit,
            "yes" => yes
          }
          call("dsm.count", params, &)
        end

        # Bring the source's index current: what changed since it was read
        #
        # The index (anfs-adru2) is a SQLite database of the source in dsm's cache
        # ($XDG_CACHE_HOME/dsm/<store id>.sqlite3), never in the repo: its items,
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
        # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs: wsm repo list), from
        #   anywhere (id)
        # @param space [String, Numeric] The source: the docs store of this wsm space (id)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param show [String, Numeric] (the argument [show])
        # @param dir [String, Numeric] (the argument [dir])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def index(
          here: nil,
          rebuild: nil,
          check: nil,
          path: nil,
          repo: nil,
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
            "repo" => repo,
            "space" => space,
            "yes" => yes,
            "show" => show,
            "dir" => dir
          }
          call("dsm.index", params, &)
        end

        # Move a store's documents to format 2.1: typed by front matter
        #
        # --to 2.1 (FORMAT.md 2.9): front matter written in place on every document
        # that lacks it: type (its place: the directory, the part name), title (its #
        # heading), date (a date in its heading or first lines, a **Date:** line, else
        # its first commit), an ADR's status, date, decision-makers and supersedes
        # (from its MADR or Nygard lines, left in the body), legacy status words
        # mapped (a snapshot has none), objective made description; format: 2.1 in
        # .anfs/store.yml. Nothing moves but with --move: a document whose type has a
        # home elsewhere (a standard to standards/), links to it rewritten. -n says
        # what it would do.
        #
        # Method dsm.migrate (dsm migrate). Grant: write. Package: anfs/dsm.
        # Experimental: it may change or go in any release.
        #
        # @param to [String, Numeric] 2.1 (documents, typed by front matter) (version)
        # @param move [Boolean] With --to 2.1: move a typed document to its type's home, rewriting links
        # @param dry_run [Boolean] Say what it would do; change nothing
        # @param commit [Boolean] Commit each step (a series of commits, only the paths it changed)
        # @param trailer [String, Numeric, Array<String, Numeric>] A trailer for each commit's message (give
        #   it once per trailer) (text; repeatable)
        # @param item [String, Numeric, Array<String, Numeric>] With --commit: the item the migration is done
        #   for, as each commit's Dsm-Item: trailer (give it once per item) (id; repeatable)
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param dir [String, Numeric] (the argument [dir])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def migrate(
          to: nil,
          move: nil,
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
            "move" => move,
            "dry_run" => dry_run,
            "commit" => commit,
            "trailer" => trailer && Array(trailer),
            "item" => item && Array(item),
            "yes" => yes,
            "dir" => dir
          }
          call("dsm.migrate", params, &)
        end

        # dsm doc: 2 methods
        class Doc < ::Anfs::SDK::Tool
          # The result of dsm.doc.list: a row with the fields attached_kind (String, nil), attached_to (String,
          # nil), date (String, nil), decisions (Array<String>), description (String, nil), fields (Hash, nil),
          # file (String, nil), frozen (Boolean, nil), generated (String, nil), items (Array<String>), justifies
          # (Array<String>), linked_from (Array<String>), path (String, nil), status (String, nil),
          # superseded_by (Array<String>), supersedes (Array<String>), tags (Array<String>), title (String,
          # nil), type (String, nil), typed (Boolean, nil), unit (String, nil), updated (String, nil), url
          # (String, nil), verified (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            attached_kind: nil,
            attached_to: nil,
            date: nil,
            decisions: :array,
            description: nil,
            fields: nil,
            file: nil,
            frozen: nil,
            generated: nil,
            items: :array,
            justifies: :array,
            linked_from: :array,
            path: nil,
            status: nil,
            superseded_by: :array,
            supersedes: :array,
            tags: :array,
            title: nil,
            type: nil,
            typed: nil,
            unit: nil,
            updated: nil,
            url: nil,
            verified: nil
          )

          # The source's documents: DOCUMENT TYPE DATE STATUS UNIT TITLE
          #
          # Every document of the source (FORMAT.md 2.9): a .md file with a type, in its
          # front matter or by its place (an item's .research.md, adr/, standards/,
          # notes/, reports/). Logs and transcripts only when --type names them, or with
          # --all. Filter by any key, a comma list each: --type review --unit records
          # --status accepted --tags proposal; --sort=-date. --json adds description,
          # items, attached_to and attached_kind (the item or unit it is an attachment
          # of), decisions, supersedes, superseded_by, justifies, linked_from, updated
          # (its last commit), generated, verified, tags, typed (false: by its place
          # only), frozen (an accepted ADR), file and url (its page in the anfs ui);
          # --front-matter: fields, each one's front matter whole (a tool's own keys).
          #
          # Method dsm.doc.list (dsm doc list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Logs and transcripts too
          # @param front_matter [Boolean] Each one's front matter whole, in --json's fields
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs: wsm repo list) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param unit [String, Array<String>] Only the rows whose unit matches: globs (--unit=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param items [String, Array<String>] Only the rows whose items matches: globs (--items=GLOBS)
          # @param attached_to [String, Array<String>] Only the rows whose attached_to matches: globs
          #   (--attached_to=GLOBS)
          # @param attached_kind [String, Array<String>] Only the rows whose attached_kind matches: globs
          #   (--attached_kind=GLOBS)
          # @param decisions [String, Array<String>] Only the rows whose decisions matches: globs
          #   (--decisions=GLOBS)
          # @param supersedes [String, Array<String>] Only the rows whose supersedes matches: globs
          #   (--supersedes=GLOBS)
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
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param dir [String, Numeric] (the argument [dir])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            front_matter: nil,
            repo: nil,
            space: nil,
            yes: nil,
            path: nil,
            type: nil,
            date: nil,
            status: nil,
            unit: nil,
            title: nil,
            description: nil,
            items: nil,
            attached_to: nil,
            attached_kind: nil,
            decisions: nil,
            supersedes: nil,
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
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "path" => path,
              "type" => type,
              "date" => date,
              "status" => status,
              "unit" => unit,
              "title" => title,
              "description" => description,
              "items" => items,
              "attached_to" => attached_to,
              "attached_kind" => attached_kind,
              "decisions" => decisions,
              "supersedes" => supersedes,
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
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "dir" => dir
            }
            call("dsm.doc.list", params, &)
          end

          # A new document at its type's home, its front matter written
          #
          # --type adr (adr/, or .anfs/store.yml's docs.adr: the next number, <prefix>-NNN-
          # <slug>.md or the project's pattern's, status proposed, today's date, MADR's
          # sections), standard (standards/, status draft), guide (guides/), glossary
          # (GLOSSARY.md at the root, one a store: FORMAT.md 2.13), note (notes/), or one
          # of the project's types (docs.types, at docs.<type>.dir). --from: the whole
          # document as a tool writes it (also report, release, context: reports/,
          # releases/, context/), checked; --name its file (default: the title's slug).
          # Prints its path (FORMAT.md 2.9), then its link in the anfs ui when
          # DSM_UI_URL is set (--json: path, type, url, commit). -n: where it would
          # write, nothing written (--json: path, type, exists, url; 73 as the write).
          # --attach research|review|findings <id> [description]: a typed attachment of
          # the record (<id>-<slug>.<type>.md beside it), its description given.
          #
          # Method dsm.doc.create (dsm doc create; aliases: new). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param type [String, Numeric] adr standard guide glossary note, the project's (type)
          # @param attach [String, Numeric] research, review or findings: an attachment of the id given (type)
          # @param from [String, Numeric] The whole document, front matter too (- is stdin) (file)
          # @param name [String, Numeric] Its file's name at its type's home (<name>.md) (name)
          # @param replace [Boolean] Write over the document of that name
          # @param dry_run [Boolean] Say where it would write; write nothing
          # @param commit [Boolean] Commit it, a Dsm-Item: per --items id
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param unit [String, Numeric] The unit it belongs to (a standard: its owner) (unit)
          # @param items [String, Numeric] The items it concerns or came from (comma-separated) (ids)
          # @param description [String, Numeric] One sentence: what it says, or concluded (text)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param title [String, Numeric, Array<String, Numeric>] (the argument [title...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            type: nil,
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
            repo: nil,
            space: nil,
            yes: nil,
            title: nil,
            &
          )
            params = {
              "type" => type,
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
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "title" => title
            }
            call("dsm.doc.create", params, &)
          end
        end

        # dsm decision: 1 method
        class Decision < ::Anfs::SDK::Tool
          # The result of dsm.decision.list: a row with the fields by (String, nil), date (String, nil), id
          # (String, nil), justifies (Array<String>), kind (String, nil), line (Numeric, nil), path (String,
          # nil), ref (String, nil), status (String, nil), superseded_by (Array<String>), supersedes
          # (Array<String>), title (String, nil), unit (String, nil).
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
            unit: nil
          )

          # The ADRs, newest first: DECISION DATE STATUS UNIT TITLE
          #
          # The source's ADRs (adr/, or .anfs/store.yml's docs.adr; FORMAT.md 3); the
          # units' decisions (### D<n>.) are wim decision list's. --json adds ref (its
          # path), kind (adr), path, line, by, supersedes, superseded_by and justifies
          # (the standards it justifies).
          #
          # Method dsm.decision.list (dsm decision list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs: wsm repo list) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param unit [String, Array<String>] Only the rows whose unit matches: globs (--unit=GLOBS)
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
          # @param dir [String, Numeric] (the argument [dir])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            repo: nil,
            space: nil,
            yes: nil,
            id: nil,
            date: nil,
            status: nil,
            unit: nil,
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
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "date" => date,
              "status" => status,
              "unit" => unit,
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
            call("dsm.decision.list", params, &)
          end
        end

        # dsm record: 9 methods, the groups question
        class Record < ::Anfs::SDK::Tool
          # The dsm record question commands
          def question
            @question ||= Question.new(@client)
          end

          # The result of dsm.record.list: a row with the fields alias (String, nil), aliases (Array<String>),
          # blob (String, nil), body (String, nil), commit (String, nil), fields (Hash, nil), file (String,
          # nil), files (Array<String>), git (Hash, nil), id (String, nil), links (Hash, nil), markers (Hash,
          # nil), path (String, nil), store (String, nil), tasks_done (Numeric, nil), tasks_total (Numeric,
          # nil), text (String, nil), title (String, nil), type (String, nil), url (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            alias: nil,
            aliases: :array,
            blob: nil,
            body: nil,
            commit: nil,
            fields: nil,
            file: nil,
            files: :array,
            git: nil,
            id: nil,
            links: nil,
            markers: nil,
            path: nil,
            store: nil,
            tasks_done: nil,
            tasks_total: nil,
            text: nil,
            title: nil,
            type: nil,
            url: nil
          )

          # The result of dsm.record.show: the object with the fields alias (String, nil), aliases
          # (Array<String>), attached_to (String, nil), backlinks (Array<Hash>), blob (String, nil), body
          # (String, nil), branches (Array<String>), commit (String, nil), commit_log (Array<Hash>), date
          # (String, nil), decision_makers (String, nil), decisions (Array<String>), description (String, nil),
          # documents (Array<Hash>), fields (Hash), files (Array<String>), frozen (Boolean, nil), generated
          # (String, nil), id (String, nil), items (Array<String>), justifies (Array<String>), kind (String,
          # nil), linked_from (Array<String>), links_to (Array<String>), path (String, nil), refs (Array<Hash>),
          # sections (Hash), status (String, nil), superseded_by (Array<String>), supersedes (Array<String>),
          # tags (Array<String>), title (String, nil), type (String, nil), unit (String, nil), updated (String,
          # nil), url (String, nil), verified (String, nil), version (String, nil).
          #
          # ShowResult::BacklinksItem: id (String, nil), path (String, nil), repo (String, nil), state (String,
          # nil), store (String, nil), store_id (String, nil), title (String, nil), type (String, nil), url
          # (String, nil), via (String, nil).
          #
          # ShowResult::CommitLogItem: merged (Boolean, nil), repo (String, nil), sha (String, nil), subject
          # (String, nil).
          #
          # ShowResult::DocumentsItem: attached_to (String, nil), date (String, nil), description (String, nil),
          # path (String, nil), relation (String, nil), status (String, nil), title (String, nil), type (String,
          # nil).
          #
          # ShowResult::RefsItem: ambiguous (Boolean, nil), id (String, nil), path (String, nil), repo (String,
          # nil), resolved (Boolean, nil), state (String, nil), store (String, nil), store_id (String, nil),
          # title (String, nil), type (String, nil), url (String, nil), via (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            alias: nil,
            aliases: :array,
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
            date: nil,
            decision_makers: nil,
            decisions: :array,
            description: nil,
            documents: ::Anfs::SDK::Result.many(
              attached_to: nil,
              date: nil,
              description: nil,
              path: nil,
              relation: nil,
              status: nil,
              title: nil,
              type: nil
            ),
            fields: nil,
            files: :array,
            frozen: nil,
            generated: nil,
            id: nil,
            items: :array,
            justifies: :array,
            kind: nil,
            linked_from: :array,
            links_to: :array,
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
            supersedes: :array,
            tags: :array,
            title: nil,
            type: nil,
            unit: nil,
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

          # The records of the types dsm keeps: RECORD TYPE ALIAS TITLE
          #
          # The source's (DIR, --repo's, --space's, else the current directory's), from
          # its index, by path. --type: those types only (a type or its noun; a comma
          # list). --where KEY=V[,V...]: those whose front matter KEY is one of
          # the values (a list: holds one; KEY=: has none); again: each. --keys:
          # those keys only in fields, and body (its body) and git (what git says of
          # it: commits, each commit of the store's repos whose Dsm-Item: names it,
          # its id, an alias or <id>#<anchor>: {repo, sha, merged, subject, ref};
          # branches, those whose names name it, repo:branch), text (its file as it
          # is) and files (its files beside it: file, part, text), those two with
          # --json alone. --json: id, type, alias
          # (the word it is said by), title, aliases, path, url, store, fields (its
          # front matter), markers (its bold markers: **Name:** paragraphs, each its
          # text and line), tasks_done and tasks_total (## Tasks), links (its link
          # fields' ids), commit and blob (what it was read from), file (its path in
          # the store). --up: the stores
          # above too, nearest first; --at: as the store's commit rev held them.
          #
          # Method dsm.record.list (dsm list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param where [String, Numeric, Array<String, Numeric>] Only those whose KEY is one of the values
          #   (KEY=: none); once per key (key=values; repeatable)
          # @param keys [String, Numeric] Only these front matter keys in fields; body, git, text, files: those
          #   too (keys)
          # @param up [Boolean] The stores above it too, to the top (each row's store)
          # @param at [String, Numeric] The records at the store's commit rev (no git) (rev)
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs: wsm repo list), from
          #   anywhere (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
          # @param alias [String, Array<String>] Only the rows whose alias matches: globs (--alias=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param aliases [String, Array<String>] Only the rows whose aliases matches: globs (--aliases=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
          # @param fields [String, Array<String>] Only the rows whose fields matches: globs (--fields=GLOBS)
          # @param markers [String, Array<String>] Only the rows whose markers matches: globs (--markers=GLOBS)
          # @param tasks_done [String, Array<String>] Only the rows whose tasks_done matches: globs
          #   (--tasks_done=GLOBS)
          # @param tasks_total [String, Array<String>] Only the rows whose tasks_total matches: globs
          #   (--tasks_total=GLOBS)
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
          # @param dir [String, Numeric] (the argument [dir])
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            where: nil,
            keys: nil,
            up: nil,
            at: nil,
            repo: nil,
            space: nil,
            yes: nil,
            id: nil,
            type: nil,
            alias: nil,
            title: nil,
            aliases: nil,
            path: nil,
            url: nil,
            store: nil,
            fields: nil,
            markers: nil,
            tasks_done: nil,
            tasks_total: nil,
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
              "where" => where && Array(where),
              "keys" => keys,
              "up" => up,
              "at" => at,
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "id" => id,
              "type" => type,
              "alias" => binding.local_variable_get(:alias),
              "title" => title,
              "aliases" => aliases,
              "path" => path,
              "url" => url,
              "store" => store,
              "fields" => fields,
              "markers" => markers,
              "tasks_done" => tasks_done,
              "tasks_total" => tasks_total,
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
            call("dsm.record.list", params, &)
          end

          # One record or document: its fields, files, documents and refs
          #
          # REF is an id, an alias (the record that holds it, else the latest that did,
          # said), a path or <id>#<anchor>; a document's (an attachment's too)
          # path (FORMAT.md 2.9) is the document (its fields, what names it; --front-
          # matter: its front matter whole, as JSON). A record's --json: id,
          # alias, type, path, url, title, blob, commit, aliases, branches and
          # commit_log (what git says of it), files (its attachments beside it),
          # documents, refs, backlinks, body, sections (its ## sections by heading),
          # fields (its front matter) and version (the store's, as dsm index --json
          # gives it). --text: its file as it is.
          #
          # Method dsm.record.show (dsm show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param text [Boolean] Print its file as it is
          # @param url [Boolean] Print only its link in the anfs ui (DSM_UI_URL)
          # @param front_matter [Boolean] Print only a document's front matter, as JSON
          # @param up [Boolean] Look for REF in the stores above too, nearest first
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric] (required; the argument ref)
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
            repo: nil,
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
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "ref" => ref
            }
            call("dsm.record.show", params, &)
          end

          # A new record of a type dsm keeps, placed by its declaration
          #
          # --from: its text whole (front matter and body: its tool's), type: its
          # type's noun when given. dsm places it (the type's place:), gives its id
          # (the store's prefix and a hash; a named type's: --name, else its front
          # matter's id) and its alias by the type's alias: rule (a record that holds a
          # word and has none is given one: a word of core's list none holds), and
          # writes generated: for an agent (DSM_AGENT). 73: its file is there, or a
          # given alias is held. Prints its path, then its link in the anfs ui; --json:
          # id, type, alias, path, url, commit.
          #
          # Method dsm.record.create (dsm create; aliases: new). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param type [String, Numeric] The record's type (dsm record list --type) (type)
          # @param from [String, Numeric] Its text whole, front matter too (- is stdin) (file)
          # @param slug [String, Numeric] Its file's slug (default: its title's) (slug)
          # @param name [String, Numeric] A named type's id (name)
          # @param commit [Boolean] Commit it
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param items [String, Numeric] The commit's Dsm-Item: trailers (default: its id; --commit) (ids)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            type: nil,
            from: nil,
            slug: nil,
            name: nil,
            commit: nil,
            message: nil,
            items: nil,
            trailer: nil,
            source: nil,
            repo: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "type" => type,
              "from" => from,
              "slug" => slug,
              "name" => name,
              "commit" => commit,
              "message" => message,
              "items" => items,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "repo" => repo,
              "space" => space,
              "yes" => yes
            }
            call("dsm.record.create", params, &)
          end

          # Change a record: its front matter keys, its body, or its text whole
          #
          # KEY=VALUE sets a front matter key (VALUE as YAML: done, "a: b", [a, b];
          # a key it lacks goes before generated:), KEY= takes it out; --from: its
          # text whole (front matter and body, its id kept); --body-from: its body
          # (below the front matter). --if BLOB: refused (75) when its file is no
          # longer that blob (what was read is stale). Its aliases made right by its
          # type's rule (a word another record holds now is given up for a new one).
          # Written, not committed: dsm record commit, or --commit. --json: id, type,
          # alias, path, blob, commit, changed.
          #
          # Method dsm.record.update (dsm update; aliases: set). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param from [String, Numeric] Its text whole (- is stdin) (file)
          # @param body_from [String, Numeric] Its body (- is stdin) (file)
          # @param if [String, Numeric] Only if its file is this blob (75 when not) (blob)
          # @param commit [Boolean] Commit it
          # @param message [String, Numeric] The commit's subject (--commit) (text)
          # @param items [String, Numeric] The commit's Dsm-Item: trailers (default: its id; --commit) (ids)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (--commit)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric] (required; the argument ref)
          # @param assignment [String, Numeric, Array<String, Numeric>] (the argument [assignment...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def update(
            ref:,
            from: nil,
            body_from: nil,
            if: nil,
            commit: nil,
            message: nil,
            items: nil,
            trailer: nil,
            source: nil,
            repo: nil,
            space: nil,
            yes: nil,
            assignment: nil,
            &
          )
            params = {
              "from" => from,
              "body_from" => body_from,
              "if" => binding.local_variable_get(:if),
              "commit" => commit,
              "message" => message,
              "items" => items,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "ref" => ref,
              "assignment" => assignment
            }
            call("dsm.record.update", params, &)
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
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Array<String>] Only the rows whose ref matches: globs (--ref=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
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
          # @param ref_arg [String, Numeric, Array<String, Numeric>] (required; the argument ref...)
          # @return [Array<ResolveResult>, Anfs::SDK::Page] a row each: the fields are ResolveResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def resolve(
            ref_arg:,
            source: nil,
            repo: nil,
            space: nil,
            yes: nil,
            ref: nil,
            status: nil,
            store: nil,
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
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "ref" => ref,
              "status" => status,
              "store" => store,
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
            call("dsm.record.resolve", params, &)
          end

          # Commit records in one commit, a Dsm-Item: per item
          #
          # Each REF a record (id, alias, path) or a file of the store; git add, then
          # git commit --only of their files, with -m's subject and a Dsm-Item:
          # trailer per id of --items (default: the records named). --json: commit,
          # paths.
          #
          # Method dsm.record.commit (dsm commit). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param message [String, Numeric] The commit's subject (text)
          # @param items [String, Numeric] Its Dsm-Item: trailers (comma-separated; default: the records named)
          #   (ids)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer (give it once per trailer)
          #   (text; repeatable)
          # @param source [String, Numeric] The source (default: the current directory's) (dir)
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param ref [String, Numeric, Array<String, Numeric>] (required; the argument ref...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def commit(
            ref:,
            message: nil,
            items: nil,
            trailer: nil,
            source: nil,
            repo: nil,
            space: nil,
            yes: nil,
            &
          )
            params = {
              "message" => message,
              "items" => items,
              "trailer" => trailer && Array(trailer),
              "source" => source,
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "ref" => ref
            }
            call("dsm.record.commit", params, &)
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
          # the record's link in the anfs ui (DSM_UI_URL), where the answer panel is;
          # then run dsm wait <id> in the background. --json: {id, path, round,
          # questions, commit, url}.
          #
          # Method dsm.record.ask (dsm ask). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs; default: the current
          #   directory's) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param question [String, Numeric] The question (one; more with --from) (text)
          # @param type [String, Numeric] bool, select, multi or text (the default) (type)
          # @param options [String, Numeric] select's and multi's choices, comma-separated (list)
          # @param from [String, Numeric] The questions as YAML (- is stdin) (file)
          # @param by [String, Numeric] Who asks (default DSM_AGENT, else human:<user>) (actor)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ask(
            id:,
            repo: nil,
            space: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            question: nil,
            type: nil,
            options: nil,
            from: nil,
            by: nil,
            yes: nil,
            &
          )
            params = {
              "repo" => repo,
              "space" => space,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "question" => question,
              "type" => type,
              "options" => options,
              "from" => from,
              "by" => by,
              "yes" => yes,
              "id" => id
            }
            call("dsm.record.ask", params, &)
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
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs; default: the current
          #   directory's) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param message [String, Numeric] The commit's subject (default: what changed) (text)
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param note [String, Numeric] A note with it (free text) (text)
          # @param discuss [Boolean] Send it back to a conversation: state discuss
          # @param withdraw [Boolean] Take the question back: state withdrawn
          # @param by [String, Numeric] Who answers (default DSM_AGENT, else human:<user>) (actor)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @param question [String, Numeric] (required; the argument question)
          # @param value [String, Numeric] (the argument [value])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def answer(
            id:,
            question:,
            repo: nil,
            space: nil,
            no_commit: nil,
            message: nil,
            trailer: nil,
            note: nil,
            discuss: nil,
            withdraw: nil,
            by: nil,
            yes: nil,
            value: nil,
            &
          )
            params = {
              "repo" => repo,
              "space" => space,
              "no_commit" => no_commit,
              "message" => message,
              "trailer" => trailer && Array(trailer),
              "note" => note,
              "discuss" => discuss,
              "withdraw" => withdraw,
              "by" => by,
              "yes" => yes,
              "id" => id,
              "question" => question,
              "value" => value
            }
            call("dsm.record.answer", params, &)
          end

          # Wait until a record's questions are answered
          #
          # Waits for the questions open now: exit 0 once all of them (--answered any:
          # one) are no longer open (answered, to discuss or withdrawn), 1 at the
          # timeout; 0 at once when none is open. Built to run as a background
          # command. Woken by the question.answered and question.asked events of the
          # record (the source's space), any source.updated, and a change of the file (a
          # pull); the file is read again then, never on a timer. Then prints those
          # questions (--json: dsm question list's rows).
          #
          # Method dsm.record.wait (dsm wait). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs; default: the current
          #   directory's) (id)
          # @param space [String, Numeric] The source: the docs store of this wsm space (id)
          # @param answered [String, Numeric] all (the default) or any (which)
          # @param timeout [String, Numeric] Give up after this long (default 3600) (secs)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Hash, Array<Hash>] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def wait(
            id:,
            repo: nil,
            space: nil,
            answered: nil,
            timeout: nil,
            yes: nil,
            &
          )
            params = {
              "repo" => repo,
              "space" => space,
              "answered" => answered,
              "timeout" => timeout,
              "yes" => yes,
              "id" => id
            }
            call("dsm.record.wait", params, &)
          end

          # dsm record question: 2 methods
          class Question < ::Anfs::SDK::Tool
            # The result of dsm.record.question.list: a row with the fields answer (String, nil), answered_at
            # (String, nil), answered_by (String, nil), asked_at (String, nil), asked_by (String, nil), file
            # (String, nil), id (String, nil), item (String, nil), item_state (String, nil), note (String, nil),
            # options (Array<String>), prompt (String, nil), round (Numeric, nil), session (String, nil), state
            # (String, nil), title (String, nil), type (String, nil), unit (String, nil), url (String, nil), value
            # (String, nil).
            ListResult = ::Anfs::SDK::Result.define(
              answer: nil,
              answered_at: nil,
              answered_by: nil,
              asked_at: nil,
              asked_by: nil,
              file: nil,
              id: nil,
              item: nil,
              item_state: nil,
              note: nil,
              options: :array,
              prompt: nil,
              round: nil,
              session: nil,
              state: nil,
              title: nil,
              type: nil,
              unit: nil,
              url: nil,
              value: nil
            )

            # The result of dsm.record.question.show: the object with the fields answered_at (String, nil),
            # answered_by (String, nil), asked_at (String, nil), asked_by (String, nil), id (String, nil), item
            # (String, nil), item_state (String, nil), note (String, nil), options (Array<String>), prompt
            # (String, nil), round (Numeric, nil), session (String, nil), state (String, nil), title (String,
            # nil), type (String, nil), unit (String, nil), url (String, nil), value (String, nil).
            ShowResult = ::Anfs::SDK::Result.define(
              answered_at: nil,
              answered_by: nil,
              asked_at: nil,
              asked_by: nil,
              id: nil,
              item: nil,
              item_state: nil,
              note: nil,
              options: :array,
              prompt: nil,
              round: nil,
              session: nil,
              state: nil,
              title: nil,
              type: nil,
              unit: nil,
              url: nil,
              value: nil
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
            # Method dsm.record.question.list (dsm question list; aliases: ls). Grant: read. Package: anfs/dsm.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs; default: the current
            #   directory's) (id)
            # @param space [String, Numeric] The source: the docs store of this wsm space (id)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
            # @param item [String, Array<String>] Only the rows whose item matches: globs (--item=GLOBS)
            # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
            # @param type [String, Array<String>] Only the rows whose type matches: globs (--type=GLOBS)
            # @param answer [String, Array<String>] Only the rows whose answer matches: globs (--answer=GLOBS)
            # @param prompt [String, Array<String>] Only the rows whose prompt matches: globs (--prompt=GLOBS)
            # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
            # @param item_state [String, Array<String>] Only the rows whose item_state matches: globs
            #   (--item_state=GLOBS)
            # @param unit [String, Array<String>] Only the rows whose unit matches: globs (--unit=GLOBS)
            # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
            # @param file [String, Array<String>] Only the rows whose file matches: globs (--file=GLOBS)
            # @param round [String, Array<String>] Only the rows whose round matches: globs (--round=GLOBS)
            # @param options [String, Array<String>] Only the rows whose options matches: globs (--options=GLOBS)
            # @param value [String, Array<String>] Only the rows whose value matches: globs (--value=GLOBS)
            # @param note [String, Array<String>] Only the rows whose note matches: globs (--note=GLOBS)
            # @param asked_by [String, Array<String>] Only the rows whose asked_by matches: globs
            #   (--asked_by=GLOBS)
            # @param session [String, Array<String>] Only the rows whose session matches: globs (--session=GLOBS)
            # @param asked_at [String, Array<String>] Only the rows whose asked_at matches: globs
            #   (--asked_at=GLOBS)
            # @param answered_by [String, Array<String>] Only the rows whose answered_by matches: globs
            #   (--answered_by=GLOBS)
            # @param answered_at [String, Array<String>] Only the rows whose answered_at matches: globs
            #   (--answered_at=GLOBS)
            # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
            # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
            # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
            #   result is then {rows, total, offset, next_cursor}
            # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
            # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
            #   not with after)
            # @param id_arg [String, Numeric] (the argument [id])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              repo: nil,
              space: nil,
              yes: nil,
              id: nil,
              item: nil,
              state: nil,
              type: nil,
              answer: nil,
              prompt: nil,
              title: nil,
              item_state: nil,
              unit: nil,
              url: nil,
              file: nil,
              round: nil,
              options: nil,
              value: nil,
              note: nil,
              asked_by: nil,
              session: nil,
              asked_at: nil,
              answered_by: nil,
              answered_at: nil,
              sort: nil,
              columns: nil,
              limit: nil,
              after: nil,
              offset: nil,
              id_arg: nil,
              &
            )
              params = {
                "repo" => repo,
                "space" => space,
                "yes" => yes,
                "id" => id,
                "item" => item,
                "state" => state,
                "type" => type,
                "answer" => answer,
                "prompt" => prompt,
                "title" => title,
                "item_state" => item_state,
                "unit" => unit,
                "url" => url,
                "file" => file,
                "round" => round,
                "options" => options,
                "value" => value,
                "note" => note,
                "asked_by" => asked_by,
                "session" => session,
                "asked_at" => asked_at,
                "answered_by" => answered_by,
                "answered_at" => answered_at,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "id_arg" => id_arg
              }
              call("dsm.record.question.list", params, &)
            end

            # One question: its prompt, its choices, its answer and who gave it
            #
            # Record ID's question QUESTION (Q<n>), from its <id>.qa.yml: its fields as
            # dsm question list's row, the record's title and state, its link in the
            # anfs ui (the record's page, where the answer panel is). --json: the row.
            #
            # Method dsm.record.question.show (dsm question show). Grant: read. Package: anfs/dsm.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The source as a wsm repository id (anfs/docs; default: the current
            #   directory's) (id)
            # @param space [String, Numeric] The source: the docs store of this wsm space (id)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param id [String, Numeric] (required; the argument id)
            # @param question [String, Numeric] (required; the argument question)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              id:,
              question:,
              repo: nil,
              space: nil,
              yes: nil,
              &
            )
              params = {
                "repo" => repo,
                "space" => space,
                "yes" => yes,
                "id" => id,
                "question" => question
              }
              call("dsm.record.question.show", params, &)
            end
          end
        end

        # dsm notice: 6 methods
        class Notice < ::Anfs::SDK::Tool
          # The result of dsm.notice.list: a row with the fields asker (String, nil), audience (Array<String>),
          # comment_by (String, nil), consulted (Array<String>), date (String, nil), document (String, nil),
          # expires (String, nil), id (String, nil), in_force (Boolean, nil), informed (Array<String>), owed
          # (Boolean, nil), path (String, nil), pending (Numeric, nil), posted_at (String, nil), poster (String,
          # nil), register (String, nil), responsible (Array<String>), role (String, nil), state (String, nil),
          # status (String, nil), summary (String, nil), superseded_by (Array<String>), supersedes (String,
          # nil), title (String, nil), url (String, nil), visible (Boolean, nil), written (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            asker: nil,
            audience: :array,
            comment_by: nil,
            consulted: :array,
            date: nil,
            document: nil,
            expires: nil,
            id: nil,
            in_force: nil,
            informed: :array,
            owed: nil,
            path: nil,
            pending: nil,
            posted_at: nil,
            poster: nil,
            register: nil,
            responsible: :array,
            role: nil,
            state: nil,
            status: nil,
            summary: nil,
            superseded_by: :array,
            supersedes: nil,
            title: nil,
            url: nil,
            visible: nil,
            written: nil
          )

          # Post a notice to the register: what everyone is expected to know
          #
          # Written to the register the asking space resolves to (its dsm.stores.register,
          # up the tree; the top's docs store by default) as notices/<id>.yml, an id with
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
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param repo [String, Numeric] A docs store's wsm repository id: its space asks (id)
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
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param title [String, Numeric, Array<String, Numeric>] (required; the argument title...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def post(
            title:,
            space: nil,
            repo: nil,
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
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "repo" => repo,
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
              "yes" => yes,
              "title" => title
            }
            call("dsm.notice.post", params, &)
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
          # --json adds summary, audience, responsible, consulted, informed, comment_by,
          # expires, supersedes, superseded_by, document, visible, in_force, owed (a
          # response or action due from the asking space), pending (the addressed
          # spaces still pending), written (the state as written), path, url, asker
          # (the asking space) and register.
          #
          # Method dsm.notice.list (dsm notice list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param repo [String, Numeric] A docs store's wsm repository id: its space asks (id)
          # @param in_force [Boolean] Only what is in force for the asking space
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Array<String>] Only the rows whose id matches: globs (--id=GLOBS)
          # @param state [String, Array<String>] Only the rows whose state matches: globs (--state=GLOBS)
          # @param date [String, Array<String>] Only the rows whose date matches: globs (--date=GLOBS)
          # @param poster [String, Array<String>] Only the rows whose poster matches: globs (--poster=GLOBS)
          # @param role [String, Array<String>] Only the rows whose role matches: globs (--role=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param title [String, Array<String>] Only the rows whose title matches: globs (--title=GLOBS)
          # @param summary [String, Array<String>] Only the rows whose summary matches: globs (--summary=GLOBS)
          # @param posted_at [String, Array<String>] Only the rows whose posted_at matches: globs
          #   (--posted_at=GLOBS)
          # @param audience [String, Array<String>] Only the rows whose audience matches: globs
          #   (--audience=GLOBS)
          # @param responsible [String, Array<String>] Only the rows whose responsible matches: globs
          #   (--responsible=GLOBS)
          # @param consulted [String, Array<String>] Only the rows whose consulted matches: globs
          #   (--consulted=GLOBS)
          # @param informed [String, Array<String>] Only the rows whose informed matches: globs
          #   (--informed=GLOBS)
          # @param comment_by [String, Array<String>] Only the rows whose comment_by matches: globs
          #   (--comment_by=GLOBS)
          # @param expires [String, Array<String>] Only the rows whose expires matches: globs (--expires=GLOBS)
          # @param supersedes [String, Array<String>] Only the rows whose supersedes matches: globs
          #   (--supersedes=GLOBS)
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
            space: nil,
            repo: nil,
            in_force: nil,
            yes: nil,
            id: nil,
            state: nil,
            date: nil,
            poster: nil,
            role: nil,
            status: nil,
            title: nil,
            summary: nil,
            posted_at: nil,
            audience: nil,
            responsible: nil,
            consulted: nil,
            informed: nil,
            comment_by: nil,
            expires: nil,
            supersedes: nil,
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
              "space" => space,
              "repo" => repo,
              "in_force" => in_force,
              "yes" => yes,
              "id" => id,
              "state" => state,
              "date" => date,
              "poster" => poster,
              "role" => role,
              "status" => status,
              "title" => title,
              "summary" => summary,
              "posted_at" => posted_at,
              "audience" => audience,
              "responsible" => responsible,
              "consulted" => consulted,
              "informed" => informed,
              "comment_by" => comment_by,
              "expires" => expires,
              "supersedes" => supersedes,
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
            call("dsm.notice.list", params, &)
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
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param repo [String, Numeric] A docs store's wsm repository id: its space asks (id)
          # @param url [Boolean] Print only its link in the anfs ui (DSM_UI_URL)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            id:,
            space: nil,
            repo: nil,
            url: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "repo" => repo,
              "url" => url,
              "yes" => yes,
              "id" => id
            }
            call("dsm.notice.show", params, &)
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
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param repo [String, Numeric] A docs store's wsm repository id: its space asks (id)
          # @param comment [String, Numeric] A comment with it (- takes it out) (text)
          # @param ack [String, Numeric] Acknowledged: yes (the default) or no (yesno)
          # @param discuss [Boolean] Ask to talk it over
          # @param question [String, Numeric] The question answered (Q<n>), in place of the asking space's (q)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def respond(
            id:,
            space: nil,
            repo: nil,
            comment: nil,
            ack: nil,
            discuss: nil,
            question: nil,
            no_commit: nil,
            trailer: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "repo" => repo,
              "comment" => comment,
              "ack" => ack,
              "discuss" => discuss,
              "question" => question,
              "no_commit" => no_commit,
              "trailer" => trailer && Array(trailer),
              "yes" => yes,
              "id" => id
            }
            call("dsm.notice.respond", params, &)
          end

          # Make a proposal final: in force from now
          #
          # The poster's (or a space above it). Held while its comment period is open
          # and a Consulted space has not responded. One commit, then notice.finalized.
          #
          # Method dsm.notice.finalize (dsm notice finalize). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param repo [String, Numeric] A docs store's wsm repository id: its space asks (id)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def finalize(
            id:,
            space: nil,
            repo: nil,
            no_commit: nil,
            trailer: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "repo" => repo,
              "no_commit" => no_commit,
              "trailer" => trailer && Array(trailer),
              "yes" => yes,
              "id" => id
            }
            call("dsm.notice.finalize", params, &)
          end

          # Withdraw a notice: out of force, kept in the register
          #
          # The poster's (or a space above it). One commit, then notice.withdrawn.
          #
          # Method dsm.notice.withdraw (dsm notice withdraw). Grant: write. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param space [String, Numeric] The space that asks (default: the one the current directory is in)
          #   (id)
          # @param repo [String, Numeric] A docs store's wsm repository id: its space asks (id)
          # @param reason [String, Numeric] Why (text)
          # @param no_commit [Boolean] Write the file; commit nothing
          # @param trailer [String, Numeric, Array<String, Numeric>] Another trailer for the commit (give it
          #   once per trailer) (text; repeatable)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param id [String, Numeric] (required; the argument id)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def withdraw(
            id:,
            space: nil,
            repo: nil,
            reason: nil,
            no_commit: nil,
            trailer: nil,
            yes: nil,
            &
          )
            params = {
              "space" => space,
              "repo" => repo,
              "reason" => reason,
              "no_commit" => no_commit,
              "trailer" => trailer && Array(trailer),
              "yes" => yes,
              "id" => id
            }
            call("dsm.notice.withdraw", params, &)
          end
        end

        # dsm store: 4 methods
        class Store < ::Anfs::SDK::Tool
          # The result of dsm.store.list: a row with the fields above (Array<String>), deprecated
          # (Array<String>), file (String, nil), id (String, nil), ids (Array<String>), kind (String, nil),
          # prefix (String, nil), repos (Array<String>), settings (String, nil), source (String, nil), source_id
          # (String, nil), space (String, nil), spaces (Hash, nil), store (String, nil), up (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            above: :array,
            deprecated: :array,
            file: nil,
            id: nil,
            ids: :array,
            kind: nil,
            prefix: nil,
            repos: :array,
            settings: nil,
            source: nil,
            source_id: nil,
            space: nil,
            spaces: nil,
            store: nil,
            up: nil
          )

          # The result of dsm.store.show: the object with the fields above (Array<Hash>), adr (Hash), deprecated
          # (Array<String>), docs (String, nil), file (String, nil), for_space (String, nil), id (String, nil),
          # kind (String, nil), planned (Array<String>), prefix (String, nil), priorities (Hash), register
          # (String, nil), repos (Array<Hash>), settings (String, nil), source (Hash), space (String, nil),
          # store (String, nil), unresolved (Array<Hash>).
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
            id: nil,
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

          # The docs stores: STORE SPACE KIND SOURCE REPOS
          #
          # Found through wsm (wsm ls, wsm repo list): the repository each space's
          # space.yml names in dsm.stores (docs:, register:) is a store, named by its
          # prefix (its .anfs/store.yml). KIND is docs, or register (a register that is
          # no space's docs: .anfs/id, .anfs/store.yml and notices/). REPOS are the
          # repos whose commits count for its items: its space's tree (each repository
          # by the nearest store up the tree), its source: entries among them. --json's up is
          # the store above it (its parent space's docs), above every one up to the top;
          # spaces each installed space that reads it as its docs (its own, or the nearest
          # up the tree): its dir and its register; deprecated the old keys it is read from (unmigrated: no
          # .anfs/store.yml yet,
          # dsm migrate). A store whose settings cannot be read is a warning naming it,
          # and is left out; so is an id that names no repo (dsm validate).
          #
          # Method dsm.store.list (dsm store list; aliases: ls). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] Only the store that is this wsm repository (anfs/docs) (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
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
            repo: nil,
            yes: nil,
            store: nil,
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
              "store" => store,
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
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            call("dsm.store.list", params, &)
          end

          # One docs store: its space, id, settings and repos
          #
          # Above: the stores above it, nearest first (its parent spaces' docs), which a
          # reader in it reads too. Docs and Register: the stores the space resolves to
          # (--space's, else the store's own; a space with none reads its parent's).
          # Repos: each one whose commits count for its items, with its clone here and
          # its git common directory; Unresolved: the ids that name no repo here;
          # Planned: the repos to come (planned:); Priorities: what each priority means
          # (priorities:); adr: where its decision records are (FORMAT.md 2.6);
          # Deprecated: the old keys it is read from. STORE: its name, or a space (the
          # store it reads). --repo or --space in place of STORE: the store that is
          # that repository, or that the space reads; --path: the store a file is in (exit 1 when none); none:
          # the current directory's,
          # as dsm list finds it (its files, or a repo whose commits count for it).
          #
          # Method dsm.store.show (dsm store show). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param path [String, Numeric] The store this file is in (it need not exist yet) (file)
          # @param repo [String, Numeric] The store as a wsm repository (anfs/docs: wsm repo list) (id)
          # @param space [String, Numeric] The store the wsm space reads (its own, else the nearest up the tree)
          #   (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] A store's name, or a space (the argument [store])
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            path: nil,
            repo: nil,
            space: nil,
            yes: nil,
            store: nil,
            &
          )
            params = {
              "path" => path,
              "repo" => repo,
              "space" => space,
              "yes" => yes,
              "store" => store
            }
            call("dsm.store.show", params, &)
          end

          # Print a docs store's directory
          #
          # Its clone (dsm store list's SOURCE): STORE its name (dsm store list's
          # STORE) or a space (the store it reads: its own, else the nearest up the
          # tree). None: the current directory's, as dsm store show finds it. A store
          # not found: exit 1
          #
          # Method dsm.store.path (dsm store path). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] A store's name, or a space (the argument [store])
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
            call("dsm.store.path", params, &)
          end

          # Change to a docs store's directory (needs the shell function)
          #
          # Where dsm store path says, through dsm's shell function (its
          # sh/20-tools/dsm.sh): a program cannot change its shell's directory. None:
          # the current directory's store
          #
          # Method dsm.store.cd (dsm store cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param store [String, Numeric] A store's name, or a space (the argument [store])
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
            call("dsm.store.cd", params, &)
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
            call("dsm.section.show", params, &)
          end
        end

        # dsm config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of dsm.config.list: a row with the fields file (String, nil), from (String, nil), name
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
            call("dsm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method dsm.config.show (dsm config show). Grant: read. Package: anfs/dsm.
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
            call("dsm.config.show", params, &)
          end

          # Set settings in dsm.local.env (NAME=VALUE)
          #
          # Method dsm.config.update (dsm config update; aliases: set). Grant: write. Package: anfs/dsm.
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
            call("dsm.config.update", params, &)
          end

          # Take settings out of dsm.local.env
          #
          # Method dsm.config.remove (dsm config remove; aliases: rm). Grant: write. Package: anfs/dsm.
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
            call("dsm.config.remove", params, &)
          end
        end

        # dsm validate: 5 methods
        class Validate < ::Anfs::SDK::Tool
          # The result of dsm.validate.store: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          StoreResult = ::Anfs::SDK::Result.define(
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

          # The result of dsm.validate.question: a row with the fields detail (String, nil), field (String,
          # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
          # (String, nil), thing (String, nil), tool (String, nil).
          QuestionResult = ::Anfs::SDK::Result.define(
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

          # The result of dsm.validate.doc: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          DocResult = ::Anfs::SDK::Result.define(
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

          # The result of dsm.validate.notice: a row with the fields detail (String, nil), field (String, nil),
          # file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status (String,
          # nil), thing (String, nil), tool (String, nil).
          NoticeResult = ::Anfs::SDK::Result.define(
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

          # The result of dsm.validate.config: a row with the fields detail (String, nil), field (String, nil),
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

          # The store against FORMAT.md: records, documents, register, glossaries
          #
          # The store's rules of FORMAT.md (its [lint: <rule>] marks, each a RULE)
          # over the store: DIR, --repo's or --space's, else the current directory's:
          # its format, its records' files, ids, aliases and references, the markers
          # and links of every document, renames in git, the documents, the questions,
          # the register, the glossaries and the project's settings (what a record's
          # fields mean is its tool's validate: wim validate). THING is the file (file
          # and line in --json), STATUS fail (an error), warn (a warning) or ok: a
          # clean store's row, and an info (a rule the store set to it:
          # glossary.vocabulary), shown with -a, never an exit. The glossaries
          # (GLOSSARY.md, the tree's docs/concepts/glossary.md): their shape, and each
          # word they avoid in an open record, a standard, a guide or a consumers'
          # page. Exit 1 on a fail (--strict: a warn too).
          #
          # Method dsm.validate.store (dsm validate store). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every row, the ok ones too
          # @param strict [Boolean] A warning fails too (exit 1)
          # @param repo [String, Numeric] The store as a wsm repository id (anfs/docs: wsm repo list) (id)
          # @param space [String, Numeric] The store: the docs store of this wsm space (id)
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
          # @param dir [String, Numeric] (the argument [dir])
          # @return [Array<StoreResult>, Anfs::SDK::Page] a row each: the fields are StoreResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def store(
            all: nil,
            strict: nil,
            repo: nil,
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
              "repo" => repo,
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
            call("dsm.validate.store", params, &)
          end

          # Its questions against their rules: those named, or every one
          #
          # Each question named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method dsm.validate.question (dsm validate question). Grant: read. Package: anfs/dsm.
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
          # @param question [String, Numeric, Array<String, Numeric>] (the argument [question...])
          # @return [Array<QuestionResult>, Anfs::SDK::Page] a row each: the fields are QuestionResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def question(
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
            call("dsm.validate.question", params, &)
          end

          # Its docs against their rules: those named, or every one
          #
          # Each doc named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method dsm.validate.doc (dsm validate doc). Grant: read. Package: anfs/dsm.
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
          # @param doc [String, Numeric, Array<String, Numeric>] (the argument [doc...])
          # @return [Array<DocResult>, Anfs::SDK::Page] a row each: the fields are DocResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def doc(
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
            doc: nil,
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
              "doc" => doc
            }
            call("dsm.validate.doc", params, &)
          end

          # Its register against their rules: those named, or every one
          #
          # Each notice named (a name, <org>/<name>, or its directory: a path), or
          # every one; --staged: those git's index changes, as staged (the hook
          # runner's); --at: as a commit holds them (for the release gate). Static:
          # no network, secrets or running services.
          #
          # Method dsm.validate.notice (dsm validate notice). Grant: read. Package: anfs/dsm.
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
          # @param notice [String, Numeric, Array<String, Numeric>] (the argument [notice...])
          # @return [Array<NoticeResult>, Anfs::SDK::Page] a row each: the fields are NoticeResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def notice(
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
            call("dsm.validate.notice", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method dsm.validate.config (dsm validate config). Grant: read. Package: anfs/dsm.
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
            call("dsm.validate.config", params, &)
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
          # @param repo [String, Numeric] The store's source as a wsm repository id (anfs/docs: wsm repo list)
          #   (id)
          # @param source [String, Numeric] The store's source (default: the current directory's project's)
          #   (dir)
          # @param space [String, Numeric] The store's source: the docs store of this wsm space (id)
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
            source: nil,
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
              "repo" => repo,
              "source" => source,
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
            call("dsm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method dsm.git.status (dsm git status). Grant: read. Package: anfs/dsm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The store's source as a wsm repository id (anfs/docs: wsm repo list)
          #   (id)
          # @param source [String, Numeric] The store's source (default: the current directory's project's)
          #   (dir)
          # @param space [String, Numeric] The store's source: the docs store of this wsm space (id)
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
            source: nil,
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
              "repo" => repo,
              "source" => source,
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
            call("dsm.git.status", params, &)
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
          # @param repo [String, Numeric] The store's source as a wsm repository id (anfs/docs: wsm repo list)
          #   (id)
          # @param source [String, Numeric] The store's source (default: the current directory's project's)
          #   (dir)
          # @param space [String, Numeric] The store's source: the docs store of this wsm space (id)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param hook [String, Numeric] (required; the argument hook)
          # @param arg [String, Numeric, Array<String, Numeric>] (the argument [arg...])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def check(
            hook:,
            repo: nil,
            source: nil,
            space: nil,
            yes: nil,
            arg: nil,
            &
          )
            params = {
              "repo" => repo,
              "source" => source,
              "space" => space,
              "yes" => yes,
              "hook" => hook,
              "arg" => arg
            }
            call("dsm.git.check", params, &)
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
            # @param repo [String, Numeric] The store's source as a wsm repository id (anfs/docs: wsm repo list)
            #   (id)
            # @param source [String, Numeric] The store's source (default: the current directory's project's)
            #   (dir)
            # @param space [String, Numeric] The store's source: the docs store of this wsm space (id)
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
            # @param store [String, Array<String>] Only the rows whose store matches: globs (--store=GLOBS)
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
              source: nil,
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
              store: nil,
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
                "source" => source,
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
                "store" => store,
                "files" => files,
                "sort" => sort,
                "columns" => columns,
                "limit" => limit,
                "after" => after,
                "offset" => offset,
                "name" => name
              }
              call("dsm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method dsm.git.history.show (dsm git history show). Grant: read. Package: anfs/dsm.
            # Experimental: it may change or go in any release.
            #
            # @param repo [String, Numeric] The store's source as a wsm repository id (anfs/docs: wsm repo list)
            #   (id)
            # @param source [String, Numeric] The store's source (default: the current directory's project's)
            #   (dir)
            # @param space [String, Numeric] The store's source: the docs store of this wsm space (id)
            # @param yes [Boolean] Do not ask (-y): every command takes it
            # @param commit [String, Numeric] (required; the argument commit)
            # @return [ShowResult] a frozen Data: the fields are ShowResult's
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def show(
              commit:,
              repo: nil,
              source: nil,
              space: nil,
              yes: nil,
              &
            )
              params = {
                "repo" => repo,
                "source" => source,
                "space" => space,
                "yes" => yes,
                "commit" => commit
              }
              call("dsm.git.history.show", params, &)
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
            # @param repo [String, Numeric] The store's source as a wsm repository id (anfs/docs: wsm repo list)
            #   (id)
            # @param space [String, Numeric] The store's source: the docs store of this wsm space (id)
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
            # @param id [String, Numeric] (the argument [id])
            # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
            # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
            # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
            #   is then {"exit" => 0}
            def list(
              source: nil,
              repo: nil,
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
                "repo" => repo,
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
              call("dsm.git.branch.list", params, &)
            end
          end
        end
      end
    end
  end
end
