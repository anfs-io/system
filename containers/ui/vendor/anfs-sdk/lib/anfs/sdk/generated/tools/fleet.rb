# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the fleet tool: a fleet's nodes, and this machine's place in its fleet
      #
      # The tool fleet (anfs/fleet). fleet: 4 methods, the groups node, config.
      class Fleet < ::Anfs::SDK::Tool
        # The fleet node commands
        def node
          @node ||= Node.new(@client)
        end

        # The fleet config commands
        def config
          @config ||= Config.new(@client)
        end

        # The result of fleet.show: the object with the fields fleet (String, nil), node (String, nil), nodes
        # (Numeric, nil), origin (String, nil), path (String, nil), source (String, nil).
        ShowResult = ::Anfs::SDK::Result.define(
          fleet: nil,
          node: nil,
          nodes: nil,
          origin: nil,
          path: nil,
          source: nil
        )

        # Join this machine to its organisation's fleet, adopting its machine.yml
        #
        # Write the node's entry, nodes/<node>/node.yml (its host name, OS,
        # architecture and the day it joined), into one of the organisation's
        # sources, move ~/.config/anfs/machine.yml into it as nodes/<node>/machine.yml
        # and link it back. The source: the one that has the node's entry already,
        # else --source, else FLEET_SOURCE, else the organisation's default source
        # (anfs). The organisation must be on this machine (anfs organization add)
        # and the source cloned. A source whose repository is public is said, and
        # asked first (-y). <node> defaults to the short host name. An entry already
        # there wins: a local machine.yml that differs is kept as
        # machine.yml.before-fleet (asked first; -y). A node in two of the
        # organisation's sources is refused. Never pushes (anfs source push).
        #
        # Method fleet.join (fleet join). Grant: write. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param source [String, Numeric] The organisation's source to write the entry into (default:
        #   FLEET_SOURCE, else anfs) (LABEL)
        # @param dry_run [Boolean] Say what would be done
        # @param yes [Boolean] Write into a public repository, and keep a differing machine.yml aside, without
        #   asking
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param organization [String, Numeric] The fleet's organisation, or <organization>/<node> to name
        #   this node (required; the argument organization)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def join(
          organization:,
          source: nil,
          dry_run: nil,
          yes: nil,
          commit: nil,
          no_commit: nil,
          &
        )
          params = {
            "source" => source,
            "dry_run" => dry_run,
            "yes" => yes,
            "commit" => commit,
            "no_commit" => no_commit,
            "organization" => organization
          }
          call("fleet.join", params, &)
        end

        # Take this machine out of its fleet: machine.yml a file again
        #
        # The link ~/.config/anfs/machine.yml becomes a copy of the node's
        # machine.yml (its entry gone: the machine.yml.before-fleet join kept,
        # else no organisations). The node's entry stays in its source: removing
        # it is a change to that repository.
        #
        # Method fleet.leave (fleet leave). Grant: write. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Say what would be done
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def leave(
          dry_run: nil,
          yes: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes
          }
          call("fleet.leave", params, &)
        end

        # A fleet: its organisation, the source of this node's entry, this node
        #
        # Method fleet.show (fleet show). Grant: read. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param organization [String, Numeric] (the argument [organization])
        # @return [ShowResult] a frozen Data: the fields are ShowResult's
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def show(
          yes: nil,
          organization: nil,
          &
        )
          params = {
            "yes" => yes,
            "organization" => organization
          }
          call("fleet.show", params, &)
        end

        # The clone holding this node's entry, for cd "$(fleet path)"
        #
        # Method fleet.path (fleet path). Grant: read. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [String] as the JSON has it (no result declared)
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def path(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          call("fleet.path", params, &)
        end

        # fleet node: 2 methods
        class Node < ::Anfs::SDK::Tool
          # The result of fleet.node.list: a row with the fields arch (String, nil), host (String, nil), joined
          # (String, nil), node (String, nil), os (String, nil), path (String, nil), source (String, nil), this
          # (Boolean, nil).
          ListResult = ::Anfs::SDK::Result.define(
            arch: nil,
            host: nil,
            joined: nil,
            node: nil,
            os: nil,
            path: nil,
            source: nil,
            this: nil
          )

          # The result of fleet.node.show: the object with the fields arch (String, nil), host (String, nil),
          # joined (String, nil), node (String, nil), organizations (Array<String>), os (String, nil), path
          # (String, nil), source (String, nil), this (Boolean, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            arch: nil,
            host: nil,
            joined: nil,
            node: nil,
            organizations: :array,
            os: nil,
            path: nil,
            source: nil,
            this: nil
          )

          # A fleet's nodes: NODE OS ARCH HOST SINCE SOURCE
          #
          # Method fleet.node.list (fleet node list; aliases: ls). Grant: read. Package: anfs/fleet.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param node [String, Array<String>] Only the rows whose node matches: globs (--node=GLOBS)
          # @param os [String, Array<String>] Only the rows whose os matches: globs (--os=GLOBS)
          # @param arch [String, Array<String>] Only the rows whose arch matches: globs (--arch=GLOBS)
          # @param host [String, Array<String>] Only the rows whose host matches: globs (--host=GLOBS)
          # @param joined [String, Array<String>] Only the rows whose joined matches: globs (--joined=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param this [String, Array<String>] Only the rows whose this matches: globs (--this=GLOBS)
          # @param path [String, Array<String>] Only the rows whose path matches: globs (--path=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param organization [String, Numeric] (the argument [organization])
          # @return [Array<ListResult>] a row each: the fields are ListResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            yes: nil,
            node: nil,
            os: nil,
            arch: nil,
            host: nil,
            joined: nil,
            source: nil,
            this: nil,
            path: nil,
            sort: nil,
            columns: nil,
            organization: nil,
            &
          )
            params = {
              "yes" => yes,
              "node" => node,
              "os" => os,
              "arch" => arch,
              "host" => host,
              "joined" => joined,
              "source" => source,
              "this" => this,
              "path" => path,
              "sort" => sort,
              "columns" => columns,
              "organization" => organization
            }
            call("fleet.node.list", params, &)
          end

          # One node's entry: its facts and its organisations
          #
          # Method fleet.node.show (fleet node show). Grant: read. Package: anfs/fleet.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param node [String, Numeric] (the argument [node])
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            node: nil,
            &
          )
            params = {
              "yes" => yes,
              "node" => node
            }
            call("fleet.node.show", params, &)
          end
        end

        # fleet config: 4 methods
        class Config < ::Anfs::SDK::Tool
          # The result of fleet.config.list: a row with the fields file (String, nil), from (String, nil), name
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
          # Method fleet.config.list (fleet config list; aliases: ls). Grant: read. Package: anfs/fleet.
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
            call("fleet.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method fleet.config.get (fleet config get). Grant: read. Package: anfs/fleet.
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
            call("fleet.config.get", params, &)
          end

          # Set settings in fleet.local.env (NAME=VALUE)
          #
          # Method fleet.config.set (fleet config set). Grant: write. Package: anfs/fleet.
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
            call("fleet.config.set", params, &)
          end

          # Take settings out of fleet.local.env
          #
          # Method fleet.config.unset (fleet config unset). Grant: write. Package: anfs/fleet.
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
            call("fleet.config.unset", params, &)
          end
        end
      end
    end
  end
end
