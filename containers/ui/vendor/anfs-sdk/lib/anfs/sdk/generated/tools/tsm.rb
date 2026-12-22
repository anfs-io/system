# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0-dev.7) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # tailscale: this host joined to a tailnet, from config
      #
      # The tool tsm (anfs/tailscale). tsm: 6 methods, the groups serve, config.
      class Tsm < ::Anfs::SDK::Tool
        # The tsm serve commands
        def serve
          @serve ||= Serve.new(@client)
        end

        # The tsm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The result of tsm.show: the object with the fields config (String, nil), hostname (String, nil),
        # join (String, nil), join_flags (Array<String>), ownership (String, nil), set (String, nil),
        # set_flags (Array<String>), tags (Array<String>).
        ShowResult = ::Anfs::SDK::Result.define(
          config: nil,
          hostname: nil,
          join: nil,
          join_flags: :array,
          ownership: nil,
          set: nil,
          set_flags: :array,
          tags: :array
        )

        # The result of tsm.info: the object with the fields cache (String, nil), config (String, nil), daemon
        # (String, nil), key_handoff (String, nil), key_handoff_forced (Boolean, nil), operator (String, nil),
        # prereq_ack (String, nil), secrets (String, nil), secrets_config (String, nil), tailscale (String,
        # nil), version (String, nil).
        InfoResult = ::Anfs::SDK::Result.define(
          cache: nil,
          config: nil,
          daemon: nil,
          key_handoff: nil,
          key_handoff_forced: nil,
          operator: nil,
          prereq_ack: nil,
          secrets: nil,
          secrets_config: nil,
          tailscale: nil,
          version: nil
        )

        # Join this host to the tailnet using ~/.config/tailscale/config.yml
        #
        # Method tsm.join (tsm join). Grant: terminal (it needs a person at a terminal: raises NeedsTerminal).
        # Package: anfs/tailscale.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print what would run; touch nothing
        # @param yes [Boolean] Do not ask, the prerequisite acknowledgement included
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
        #   is then {"exit" => 0}
        def join(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("tsm.join", params, &)
        end

        # Reconcile an already-joined node with the config (no re-auth)
        #
        # Method tsm.set (tsm set). Grant: terminal (it needs a person at a terminal: raises NeedsTerminal).
        # Package: anfs/tailscale.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print what would run; touch nothing
        # @param yes [Boolean] Do not ask
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
        #   is then {"exit" => 0}
        def set(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("tsm.set", params, &)
        end

        # Tailnet status for this node; what follows goes on to tailscale status
        #
        # Method tsm.status (tsm status). Grant: read. Package: anfs/tailscale.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param word [String, Numeric, Array<String, Numeric>] (the argument [word...])
        # @param passthrough [Array<String>] Words the command passes on, appended as given
        # @return [String, Hash] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
        #   is then {"exit" => 0}
        def status(
          yes: nil,
          word: nil,
          passthrough: nil,
          &
        )
          params = {
            "yes" => yes,
            "word" => word,
            "passthrough" => passthrough
          }
          call("tsm.status", params, &)
        end

        # Render the flags the config produces, secret masked
        #
        # Method tsm.show (tsm show). Grant: read. Package: anfs/tailscale.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [ShowResult] a frozen Data: the fields are ShowResult's
        # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
        #   is then {"exit" => 0}
        def show(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("tsm.show", params, &)
        end

        # The manual tailnet setup, plus what can be checked from here
        #
        # Method tsm.prereqs (tsm prereqs). Grant: write. Package: anfs/tailscale.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
        #   is then {"exit" => 0}
        def prereqs(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("tsm.prereqs", params, &)
        end

        # Paths, binary, daemon state, credential and key-handoff mode
        #
        # Method tsm.info (tsm info). Grant: write. Package: anfs/tailscale.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [InfoResult] a frozen Data: the fields are InfoResult's
        # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
        #   is then {"exit" => 0}
        def info(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("tsm.info", params, &)
        end

        # tsm serve: 2 methods
        class Serve < ::Anfs::SDK::Tool
          # The result of tsm.serve.list: a row with the fields funnel (Boolean, nil), host (String, nil), kind
          # (String, nil), online (Boolean, nil), path (String, nil), port (Numeric, nil), target (String, nil),
          # url (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            funnel: nil,
            host: nil,
            kind: nil,
            online: nil,
            path: nil,
            port: nil,
            target: nil,
            url: nil
          )

          # Each URL this host serves on the tailnet and the local target it reaches
          #
          # Method tsm.serve.list (tsm serve list; aliases: ls). Grant: read. Package: anfs/tailscale.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param target [String, Array<String>] Only the rows whose target matches: globs (--target=GLOBS)
          # @param funnel [String, Array<String>] Only the rows whose funnel matches: globs (--funnel=GLOBS)
          # @param port [String, Array<String>] Only the rows whose port matches: globs (--port=GLOBS)
          # @param host [String, Array<String>] Only the rows whose host matches: globs (--host=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param online [String, Array<String>] Only the rows whose online matches: globs (--online=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            url: nil,
            target: nil,
            funnel: nil,
            port: nil,
            host: nil,
            path: nil,
            kind: nil,
            online: nil,
            sort: nil,
            columns: nil,
            pattern: nil,
            &
          )
            params = {
              "yes" => yes,
              "url" => url,
              "target" => target,
              "funnel" => funnel,
              "port" => port,
              "host" => host,
              "path" => path,
              "kind" => kind,
              "online" => online,
              "sort" => sort,
              "columns" => columns,
              "pattern" => pattern
            }
            call("tsm.serve.list", params, &)
          end

          # Serve what ~/.config/tailscale/serve.yml declares (tailnet only; adds and changes, never removes)
          #
          # Method tsm.serve.apply (tsm serve apply). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/tailscale.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print what would run; touch nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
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
            call("tsm.serve.apply", params, &)
          end
        end

        # tsm config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of tsm.config.list: a row with the fields file (String, nil), from (String, nil), name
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
          # Method tsm.config.list (tsm config list; aliases: ls). Grant: read. Package: anfs/tailscale.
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
          # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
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
            call("tsm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method tsm.config.get (tsm config get). Grant: write. Package: anfs/tailscale.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric] (required; the argument setting)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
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
            call("tsm.config.get", params, &)
          end

          # Set settings in tsm.local.env (NAME=VALUE)
          #
          # Method tsm.config.set (tsm config set). Grant: write. Package: anfs/tailscale.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param assignment [String, Numeric, Array<String, Numeric>] (required; the argument assignment...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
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
            call("tsm.config.set", params, &)
          end

          # Take settings out of tsm.local.env
          #
          # Method tsm.config.unset (tsm config unset). Grant: write. Package: anfs/tailscale.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param setting [String, Numeric, Array<String, Numeric>] (required; the argument setting...)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block: each line of the run as it comes (stream); the result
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
            call("tsm.config.unset", params, &)
          end
        end
      end
    end
  end
end
