# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # the fleet tool: a fleet's nodes, and this machine's place in its fleet
      #
      # The tool fleet (anfs/fleet). fleet: 7 methods, the groups node, config, git.
      class Fleet < ::Anfs::SDK::Tool
        # The fleet node commands
        def node
          @node ||= Node.new(@client)
        end

        # The fleet config commands
        def config
          @config ||= Config.new(@client)
        end

        # The fleet git commands
        def git
          @git ||= Git.new(@client)
        end

        # The result of fleet.show: the object with the fields fleet (String, nil), hub (String, nil), node
        # (String, nil), nodes (Numeric, nil), origin (String, nil), path (String, nil), source (String, nil),
        # tailnet (String, nil).
        ShowResult = ::Anfs::SDK::Result.define(
          fleet: nil,
          hub: nil,
          node: nil,
          nodes: nil,
          origin: nil,
          path: nil,
          source: nil,
          tailnet: nil
        )

        # Start an organisation's fleet, this machine its first member
        #
        # A fleet of one: fleet/fleet.yml, its hub this node, in the repository
        # that will hold it, and this machine joined as fleet join joins it. The
        # repository: --repository, else wsm's (repo find fleet --write), else
        # the organisation's only one that holds instances (its space installed
        # when not here); none: --url makes one through wsm in --space, its
        # remote yours to make (private). Refused (73) when the organisation has
        # a fleet: fleet join it. Never pushes.
        #
        # Method fleet.create (fleet create; aliases: new). Grant: write. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param repository [String, Numeric] A repository (or space) that holds instances, for it (ID)
        # @param url [String, Numeric] A new repository's remote, when none holds instances (URL)
        # @param space [String, Numeric] --url's space (default: <organization>/operations) (SPACE)
        # @param dry_run [Boolean] Say what would be done
        # @param yes [Boolean] Write into a public repository, and keep a differing machine.yml aside, without
        #   asking
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param organization [String, Numeric] The organisation, or <organization>/<node> (required; the
        #   argument organization; organization)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def create(
          organization:,
          repository: nil,
          url: nil,
          space: nil,
          dry_run: nil,
          yes: nil,
          commit: nil,
          no_commit: nil,
          &
        )
          params = {
            "repository" => repository,
            "url" => url,
            "space" => space,
            "dry_run" => dry_run,
            "yes" => yes,
            "commit" => commit,
            "no_commit" => no_commit,
            "organization" => organization
          }
          _call("fleet.create", params, &)
        end

        # Join this machine to its organisation's fleet, adopting its machine.yml
        #
        # Write the node's entry, fleet/nodes/<node>/node.yml (its host name, OS,
        # architecture and the day it joined), into the fleet's repository, move
        # ~/.config/anfs/machine.yml into it as fleet/nodes/<node>/machine.yml and
        # link it back. The repository: the one that has the node's entry already,
        # else --repository, else the one wsm finds (wsm repo find fleet --write:
        # the nearest of the organisation's repositories holding instances that has
        # fleet/, else its only one). The first join names it: --repository, a
        # repository of the organisation with instances: true in its space.yml (wsm
        # repo list --instances), or a space with one, installed on this machine
        # (wsm install). A repository that is public is said, and asked
        # first (-y). <node> defaults to this host's name on the bus (ANFS_HOST,
        # else the short host name). An entry already there wins: a local
        # machine.yml that differs is kept as machine.yml.before-fleet (asked
        # first; -y). A node in two repositories is refused. Then this host's
        # key and its reading of the organisation's secrets (anfs secret setup,
        # reader add); the bus to another node's hub: --invite (dvm join).
        # Joined already: those only. Never pushes.
        #
        # Method fleet.join (fleet join). Grant: write. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param repository [String, Numeric] The repository (or a space with one) that holds instances to
        #   write the entry into (default: wsm repo find fleet --write) (ID)
        # @param invite [String, Numeric] The hub's invitation to its bus (its dvm invite) (CODE)
        # @param dry_run [Boolean] Say what would be done
        # @param yes [Boolean] Write into a public repository, and keep a differing machine.yml aside, without
        #   asking
        # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
        # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
        # @param organization [String, Numeric] The fleet's organisation, or <organization>/<node> to name
        #   this node (required; the argument organization; organization)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def join(
          organization:,
          repository: nil,
          invite: nil,
          dry_run: nil,
          yes: nil,
          commit: nil,
          no_commit: nil,
          &
        )
          params = {
            "repository" => repository,
            "invite" => invite,
            "dry_run" => dry_run,
            "yes" => yes,
            "commit" => commit,
            "no_commit" => no_commit,
            "organization" => organization
          }
          _call("fleet.join", params, &)
        end

        # Take this machine out of its fleet: machine.yml a file again
        #
        # The link ~/.config/anfs/machine.yml becomes a copy of the node's
        # machine.yml (its entry gone: the machine.yml.before-fleet join kept,
        # else no organisations). The node's entry stays in the fleet's
        # repository: removing it is a change to that repository.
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
          _call("fleet.leave", params, &)
        end

        # A fleet: its organisation, repository, tailnet and hub, this node
        #
        # Method fleet.show (fleet show). Grant: read. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param organization [String, Numeric] (the argument [organization]; organization)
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
          _call("fleet.show", params, &)
        end

        # The clone of the fleet's repository holding this node's entry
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
          _call("fleet.path", params, &)
        end

        # Go to the clone holding this node's entry
        #
        # Method fleet.cd (fleet cd). Grant: terminal (it needs a person at a terminal: raises NeedsTerminal).
        # Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def cd(
          yes: nil,
          &
        )
          params = {
            "yes" => yes
          }
          _call("fleet.cd", params, &)
        end

        # Bring the fleet's repository up to its upstream
        #
        # Fetch the fleet's repositories (each of the organisation's repositories
        # that hold instances and have fleet/) and bring each up to its upstream,
        # never dropping a commit: fast-forwarded, or commits of this machine's
        # rebased onto it when that applies cleanly, else left as they are and
        # named. One with uncommitted changes is refused. wsm clones a space's
        # repositories and never pulls them; this does, for the fleet's.
        #
        # Method fleet.pull (fleet pull). Grant: write. Package: anfs/fleet.
        # Experimental: it may change or go in any release.
        #
        # @param dry_run [Boolean] Print the plan: each repository and where it stands; fetch nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param organization [String, Numeric] (the argument [organization]; organization)
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def pull(
          dry_run: nil,
          yes: nil,
          organization: nil,
          &
        )
          params = {
            "dry_run" => dry_run,
            "yes" => yes,
            "organization" => organization
          }
          _call("fleet.pull", params, &)
        end

        # fleet node: 3 methods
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

          # The result of fleet.node.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # A fleet's nodes: NODE OS ARCH HOST SINCE REPOSITORY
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
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param organization [String, Numeric] (the argument [organization]; organization)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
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
            limit: nil,
            after: nil,
            offset: nil,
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
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "organization" => organization
            }
            _call("fleet.node.list", params, &)
          end

          # One node's entry: its facts and its organisations
          #
          # Method fleet.node.show (fleet node show). Grant: read. Package: anfs/fleet.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param node [String, Numeric] (the argument [node]; node)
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
            _call("fleet.node.show", params, &)
          end

          # A fleet's entries and its fleet.yml against their rules
          #
          # Each organisation named, or this machine's fleet (none joined: every
          # organisation on this machine whose repositories hold fleet/).
          # Each node's node.yml and machine.yml (a map, its facts, one entry a
          # node), and fleet.yml (tailnet, hub, defaults, rules; none is no error).
          # Static: no network, secrets or running services.
          #
          # Method fleet.node.validate (fleet node validate). Grant: read. Package: anfs/fleet.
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
          # @param organization [String, Numeric, Array<String, Numeric>] (the argument [organization...];
          #   organization)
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
            organization: nil,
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
              "organization" => organization
            }
            _call("fleet.node.validate", params, &)
          end
        end

        # fleet config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of fleet.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of fleet.config.validate: a row with the fields detail (String, nil), field (String,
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
            _call("fleet.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method fleet.config.show (fleet config show). Grant: read. Package: anfs/fleet.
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
            _call("fleet.config.show", params, &)
          end

          # Set settings in fleet.local.env (NAME=VALUE)
          #
          # Method fleet.config.update (fleet config update; aliases: set). Grant: write. Package: anfs/fleet.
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
            _call("fleet.config.update", params, &)
          end

          # Take settings out of fleet.local.env
          #
          # Method fleet.config.remove (fleet config remove; aliases: rm). Grant: write. Package: anfs/fleet.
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
            _call("fleet.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method fleet.config.validate (fleet config validate). Grant: read. Package: anfs/fleet.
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
            _call("fleet.config.validate", params, &)
          end
        end

        # fleet git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The fleet git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of fleet.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of fleet.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method fleet.git.diff (fleet git diff). Grant: read. Package: anfs/fleet.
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
            _call("fleet.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method fleet.git.status (fleet git status). Grant: read. Package: anfs/fleet.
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
            _call("fleet.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method fleet.git.check (fleet git check). Grant: read. Package: anfs/fleet.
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
            _call("fleet.git.check", params, &)
          end

          # fleet git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of fleet.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of fleet.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method fleet.git.history.list (fleet git history list; aliases: ls). Grant: read. Package:
            # anfs/fleet.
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
              _call("fleet.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method fleet.git.history.show (fleet git history show). Grant: read. Package: anfs/fleet.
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
              _call("fleet.git.history.show", params, &)
            end
          end
        end
      end
    end
  end
end
