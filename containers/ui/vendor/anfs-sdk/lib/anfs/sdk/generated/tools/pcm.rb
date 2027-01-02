# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # containers: podman compose services, with their config and dependencies
      #
      # The tool pcm (anfs/pcm). pcm: 1 method, the groups container, snapshot, machine, config, git,
      # installation.
      class Pcm < ::Anfs::SDK::Tool
        # The pcm container commands
        def container
          @container ||= Container.new(@client)
        end

        # The pcm snapshot commands
        def snapshot
          @snapshot ||= Snapshot.new(@client)
        end

        # The pcm machine commands
        def machine
          @machine ||= Machine.new(@client)
        end

        # The pcm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The pcm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The pcm installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # Write a starter compose.yml here: one service, where pcm's keys go commented
        #
        # Write a starter compose.yml here (or -f FILE before the command): one
        # service, where pcm's keys go (a container.yml beside it) commented. Any
        # Compose file is a pcm project:
        # pcm help projects
        #
        # Method pcm.init (pcm init). Grant: write. Package: anfs/pcm.
        # Experimental: it may change or go in any release.
        #
        # @param name [String, Numeric] The compose service's name (default: the image's) (NAME)
        # @param dry_run [Boolean] Print the file it would write; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param image [String, Numeric] (the argument [image])
        # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
        # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
        #   is then {"exit" => 0}
        def init(
          name: nil,
          dry_run: nil,
          yes: nil,
          image: nil,
          &
        )
          params = {
            "name" => name,
            "dry_run" => dry_run,
            "yes" => yes,
            "image" => image
          }
          _call("pcm.init", params, &)
        end

        # pcm container: 19 methods
        class Container < ::Anfs::SDK::Tool
          # The result of pcm.container.list: a row with the fields container (String, nil), description
          # (String, nil), from (String, nil), license (String, nil), memory (String, nil), status (String,
          # nil), tags (Array<String>), toolkit (String, nil), upstream (String, nil), url (String, nil),
          # version (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            container: nil,
            description: nil,
            from: nil,
            license: nil,
            memory: nil,
            status: nil,
            tags: :array,
            toolkit: nil,
            upstream: nil,
            url: nil,
            version: nil
          )

          # The result of pcm.container.show: the object with the fields also_in (Array<String>), bind (Hash),
          # container (String, nil), container_mounts (Array<Hash>), containers (Array<Hash>), data (String,
          # nil), data_size (String, nil), declared (Array<Hash>), depends_on (Array<Hash>), description
          # (String, nil), env (Array<String>), from (String, nil), images (Array<Hash>), ingress (Hash),
          # license (String, nil), memory (String, nil), mounts (Array<Hash>), oneoffs (Array<String>), packages
          # (Array<String>), path (String, nil), plugins (Array<Hash>), privileges (Array<Hash>), provides
          # (String, nil), running_from (String, nil), secrets (Array<String>), settings (String, nil),
          # shadowed_by (String, nil), snapshots (Array<Hash>), state_env (String, nil), status (String, nil),
          # tags (Array<String>), toolkit (String, nil), upstream (String, nil), url (String, nil), used_by
          # (Array<Hash>), version (String, nil).
          #
          # ShowResult::ContainerMountsItem: container (String, nil), destination (String, nil), read_only
          # (Boolean, nil), source (String, nil).
          #
          # ShowResult::ContainersItem: name (String, nil), ports (String, nil), status (String, nil).
          #
          # ShowResult::DeclaredItem: kind (String, nil), service (String, nil), value (String, nil).
          #
          # ShowResult::DependsOnItem: container (String, nil), state (String, nil).
          #
          # ShowResult::ImagesItem: image (String, nil), service (String, nil).
          #
          # ShowResult::Ingress: hosts (Array<String>), port (String, nil), proxy (String, nil), service
          # (String, nil).
          #
          # ShowResult::MountsItem: read_only (Boolean, nil), service (String, nil), set (String, nil), target
          # (String, nil).
          #
          # ShowResult::PluginsItem: dir (String, nil), package (String, nil).
          #
          # ShowResult::PrivilegesItem: name (String, nil), reason (String, nil).
          #
          # ShowResult::SnapshotsItem: active (Boolean, nil), name (String, nil).
          #
          # ShowResult::UsedByItem: container (String, nil), state (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            also_in: :array,
            bind: nil,
            container: nil,
            container_mounts: ::Anfs::SDK::Result.many(
              container: nil,
              destination: nil,
              read_only: nil,
              source: nil
            ),
            containers: ::Anfs::SDK::Result.many(
              name: nil,
              ports: nil,
              status: nil
            ),
            data: nil,
            data_size: nil,
            declared: ::Anfs::SDK::Result.many(
              kind: nil,
              service: nil,
              value: nil
            ),
            depends_on: ::Anfs::SDK::Result.many(
              container: nil,
              state: nil
            ),
            description: nil,
            env: :array,
            from: nil,
            images: ::Anfs::SDK::Result.many(
              image: nil,
              service: nil
            ),
            ingress: ::Anfs::SDK::Result.one(
              hosts: :array,
              port: nil,
              proxy: nil,
              service: nil
            ),
            license: nil,
            memory: nil,
            mounts: ::Anfs::SDK::Result.many(
              read_only: nil,
              service: nil,
              set: nil,
              target: nil
            ),
            oneoffs: :array,
            packages: :array,
            path: nil,
            plugins: ::Anfs::SDK::Result.many(
              dir: nil,
              package: nil
            ),
            privileges: ::Anfs::SDK::Result.many(
              name: nil,
              reason: nil
            ),
            provides: nil,
            running_from: nil,
            secrets: :array,
            settings: nil,
            shadowed_by: nil,
            snapshots: ::Anfs::SDK::Result.many(
              active: nil,
              name: nil
            ),
            state_env: nil,
            status: nil,
            tags: :array,
            toolkit: nil,
            upstream: nil,
            url: nil,
            used_by: ::Anfs::SDK::Result.many(
              container: nil,
              state: nil
            ),
            version: nil
          )

          # The result of pcm.container.ps: a row with the fields container (String, nil), from (String, nil),
          # image (String, nil), name (String, nil), oneoff (String, nil), ports (Array<String>), service
          # (String, nil), status (String, nil).
          PsResult = ::Anfs::SDK::Result.define(
            container: nil,
            from: nil,
            image: nil,
            name: nil,
            oneoff: nil,
            ports: :array,
            service: nil,
            status: nil
          )

          # The result of pcm.container.upgrade: a row with the fields blocked_by (Array<String>), cycle
          # (String, nil), dependents (Array<String>), eol (String, nil), image (String, nil), latest (String,
          # nil), next (String, nil), pinned (String, nil), product (String, nil), service (String, nil), source
          # (String, nil), source_behind (Boolean, nil), status (String, nil), support (String, nil), target
          # (String, nil), variable (String, nil).
          UpgradeResult = ::Anfs::SDK::Result.define(
            blocked_by: :array,
            cycle: nil,
            dependents: :array,
            eol: nil,
            image: nil,
            latest: nil,
            next: nil,
            pinned: nil,
            product: nil,
            service: nil,
            source: nil,
            source_behind: nil,
            status: nil,
            support: nil,
            target: nil,
            variable: nil
          )

          # The result of pcm.container.validate: a row with the fields detail (String, nil), field (String,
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

          # Every service defined, and its state
          #
          # Every resource and its state: CONTAINER STATUS VERSION. STATUS is
          # running, stopped (its containers exist), shadowed (a higher-priority source
          # defines the name), explicit (only an explicit source defines it: pcm up
          # <source>/<name>), undefined (the host has its data or containers, no source
          # defines it), or none (never started). FROM (source/<org> or local)
          # is --columns or --json only: CONTAINER says it. In a project (a
          # compose.yml here or above, or -f) only its services, <project>/<service>;
          # -a, the catalog too. Inside an organisation's folder with ANFS_SCOPE=directory,
          # only its sources' containers; -a, every one's. What runs is pcm ps
          #
          # Method pcm.container.list (pcm list; aliases: ls). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] The catalog too, in a project; every organisation's
          # @param tag [String, Numeric] Only those with one of its tags (a comma list: any of), its
          #   container.yml's tags: (TAG)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Array<String>] Only the rows whose container matches: globs
          #   (--container=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param version [String, Array<String>] Only the rows whose version matches: globs (--version=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param description [String, Array<String>] Only the rows whose description matches: globs
          #   (--description=GLOBS)
          # @param upstream [String, Array<String>] Only the rows whose upstream matches: globs
          #   (--upstream=GLOBS)
          # @param license [String, Array<String>] Only the rows whose license matches: globs (--license=GLOBS)
          # @param url [String, Array<String>] Only the rows whose url matches: globs (--url=GLOBS)
          # @param memory [String, Array<String>] Only the rows whose memory matches: globs (--memory=GLOBS)
          # @param toolkit [String, Array<String>] Only the rows whose toolkit matches: globs (--toolkit=GLOBS)
          # @param tags [String, Array<String>] Only the rows whose tags matches: globs (--tags=GLOBS)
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
            all: nil,
            tag: nil,
            yes: nil,
            container: nil,
            status: nil,
            version: nil,
            from: nil,
            description: nil,
            upstream: nil,
            license: nil,
            url: nil,
            memory: nil,
            toolkit: nil,
            tags: nil,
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
              "tag" => tag,
              "yes" => yes,
              "container" => container,
              "status" => status,
              "version" => version,
              "from" => from,
              "description" => description,
              "upstream" => upstream,
              "license" => license,
              "url" => url,
              "memory" => memory,
              "toolkit" => toolkit,
              "tags" => tags,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("pcm.container.list", params, &)
          end

          # A service: resource, images, data, containers, ports
          #
          # Resource (container.yml), images, env names, dependencies, data,
          # containers, ports and mounts (declared ones when nothing is created)
          #
          # Method pcm.container.show (pcm show). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            container:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "container" => container
            }
            _call("pcm.container.show", params, &)
          end

          # Print a container's directory; none: the containers' directory
          #
          # Method pcm.container.path (pcm path). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (the argument [container]; container)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            container: nil,
            &
          )
            params = {
              "yes" => yes,
              "container" => container
            }
            _call("pcm.container.path", params, &)
          end

          # Go to a container's directory; none: the containers' directory
          #
          # Method pcm.container.cd (pcm cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (the argument [container]; container)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            container: nil,
            &
          )
            params = {
              "yes" => yes,
              "container" => container
            }
            _call("pcm.container.cd", params, &)
          end

          # Validate and start services
          #
          # Validate (pcm validate) and start services; <org>/ is every
          # service that organisation defines (`anfs source install` uses this).
          # -n prints up's plan for them and changes nothing; a whole source/ asks
          # after it
          #
          # Method pcm.container.install (pcm install). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print up's plan for them (ppm's for their packages too); change nothing
          # @param yes [Boolean] Do not ask before installing a whole source/
          # @param organization [String, Numeric] Whose container a local one is (default: ANFS_SPACE's, else
          #   your own) (organization)
          # @param container_spec [String, Numeric, Array<String, Numeric>] (required; the argument
          #   container-spec...; container-spec)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            container_spec:,
            dry_run: nil,
            yes: nil,
            organization: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "organization" => organization,
              "container_spec" => container_spec
            }
            _call("pcm.container.install", params, &)
          end

          # Start services
          #
          # Start services (detached) and what they depend on: a line for each, and
          # next: what to run. In a project, none named is the project; a name of its
          # file's is that compose service. What podman compose, varlock and the hooks
          # print goes to the run's log; -v shows it. -n prints the plan (the podman
          # machine, packages, networks, directories, edges, each service started and
          # each bind hook) and changes nothing. --service starts only those compose
          # services of the one named (and what they depend on). A compose service
          # its container.yml marks optional is started when it can: its failure is said,
          # not the service's. Other options go on to podman compose
          #
          # Method pcm.container.up (pcm up). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: what starts, is made or bound, and why; change nothing
          # @param service [String, Numeric, Array<String, Numeric>] Only that compose service of the one named
          #   (once each) (NAME; repeatable)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric, Array<String, Numeric>] (the argument [container...]; container)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            dry_run: nil,
            service: nil,
            yes: nil,
            container: nil,
            passthrough: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "service" => service && Array(service),
              "yes" => yes,
              "container" => container,
              "passthrough" => passthrough
            }
            _call("pcm.container.up", params, &)
          end

          # Build services' images
          #
          # Build the images of services whose compose.yml has build: (podman compose
          # build), with pcm's env and override as up gives them; nothing is started. In
          # a project, none named is the project; a name of its file's is that compose
          # service. up and run build an image only when it is not there: build is how a
          # changed Containerfile reaches them. What podman compose prints goes to the
          # run's log; -v shows it. -n prints each image it would build and changes
          # nothing. Other options go on to podman compose build
          #
          # Method pcm.container.build (pcm build). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the images it would build; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric, Array<String, Numeric>] (the argument [container...]; container)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def build(
            dry_run: nil,
            yes: nil,
            container: nil,
            passthrough: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "passthrough" => passthrough
            }
            _call("pcm.container.build", params, &)
          end

          # Stop services
          #
          # Stop services; refuses if running services depend on them; in a
          # project, none named is the project. -n prints what stops (dependents
          # first) and changes nothing; other options go on to podman compose
          #
          # Method pcm.container.down (pcm down). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Stop the dependents first
          # @param dry_run [Boolean] Print what stops and what it leaves; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric, Array<String, Numeric>] (the argument [container...]; container)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            force: nil,
            dry_run: nil,
            yes: nil,
            container: nil,
            passthrough: nil,
            &
          )
            params = {
              "force" => force,
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "passthrough" => passthrough
            }
            _call("pcm.container.down", params, &)
          end

          # Down, then delete everything pcm created for it
          #
          # Down, then delete everything pcm created for it: containers,
          # networks, built images, its data (its organisation's containers/<name>/);
          # runs dependencies' unbind hooks; lets go of the packages its
          # container.yml depends: on (each removed once nobody else asks for it).
          # The resource is kept. The plan comes first; -n prints only it, with
          # ppm's plan for the packages it lets go of (ppm remove -n).
          #
          # Method pcm.container.remove (pcm remove; aliases: rm). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting
          # @param force [Boolean] Stop running dependents
          # @param dry_run [Boolean] Print the plan, ppm's for its packages too; change nothing
          # @param container [String, Numeric, Array<String, Numeric>] (required; the argument container...;
          #   container)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            container:,
            yes: nil,
            force: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "force" => force,
              "dry_run" => dry_run,
              "container" => container
            }
            _call("pcm.container.remove", params, &)
          end

          # Run a service's bind hook for a host-run consumer
          #
          # Run the service's bind hook for a consumer that is not a pcm
          # resource (a host-run app), as up runs it for a dependent: starts the service
          # if it is not running, waits for it to be healthy; settings are key=value args.
          # Prints the hook's KEY=VALUE lines (secrets: never logged); --json, an object.
          # -n prints the plan (up's, when it is not running) and runs no hook
          #
          # Method pcm.container.bind (pcm bind). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param as [String, Numeric] ANFS_PCM_DEPENDENT, who it is for (default: external) (NAME)
          # @param dry_run [Boolean] Print the plan: its start, if needed, and the hook; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @param setting [String, Numeric, Array<String, Numeric>] (the argument [setting...]; setting)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def bind(
            container:,
            as: nil,
            dry_run: nil,
            yes: nil,
            setting: nil,
            &
          )
            params = {
              "as" => as,
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "setting" => setting
            }
            _call("pcm.container.bind", params, &)
          end

          # Run a service's unbind hook for that consumer
          #
          # Run the service's unbind hook for that consumer, with the
          # same settings; a service that is not running is not started (what
          # it bound is left in place, exit 1). -n prints the hook it would run
          #
          # Method pcm.container.unbind (pcm unbind). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param as [String, Numeric] ANFS_PCM_DEPENDENT, who it was for (default: external) (NAME)
          # @param dry_run [Boolean] Print the hook it would run; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @param setting [String, Numeric, Array<String, Numeric>] (the argument [setting...]; setting)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def unbind(
            container:,
            as: nil,
            dry_run: nil,
            yes: nil,
            setting: nil,
            &
          )
            params = {
              "as" => as,
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "setting" => setting
            }
            _call("pcm.container.unbind", params, &)
          end

          # Running containers: CONTAINER STATUS SERVICE IMAGE PORTS FROM
          #
          # Running containers, a row each: CONTAINER (the service's) STATUS (podman's)
          # SERVICE (the compose service; a one-off's own name, which logs -s takes)
          # IMAGE PORTS FROM (as pcm list's). A project's are <project>/<service>; in a
          # project only its own, -a every one. Every resource, running or not, is
          # pcm list; podman's own view is podman ps --filter label=io.pcm.id
          #
          # Method pcm.container.ps (pcm ps). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every container, in a project too
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param service [String, Array<String>] Only the rows whose service matches: globs (--service=GLOBS)
          # @param image [String, Array<String>] Only the rows whose image matches: globs (--image=GLOBS)
          # @param ports [String, Array<String>] Only the rows whose ports matches: globs (--ports=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
          # @param container [String, Array<String>] Only the rows whose container matches: globs
          #   (--container=GLOBS)
          # @param oneoff [String, Array<String>] Only the rows whose oneoff matches: globs (--oneoff=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param pattern [String, Numeric, Array<String, Numeric>] Shell globs against the first column (the
          #   argument [pattern...])
          # @return [Array<PsResult>, Anfs::SDK::Page] a row each: the fields are PsResult's; given limit, after
          # or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def ps(
            all: nil,
            yes: nil,
            name: nil,
            status: nil,
            service: nil,
            image: nil,
            ports: nil,
            from: nil,
            container: nil,
            oneoff: nil,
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
              "yes" => yes,
              "name" => name,
              "status" => status,
              "service" => service,
              "image" => image,
              "ports" => ports,
              "from" => from,
              "container" => container,
              "oneoff" => oneoff,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("pcm.container.ps", params, &)
          end

          # Run a command in a running service's container
          #
          # Run a command in a running service's container: <service> -- <cmd>...
          #
          # Method pcm.container.exec (pcm exec). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param user [String, Numeric] As that user (USER)
          # @param service [String, Numeric] In that compose service (NAME)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @param cmd [String, Numeric, Array<String, Numeric>] (required; the argument cmd...)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def exec(
            container:,
            cmd:,
            user: nil,
            service: nil,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "user" => user,
              "service" => service,
              "yes" => yes,
              "container" => container,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("pcm.container.exec", params, &)
          end

          # A service's logs
          #
          # A service's logs (podman compose logs): every compose service's
          # containers, or -s NAME's; one-offs only when -s names one (pcm ps). Other
          # options, or any after --, go on to compose logs
          #
          # Method pcm.container.logs (pcm logs). Grant: read, write with follow. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep following
          # @param tail [String, Numeric] The last N lines of each (N)
          # @param since [String, Numeric] From then on (a timestamp, or 10m) (TIME)
          # @param service [String, Numeric] Of that compose service, or that one-off (NAME)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            container:,
            follow: nil,
            tail: nil,
            since: nil,
            service: nil,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "follow" => follow,
              "tail" => tail,
              "since" => since,
              "service" => service,
              "yes" => yes,
              "container" => container,
              "passthrough" => passthrough
            }
            _call("pcm.container.logs", params, &)
          end

          # A one-off container of a service
          #
          # A one-off container of a service (compose run): its image, env,
          # network, mounts and labels; removed on exit. No command runs what the service
          # runs. Starts what it requires (its depends_on, compose depends_on) as up
          # does. --setting NAME=VALUE sets one of its .env.schema's variables for this
          # run alone (a secret or one pcm sets is refused): through the toolkit API the
          # caller's environment never reaches the run, its settings are this param.
          # For a stock image, plain podman run --rm <image> is the tool
          #
          # Method pcm.container.run (pcm run). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param keep [Boolean] Keep the container when it exits
          # @param user [String, Numeric] As that user (USER)
          # @param setting [String, Numeric, Array<String, Numeric>] A variable its .env.schema declares, for
          #   this run (once each) (NAME=VALUE; repeatable)
          # @param service [String, Numeric] Of that compose service (needed when there are several) (NAME)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @param cmd [String, Numeric, Array<String, Numeric>] (the argument [cmd...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            container:,
            keep: nil,
            user: nil,
            setting: nil,
            service: nil,
            yes: nil,
            cmd: nil,
            passthrough: nil,
            &
          )
            params = {
              "keep" => keep,
              "user" => user,
              "setting" => setting && Array(setting),
              "service" => service,
              "yes" => yes,
              "container" => container,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("pcm.container.run", params, &)
          end

          # A login shell in a running service's container
          #
          # A login shell in a running service's container, the user's own;
          # with -- <cmd>... it is exec
          #
          # Method pcm.container.shell (pcm shell). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param user [String, Numeric] As that user (USER)
          # @param service [String, Numeric] In that compose service (NAME)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Numeric] (required; the argument container; container)
          # @param cmd [String, Numeric, Array<String, Numeric>] (the argument [cmd...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def shell(
            container:,
            user: nil,
            service: nil,
            yes: nil,
            cmd: nil,
            passthrough: nil,
            &
          )
            params = {
              "user" => user,
              "service" => service,
              "yes" => yes,
              "container" => container,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("pcm.container.shell", params, &)
          end

          # Recreate the service from a snapshot or its resource
          #
          # Recreate the service from a snapshot, or from its resource
          # with fresh data; replaces its data. -n prints the plan (its stop, the data
          # replaced, up's plan) and changes nothing; without -y the same plan comes
          # before the question
          #
          # Method pcm.container.reset (pcm reset). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: its stop, the data replaced, up's plan; change nothing
          # @param yes [Boolean] Do not ask before replacing its data
          # @param container [String, Numeric] (required; the argument container; container)
          # @param snapshot [String, Numeric] (the argument [snapshot]; snapshot)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reset(
            container:,
            dry_run: nil,
            yes: nil,
            snapshot: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "snapshot" => snapshot
            }
            _call("pcm.container.reset", params, &)
          end

          # Upgrade a container's image, carrying its data over
          #
          # Upgrade a container to a newer image tag: the newest its dependents'
          # container.yml requires: allows (--to: that one). Pulls it, stops the
          # service, backs up its volume ($ANFS_PCM_DATA_HOME/upgrades/<name>/), pins the
          # tag in its local.env, runs its upgrade hook (the data migration; a new
          # major needs one), starts it and waits healthy; on a failure, restores the
          # backup and the old pin. Refused while a dependent runs. One container.
          # -n changes nothing: a row per image tag of each named (none: every one),
          # from its registry: STATUS current, minor, major, blocked or unknown;
          # SUPPORT its release line's at endoflife.date (supported, ended, unknown),
          # kept in $ANFS_PCM_STATE_HOME/outdated.json for pcm validate; with one
          # container, its upgrade_check's steps too
          #
          # Method pcm.container.upgrade (pcm upgrade). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each image tag's row (and one container's steps); change
          #   nothing
          # @param yes [Boolean] Do not ask before stopping and upgrading it
          # @param to [String, Numeric] This tag, not the newest allowed (TAG)
          # @param from [String, Numeric] The old data is DIR, moved aside (the volume does not hold it); with
          #   --from-tag (DIR)
          # @param from_tag [String, Numeric] The version that left --from's data (17-alpine) (TAG)
          # @param service [String, Array<String>] Only the rows whose service matches: globs (--service=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param support [String, Array<String>] Only the rows whose support matches: globs (--support=GLOBS)
          # @param pinned [String, Array<String>] Only the rows whose pinned matches: globs (--pinned=GLOBS)
          # @param target [String, Array<String>] Only the rows whose target matches: globs (--target=GLOBS)
          # @param next [String, Array<String>] Only the rows whose next matches: globs (--next=GLOBS)
          # @param source [String, Array<String>] Only the rows whose source matches: globs (--source=GLOBS)
          # @param source_behind [String, Array<String>] Only the rows whose source_behind matches: globs
          #   (--source_behind=GLOBS)
          # @param variable [String, Array<String>] Only the rows whose variable matches: globs
          #   (--variable=GLOBS)
          # @param image [String, Array<String>] Only the rows whose image matches: globs (--image=GLOBS)
          # @param latest [String, Array<String>] Only the rows whose latest matches: globs (--latest=GLOBS)
          # @param dependents [String, Array<String>] Only the rows whose dependents matches: globs
          #   (--dependents=GLOBS)
          # @param blocked_by [String, Array<String>] Only the rows whose blocked_by matches: globs
          #   (--blocked_by=GLOBS)
          # @param product [String, Array<String>] Only the rows whose product matches: globs (--product=GLOBS)
          # @param cycle [String, Array<String>] Only the rows whose cycle matches: globs (--cycle=GLOBS)
          # @param eol [String, Array<String>] Only the rows whose eol matches: globs (--eol=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param container [String, Numeric, Array<String, Numeric>] (the argument [container...]; container)
          # @return [Array<UpgradeResult>, Anfs::SDK::Page] a row each: the fields are UpgradeResult's; given
          # limit, after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def upgrade(
            dry_run: nil,
            yes: nil,
            to: nil,
            from: nil,
            from_tag: nil,
            service: nil,
            status: nil,
            support: nil,
            pinned: nil,
            target: nil,
            next: nil,
            source: nil,
            source_behind: nil,
            variable: nil,
            image: nil,
            latest: nil,
            dependents: nil,
            blocked_by: nil,
            product: nil,
            cycle: nil,
            eol: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            container: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "to" => to,
              "from" => from,
              "from_tag" => from_tag,
              "service" => service,
              "status" => status,
              "support" => support,
              "pinned" => pinned,
              "target" => target,
              "next" => binding.local_variable_get(:next),
              "source" => source,
              "source_behind" => source_behind,
              "variable" => variable,
              "image" => image,
              "latest" => latest,
              "dependents" => dependents,
              "blocked_by" => blocked_by,
              "product" => product,
              "cycle" => cycle,
              "eol" => eol,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "container" => container
            }
            _call("pcm.container.upgrade", params, &)
          end

          # Containers against pcm's rules: the definition alone; up runs it first
          #
          # Each container named (a name, <org>/<name>, or a checkout's by its
          # directory: /, ., ~), or every one pcm resolves (in a project, the
          # project): compose.yml (plain Compose, its volumes), container.yml (its
          # keys: privileges, mounts, overrides, depends_on, ingress), .env.schema's shape, the host ports
          # and hosts it shares with others (from the schema's plain defaults).
          # Static: no varlock, .env or podman (pcm installation validate has those).
          # up, install, build and run run it first and refuse on a fail.
          #
          # Method pcm.container.validate (pcm validate). Grant: read. Package: anfs/pcm.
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
          # @param container [String, Numeric, Array<String, Numeric>] (the argument [container...]; container)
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
            container: nil,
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
              "container" => container
            }
            _call("pcm.container.validate", params, &)
          end
        end

        # pcm snapshot: 3 methods
        class Snapshot < ::Anfs::SDK::Tool
          # The result of pcm.snapshot.list: a row with the fields name (String, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            name: nil,
            status: nil
          )

          # A service's snapshots: SNAPSHOT STATUS (active)
          #
          # A service's snapshots: SNAPSHOT STATUS. active is the one it runs from,
          # until a plain pcm reset <container>
          #
          # Method pcm.snapshot.list (pcm snapshot list; aliases: ls). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param container [String, Numeric] (required; the argument container; container)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            container:,
            yes: nil,
            name: nil,
            status: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            &
          )
            params = {
              "yes" => yes,
              "name" => name,
              "status" => status,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "container" => container
            }
            _call("pcm.snapshot.list", params, &)
          end

          # Save the service as it is
          #
          # Save the service as it is: containers committed to images, its data
          # copied; with no name, named for the time. -n prints the plan and changes
          # nothing; replacing one of that name asks after it
          #
          # Method pcm.snapshot.create (pcm snapshot create; aliases: new). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each image committed, the data copied; change nothing
          # @param yes [Boolean] Do not ask before replacing a snapshot of that name
          # @param container [String, Numeric] (required; the argument container; container)
          # @param snapshot [String, Numeric] (the argument [snapshot]; snapshot)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            container:,
            dry_run: nil,
            yes: nil,
            snapshot: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "snapshot" => snapshot
            }
            _call("pcm.snapshot.create", params, &)
          end

          # Delete a snapshot
          #
          # Delete a snapshot: its images and its data. Not the active one (pcm
          # reset the service first). -n prints what goes and changes nothing; without
          # -y the same plan comes before the question
          #
          # Method pcm.snapshot.remove (pcm snapshot remove; aliases: rm). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the images, data and record that go; change nothing
          # @param yes [Boolean] Do not ask before deleting
          # @param container [String, Numeric] (required; the argument container; container)
          # @param snapshot [String, Numeric] (required; the argument snapshot; snapshot)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            container:,
            snapshot:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "container" => container,
              "snapshot" => snapshot
            }
            _call("pcm.snapshot.remove", params, &)
          end
        end

        # pcm machine: 2 methods
        class Machine < ::Anfs::SDK::Tool
          # Stop, resize and start the podman machine
          #
          # Stop, resize and start the podman machine; no size is what
          # runs needs (container.yml memory:) plus headroom. Confirms when containers
          # run, after the plan; -n prints the plan and changes nothing
          #
          # Method pcm.machine.resize (pcm machine resize). Grant: write. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: the stop, the size, the start; change nothing
          # @param yes [Boolean] Do not ask before stopping running containers
          # @param size [String, Numeric] (the argument [size])
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def resize(
            dry_run: nil,
            yes: nil,
            size: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "size" => size
            }
            _call("pcm.machine.resize", params, &)
          end

          # Whether containers can run here (exit 69 when not)
          #
          # Exit 0 when containers can run on this machine; 69, saying why,
          # on a Mac without hardware virtualization (a VM), where podman's
          # machine can't start. Linux: always 0
          #
          # Method pcm.machine.show (pcm machine show). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @return [String, Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            yes: nil,
            &
          )
            params = {
              "yes" => yes
            }
            _call("pcm.machine.show", params, &)
          end
        end

        # pcm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of pcm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of pcm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # Method pcm.config.list (pcm config list; aliases: ls). Grant: read. Package: anfs/pcm.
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
            _call("pcm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method pcm.config.show (pcm config show). Grant: read. Package: anfs/pcm.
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
            _call("pcm.config.show", params, &)
          end

          # Set settings in pcm.local.env (NAME=VALUE)
          #
          # Method pcm.config.update (pcm config update; aliases: set). Grant: write. Package: anfs/pcm.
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
            _call("pcm.config.update", params, &)
          end

          # Take settings out of pcm.local.env
          #
          # Method pcm.config.remove (pcm config remove; aliases: rm). Grant: write. Package: anfs/pcm.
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
            _call("pcm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method pcm.config.validate (pcm config validate). Grant: read. Package: anfs/pcm.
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
            _call("pcm.config.validate", params, &)
          end
        end

        # pcm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The pcm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of pcm.git.diff: a row with the fields container (String, nil), files (Numeric, nil),
          # note (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            container: nil,
            files: nil,
            note: nil,
            status: nil
          )

          # The result of pcm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method pcm.git.diff (pcm git diff). Grant: read. Package: anfs/pcm.
          # Experimental: it may change or go in any release.
          #
          # @param repo [String, Numeric] The repository (default: the current directory) (dir)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param container [String, Array<String>] Only the rows whose container matches: globs
          #   (--container=GLOBS)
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
            container: nil,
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
              "container" => container,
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
            _call("pcm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method pcm.git.status (pcm git status). Grant: read. Package: anfs/pcm.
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
            _call("pcm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method pcm.git.check (pcm git check). Grant: read. Package: anfs/pcm.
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
            _call("pcm.git.check", params, &)
          end

          # pcm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of pcm.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of pcm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method pcm.git.history.list (pcm git history list; aliases: ls). Grant: read. Package: anfs/pcm.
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
              _call("pcm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method pcm.git.history.show (pcm git history show). Grant: read. Package: anfs/pcm.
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
              _call("pcm.git.history.show", params, &)
            end
          end
        end

        # pcm installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of pcm.installation.validate: a row with the fields detail (String, nil), field (String,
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

          # What it put on this machine, against its records
          #
          # What it put on this machine (links, files, records), against what it
          # recorded, read-only: those of the names given, or all.
          #
          # Method pcm.installation.validate (pcm installation validate). Grant: read. Package: anfs/pcm.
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
          # @param name [String, Numeric, Array<String, Numeric>] (the argument [name...])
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
            name: nil,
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
              "name" => name
            }
            _call("pcm.installation.validate", params, &)
          end
        end
      end
    end
  end
end
