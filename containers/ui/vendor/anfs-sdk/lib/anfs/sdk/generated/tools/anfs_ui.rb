# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # anfs's dashboard: core's app, its plugins and collections, as a service of yours
      #
      # The tool anfs-ui (anfs/ui). anfs-ui: 7 methods, the groups config.
      class AnfsUi < ::Anfs::SDK::Tool
        # The anfs-ui config commands
        def config
          @config ||= Config.new(@client)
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
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def start(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("anfs-ui.start", params, &)
        end

        # Unload the service (it starts again at the next login)
        #
        # Method anfs-ui.stop (anfs-ui stop). Grant: write. Package: anfs/ui.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def stop(
          yes: nil,
          &
        )
          params = {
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
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def restart(
          yes: nil,
          &
        )
          params = {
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
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<PluginsResult>] a row each: the fields are PluginsResult's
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
        # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
        #   argument [pattern...])
        # @return [Array<CollectionsResult>] a row each: the fields are CollectionsResult's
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
            call("anfs-ui.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method anfs-ui.config.get (anfs-ui config get). Grant: read. Package: anfs/ui.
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
            call("anfs-ui.config.get", params, &)
          end

          # Set settings in anfs-ui.local.env (NAME=VALUE)
          #
          # Method anfs-ui.config.set (anfs-ui config set). Grant: write. Package: anfs/ui.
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
            call("anfs-ui.config.set", params, &)
          end

          # Take settings out of anfs-ui.local.env
          #
          # Method anfs-ui.config.unset (anfs-ui config unset). Grant: write. Package: anfs/ui.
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
            call("anfs-ui.config.unset", params, &)
          end
        end
      end
    end
  end
end
