# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # anfs's dashboard: core's app, its plugins and collections, as a service of yours
      #
      # The tool anfs-ui (anfs/ui). anfs-ui: 7 methods, the groups config, git, validate.
      class AnfsUi < ::Anfs::SDK::Tool
        # The anfs-ui config commands
        def config
          @config ||= Config.new(@client)
        end

        # The anfs-ui git commands
        def git
          @git ||= Git.new(@client)
        end

        # The anfs-ui validate commands
        def validate
          @validate ||= Validate.new(@client)
        end

        # The result of anfs-ui.status: the object with the fields answering (String, nil), app (String, nil),
        # bundle (String, nil), log (String, nil), pid (String, nil), plugins (Numeric, nil), ruby (String,
        # nil), service (String, nil), status (String, nil), url (String, nil).
        StatusResult = ::Anfs::SDK::Result.define(
          answering: nil,
          app: nil,
          bundle: nil,
          log: nil,
          pid: nil,
          plugins: nil,
          ruby: nil,
          service: nil,
          status: nil,
          url: nil
        )

        # The result of anfs-ui.plugins: a row with the fields collection (String, nil), dir (String, nil),
        # layer (String, nil), package (String, nil).
        PluginsResult = ::Anfs::SDK::Result.define(
          collection: nil,
          dir: nil,
          layer: nil,
          package: nil
        )

        # The result of anfs-ui.collections: a row with the fields collection (String, nil), dashboard
        # (String, nil), door (String, nil), icon (String, nil), label (String, nil), layers (Array<String>),
        # order (Numeric, nil).
        CollectionsResult = ::Anfs::SDK::Result.define(
          collection: nil,
          dashboard: nil,
          door: nil,
          icon: nil,
          label: nil,
          layers: :array,
          order: nil
        )

        # The service, where it listens and whether it answers
        #
        # The service (io.anfs.ui on macOS, anfs-ui.service on Linux): running and
        # its pid, or not; the address it listens on (ANFS_UI_BIND:ANFS_UI_PORT) and
        # whether it answers there; the app it runs, the Ruby it runs on (Homebrew's,
        # or ANFS_UI_RUBY) and its bundle; the plugins it loads. Exit 1 when it is
        # not running or does not answer
        #
        # Method anfs-ui.status (anfs-ui status). Grant: read. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [StatusResult] a frozen Data: the fields are StatusResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def status(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("anfs-ui.status", params, &)
        end

        # Load the service: it starts, and at every login
        #
        # Method anfs-ui.start (anfs-ui start). Grant: write. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be loaded; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def start(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("anfs-ui.start", params, &)
        end

        # Unload the service (it starts again at the next login)
        #
        # Method anfs-ui.stop (anfs-ui stop). Grant: write. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be unloaded; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def stop(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("anfs-ui.stop", params, &)
        end

        # Write the service's unit again and load it
        #
        # Write the service's unit again and load it: the app starts again with the
        # plugins installed now (ppm list --meta ui.plugin), the settings in
        # anfs-ui.env, and the Ruby there is now (its bundle checked first)
        #
        # Method anfs-ui.restart (anfs-ui restart). Grant: write. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be written and loaded; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def restart(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("anfs-ui.restart", params, &)
        end

        # The service's log: the file (macOS) or the journal (Linux)
        #
        # Method anfs-ui.logs (anfs-ui logs). Grant: read, write with follow. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param follow [Boolean] Keep printing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def logs(
          follow: nil,
          yes: nil,
          &
        )
          params = {
            "follow" => follow,
            "yes" => yes
          }
          call("anfs-ui.logs", params, &)
        end

        # The installed packages' ui plugins the dashboard loads
        #
        # The installed packages' ui plugins (meta: {ui: {plugin: <dir>}}, ppm list
        # --meta ui.plugin), in ppm's order: its layer and its directory; --json has
        # the collection its layer is in (the menu's section it shows in; none: Core's,
        # where a plugin whose collection is not installed goes)
        #
        # Method anfs-ui.plugins (anfs-ui plugins). Grant: read. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param package [String, Array<String>] Only the rows whose package matches: globs (--package=GLOBS)
        # @param layer [String, Array<String>] Only the rows whose layer matches: globs (--layer=GLOBS)
        # @param dir [String, Array<String>] Only the rows whose dir matches: globs (--dir=GLOBS)
        # @param collection [String, Array<String>] Only the rows whose collection matches: globs
        #   (--collection=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
        #   result is then {rows, total, offset, next_cursor}
        # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
        # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
        #   not with after)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<PluginsResult>, Anfs::SDK::Page] a row each: the fields are PluginsResult's; given
        # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def plugins(
          yes: nil,
          package: nil,
          layer: nil,
          dir: nil,
          collection: nil,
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
            "package" => package,
            "layer" => layer,
            "dir" => dir,
            "collection" => collection,
            "sort" => sort,
            "columns" => columns,
            "limit" => limit,
            "after" => after,
            "offset" => offset,
            "pattern" => pattern
          }
          call("anfs-ui.plugins", params, &)
        end

        # The installed collections: the menu's sections, in order
        #
        # The collections the installed door packages declare (meta: {ui:
        # {collection: ...}}, ppm list --meta ui.collection): each one's key, its
        # label (TITLE), its door package (FROM), the layers whose packages are its
        # members and its order (RANK: the menu's sections, lowest first); --json has
        # its icon and its dashboard's tiles. A collection whose door is not installed
        # is not listed: it has no section
        #
        # Method anfs-ui.collections (anfs-ui collections). Grant: read. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param collection [String, Array<String>] Only the rows whose collection matches: globs
        #   (--collection=GLOBS)
        # @param label [String, Array<String>] Only the rows whose label matches: globs (--label=GLOBS)
        # @param door [String, Array<String>] Only the rows whose door matches: globs (--door=GLOBS)
        # @param layers [String, Array<String>] Only the rows whose layers matches: globs (--layers=GLOBS)
        # @param order [String, Array<String>] Only the rows whose order matches: globs (--order=GLOBS)
        # @param icon [String, Array<String>] Only the rows whose icon matches: globs (--icon=GLOBS)
        # @param dashboard [String, Array<String>] Only the rows whose dashboard matches: globs
        #   (--dashboard=GLOBS)
        # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
        # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
        # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
        #   result is then {rows, total, offset, next_cursor}
        # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
        # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
        #   not with after)
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<CollectionsResult>, Anfs::SDK::Page] a row each: the fields are CollectionsResult's;
        # given limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def collections(
          yes: nil,
          collection: nil,
          label: nil,
          door: nil,
          layers: nil,
          order: nil,
          icon: nil,
          dashboard: nil,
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
            "collection" => collection,
            "label" => label,
            "door" => door,
            "layers" => layers,
            "order" => order,
            "icon" => icon,
            "dashboard" => dashboard,
            "sort" => sort,
            "columns" => columns,
            "limit" => limit,
            "after" => after,
            "offset" => offset,
            "pattern" => pattern
          }
          call("anfs-ui.collections", params, &)
        end

        # anfs-ui config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of anfs-ui.config.list: a row with the fields file (String, nil), from (String, nil),
          # name (String, nil), tool (String, nil), value (String, nil).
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
          # Method anfs-ui.config.list (anfs-ui config list; aliases: ls). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method anfs-ui.config.show (anfs-ui config show). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.config.show", params, &)
          end

          # Set settings in anfs-ui.local.env (NAME=VALUE)
          #
          # Method anfs-ui.config.update (anfs-ui config update; aliases: set). Grant: write. Package: anfs/ui.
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
            call("anfs-ui.config.update", params, &)
          end

          # Take settings out of anfs-ui.local.env
          #
          # Method anfs-ui.config.remove (anfs-ui config remove; aliases: rm). Grant: write. Package: anfs/ui.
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
            call("anfs-ui.config.remove", params, &)
          end
        end

        # anfs-ui git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The anfs-ui git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of anfs-ui.git.diff: a row with the fields files (Numeric, nil), note (String, nil),
          # record (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of anfs-ui.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method anfs-ui.git.diff (anfs-ui git diff). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method anfs-ui.git.status (anfs-ui git status). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method anfs-ui.git.check (anfs-ui git check). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.git.check", params, &)
          end

          # anfs-ui git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of anfs-ui.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of anfs-ui.git.history.show: the object with the fields author (String, nil), body
            # (String, nil), commit (String, nil), date (String, nil), files (Array<String>), records
            # (Array<Hash>), sha (String, nil), subject (String, nil), trailers (Hash).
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
            # Method anfs-ui.git.history.list (anfs-ui git history list; aliases: ls). Grant: read. Package:
            # anfs/ui.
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
              call("anfs-ui.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method anfs-ui.git.history.show (anfs-ui git history show). Grant: read. Package: anfs/ui.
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
              call("anfs-ui.git.history.show", params, &)
            end
          end
        end

        # anfs-ui validate: 1 method
        class Validate < ::Anfs::SDK::Tool
          # The result of anfs-ui.validate.config: a row with the fields detail (String, nil), field (String,
          # nil), file (String, nil), fix (String, nil), line (Numeric, nil), rule (String, nil), status
          # (String, nil), thing (String, nil), tool (String, nil).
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

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method anfs-ui.validate.config (anfs-ui validate config). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.validate.config", params, &)
          end
        end
      end
    end
  end
end
