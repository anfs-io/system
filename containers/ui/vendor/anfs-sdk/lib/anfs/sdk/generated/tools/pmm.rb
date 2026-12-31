# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # machines: VMs built from images, run on qemu or tart
      #
      # The tool pmm (anfs/pmm). pmm: 1 method, the groups machine, snapshot, image, network, config,
      # git, installation.
      class Pmm < ::Anfs::SDK::Tool
        # The pmm machine commands
        def machine
          @machine ||= Machine.new(@client)
        end

        # The pmm snapshot commands
        def snapshot
          @snapshot ||= Snapshot.new(@client)
        end

        # The pmm image commands
        def image
          @image ||= Image.new(@client)
        end

        # The pmm network commands
        def network
          @network ||= Network.new(@client)
        end

        # The pmm config commands
        def config
          @config ||= Config.new(@client)
        end

        # The pmm git commands
        def git
          @git ||= Git.new(@client)
        end

        # The pmm installation commands
        def installation
          @installation ||= Installation.new(@client)
        end

        # Write a starter pmm.yml here: one machine, the other keys commented
        #
        # Method pmm.init (pmm init). Grant: write. Package: anfs/pmm.
        # Experimental: it may change or go in any release.
        #
        # @param name [String, Numeric] The machine's name (default: the image's) (NAME)
        # @param dry_run [Boolean] Print the file it would write; change nothing
        # @param yes [Boolean] Do not ask (-y): every command takes it
        # @param image [String, Numeric] (the argument [image]; image)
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
          _call("pmm.init", params, &)
        end

        # pmm machine: 16 methods
        class Machine < ::Anfs::SDK::Tool
          # The result of pmm.machine.ps: a row with the fields arch (String, nil), backend (String, nil), from
          # (String, nil), name (String, nil), pid (String, nil), ssh (String, nil).
          PsResult = ::Anfs::SDK::Result.define(
            arch: nil,
            backend: nil,
            from: nil,
            name: nil,
            pid: nil,
            ssh: nil
          )

          # The result of pmm.machine.list: a row with the fields address (String, nil), from (String, nil),
          # image (String, nil), machine (String, nil), name (String, nil), status (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            address: nil,
            from: nil,
            image: nil,
            machine: nil,
            name: nil,
            status: nil
          )

          # The result of pmm.machine.show: the object with the fields address (String, nil), arch (String,
          # nil), backend (String, nil), build (String, nil), cpus (String, nil), created (String, nil), disk
          # (String, nil), disk_size (String, nil), disks (Array<Hash>), from (String, nil), gui (String, nil),
          # image (String, nil), interfaces (Array<Hash>), machine (String, nil), media (Array<String>), memory
          # (String, nil), nested (Boolean, nil), networks (Array<String>), newer_build (Boolean, nil), ports
          # (Array<String>), provision (Array<Hash>), provisioned (String, nil), resource (String, nil), screen
          # (String, nil), size (String, nil), snapshots (Array<String>), status (String, nil), vm (String,
          # nil), volumes (Array<String>).
          #
          # ShowResult::DisksItem: file (String, nil), format (String, nil), name (String, nil), size (String,
          # nil).
          #
          # ShowResult::InterfacesItem: address (String, nil), mac (String, nil), network (String, nil).
          #
          # ShowResult::ProvisionItem: path (String, nil), provisioner (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            address: nil,
            arch: nil,
            backend: nil,
            build: nil,
            cpus: nil,
            created: nil,
            disk: nil,
            disk_size: nil,
            disks: ::Anfs::SDK::Result.many(
              file: nil,
              format: nil,
              name: nil,
              size: nil
            ),
            from: nil,
            gui: nil,
            image: nil,
            interfaces: ::Anfs::SDK::Result.many(
              address: nil,
              mac: nil,
              network: nil
            ),
            machine: nil,
            media: :array,
            memory: nil,
            nested: nil,
            networks: :array,
            newer_build: nil,
            ports: :array,
            provision: ::Anfs::SDK::Result.many(
              path: nil,
              provisioner: nil
            ),
            provisioned: nil,
            resource: nil,
            screen: nil,
            size: nil,
            snapshots: :array,
            status: nil,
            vm: nil,
            volumes: :array
          )

          # The result of pmm.machine.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Start a machine from an image
          #
          # A machine from an image, started. No resource is written: its settings
          # are kept with its disk. The name is the image's, then <image>-2, <image>-3.
          # With --media and no image: a blank machine
          #
          # Method pmm.machine.run (pmm run). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param name [String, Numeric] Its name (NAME)
          # @param rm [Boolean] Remove it when it is shut down
          # @param no_start [Boolean] Make it and leave it stopped
          # @param size [String, Numeric] A named size: small, medium, large, xlarge (SIZE)
          # @param cpus [String, Numeric] Virtual CPUs (N)
          # @param memory [String, Numeric] 8G, 512M, or MB (SIZE)
          # @param disk [String, Numeric] Grow its disk to this (a blank machine: its size) (SIZE)
          # @param volume [String, Numeric, Array<String, Numeric>] Mount a directory: HOST:GUEST[:ro] (VOLUME;
          #   repeatable)
          # @param publish [String, Numeric, Array<String, Numeric>] Forward a port: host:guest (PORT;
          #   repeatable)
          # @param media [String, Numeric, Array<String, Numeric>] An ISO or disk image to boot from when its
          #   disk does not: a file, or an ISO's id. With no image: a blank machine (MEDIA; repeatable)
          # @param user [String, Numeric] Who shell logs in as (USER)
          # @param gui [Boolean] Give it a screen: a window, or VNC on 127.0.0.1 where the host has none
          # @param vnc [Boolean] Give it a screen over VNC
          # @param arch [String, Numeric] Of that architecture (ARCH)
          # @param dry_run [Boolean] Print the plan: the machine, its build, the start
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (the argument [image]; image)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def run(
            name: nil,
            rm: nil,
            no_start: nil,
            size: nil,
            cpus: nil,
            memory: nil,
            disk: nil,
            volume: nil,
            publish: nil,
            media: nil,
            user: nil,
            gui: nil,
            vnc: nil,
            arch: nil,
            dry_run: nil,
            yes: nil,
            image: nil,
            &
          )
            params = {
              "name" => name,
              "rm" => rm,
              "no_start" => no_start,
              "size" => size,
              "cpus" => cpus,
              "memory" => memory,
              "disk" => disk,
              "volume" => volume && Array(volume),
              "publish" => publish && Array(publish),
              "media" => media && Array(media),
              "user" => user,
              "gui" => gui,
              "vnc" => vnc,
              "arch" => arch,
              "dry_run" => dry_run,
              "yes" => yes,
              "image" => image
            }
            _call("pmm.machine.run", params, &)
          end

          # Start machines: a defined one is made first if it is not yet
          #
          # Start machines: a defined one is made first if it is not yet. In a
          # project (a pmm.yml here or above, or -f), none named is all of its
          # machines, each after its depends_on:. A machine's provision: steps run
          # after its first up; --provision
          # runs them again. Its gui: (window, vnc) is the screen unless --gui or --vnc
          # says otherwise
          #
          # Method pmm.machine.up (pmm up). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param console [Boolean] Attach to its console
          # @param gui [Boolean] Give it a screen: a window, or VNC on 127.0.0.1 where the host has none
          # @param vnc [Boolean] Give it a screen over VNC (tart: the guest's Screen Sharing)
          # @param provision [Boolean] Run its provision: steps again
          # @param media [String, Numeric, Array<String, Numeric>] For this run, boot from an ISO or disk image
          #   first: a file, or an ISO's id (MEDIA; repeatable)
          # @param volume [String, Numeric, Array<String, Numeric>] For this run, mount a directory:
          #   HOST:GUEST[:ro] (VOLUME; repeatable)
          # @param publish [String, Numeric, Array<String, Numeric>] For this run, forward a port: host:guest
          #   (PORT; repeatable)
          # @param dry_run [Boolean] Print the plan: each machine made and started
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric, Array<String, Numeric>] (the argument [machine...]; machine)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def up(
            console: nil,
            gui: nil,
            vnc: nil,
            provision: nil,
            media: nil,
            volume: nil,
            publish: nil,
            dry_run: nil,
            yes: nil,
            machine: nil,
            &
          )
            params = {
              "console" => console,
              "gui" => gui,
              "vnc" => vnc,
              "provision" => provision,
              "media" => media && Array(media),
              "volume" => volume && Array(volume),
              "publish" => publish && Array(publish),
              "dry_run" => dry_run,
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.up", params, &)
          end

          # Shut machines down (guest poweroff, then QMP, then kill)
          #
          # Method pmm.machine.down (pmm down). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each machine stopped; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric, Array<String, Numeric>] (the argument [machine...]; machine)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def down(
            dry_run: nil,
            yes: nil,
            machine: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.down", params, &)
          end

          # Run a running machine's provision: steps again
          #
          # Method pmm.machine.apply (pmm apply). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: each machine's steps; change nothing
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric, Array<String, Numeric>] (the argument [machine...]; machine)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def apply(
            dry_run: nil,
            yes: nil,
            machine: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.apply", params, &)
          end

          # Log in to a running machine
          #
          # Log in to a running machine; with -- <cmd>... it runs a command line,
          # which the guest's shell parses (as ssh does). Other options go on to
          # ssh
          #
          # Method pmm.machine.shell (pmm shell). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param user [String, Numeric] As that user (USER)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric] (required; the argument machine; machine)
          # @param cmd [String, Numeric, Array<String, Numeric>] (the argument [cmd...])
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def shell(
            machine:,
            user: nil,
            yes: nil,
            cmd: nil,
            passthrough: nil,
            &
          )
            params = {
              "user" => user,
              "yes" => yes,
              "machine" => machine,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("pmm.machine.shell", params, &)
          end

          # Run a command in a running machine: <machine> -- <cmd>...
          #
          # Run a command in a running machine: <machine> -- <cmd>... Its argv
          # is passed as given: no word is parsed again by the guest's shell (a
          # shell line: exec <machine> -- sh -c '...')
          #
          # Method pmm.machine.exec (pmm exec). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param user [String, Numeric] As that user (USER)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric] (required; the argument machine; machine)
          # @param cmd [String, Numeric, Array<String, Numeric>] (required; the argument cmd...)
          # @param passthrough [Array<String>] Words the command passes on, appended as given
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def exec(
            machine:,
            cmd:,
            user: nil,
            yes: nil,
            passthrough: nil,
            &
          )
            params = {
              "user" => user,
              "yes" => yes,
              "machine" => machine,
              "cmd" => cmd,
              "passthrough" => passthrough
            }
            _call("pmm.machine.exec", params, &)
          end

          # What a machine's last up logged
          #
          # What the machine's last up logged, kept after it stops. qemu: the guest's
          # serial console (boot, kernel, what the guest writes there). tart has no
          # serial console: on tart it is pmm's own log of the run (what tart run
          # printed). Not the guest's journal: pmm exec <machine> -- journalctl
          #
          # Method pmm.machine.logs (pmm logs). Grant: read, write with follow. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param follow [Boolean] Keep following
          # @param lines [String, Numeric] The last N lines (N)
          # @param provision [Boolean] The provision steps' log instead
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric] (required; the argument machine; machine)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def logs(
            machine:,
            follow: nil,
            lines: nil,
            provision: nil,
            yes: nil,
            &
          )
            params = {
              "follow" => follow,
              "lines" => lines,
              "provision" => provision,
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.logs", params, &)
          end

          # Running machines: MACHINE ARCH BACKEND PID SSH FROM
          #
          # Running machines: MACHINE ARCH BACKEND PID SSH FROM. In a project, its
          # own; -a, every one
          #
          # Method pmm.machine.ps (pmm ps). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every machine, in a project too
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param arch [String, Array<String>] Only the rows whose arch matches: globs (--arch=GLOBS)
          # @param backend [String, Array<String>] Only the rows whose backend matches: globs (--backend=GLOBS)
          # @param pid [String, Array<String>] Only the rows whose pid matches: globs (--pid=GLOBS)
          # @param ssh [String, Array<String>] Only the rows whose ssh matches: globs (--ssh=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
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
            arch: nil,
            backend: nil,
            pid: nil,
            ssh: nil,
            from: nil,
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
              "arch" => arch,
              "backend" => backend,
              "pid" => pid,
              "ssh" => ssh,
              "from" => from,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("pmm.machine.ps", params, &)
          end

          # Every machine, defined, made or running
          #
          # Every machine, defined, made or running: MACHINE NAME STATUS IMAGE
          # ADDRESS FROM. MACHINE is the resource (source/name), NAME the machine
          # it makes: a source's is <source>-<name> (lgat/solana is lgat-solana)
          # unless its machine.yml sets name:. FROM is source/<org>, local, or a
          # project's pmm.yml. In a
          # project, its own machines; -a, every one, the project's first. A
          # project's machine whose file is gone, moved or no longer has it is
          # orphan: pmm remove <project>/<name> removes it; renamed is one made
          # under the project's old name, which its pmm up adopts
          #
          # Method pmm.machine.list (pmm list; aliases: ls). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] Every machine, in a project too
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Array<String>] Only the rows whose machine matches: globs (--machine=GLOBS)
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param image [String, Array<String>] Only the rows whose image matches: globs (--image=GLOBS)
          # @param address [String, Array<String>] Only the rows whose address matches: globs (--address=GLOBS)
          # @param from [String, Array<String>] Only the rows whose from matches: globs (--from=GLOBS)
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
            yes: nil,
            machine: nil,
            name: nil,
            status: nil,
            image: nil,
            address: nil,
            from: nil,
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
              "machine" => machine,
              "name" => name,
              "status" => status,
              "image" => image,
              "address" => address,
              "from" => from,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("pmm.machine.list", params, &)
          end

          # Settings, the build it is on, snapshots
          #
          # Method pmm.machine.show (pmm show). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric] (required; the argument machine; machine)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            machine:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.show", params, &)
          end

          # Recreate the machine from a snapshot, or onto its image's current build
          #
          # Recreate the machine from a snapshot, or onto its image's current build.
          # Onto the build it is a fresh disk, and its user_data runs again at its
          # first boot; from a snapshot it does not (pmm help user-data). --all
          # <snapshot>: every machine of the project (pmm.yml) from that snapshot,
          # which each must have; the running ones are stopped together and started
          # again in depends_on order
          #
          # Method pmm.machine.reset (pmm reset). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before replacing its disk
          # @param all [Boolean] Every machine of the project, from the snapshot named
          # @param dry_run [Boolean] Print the plan: each disk replaced, stops and starts
          # @param machine [String, Numeric] (the argument [machine]; machine)
          # @param snapshot [String, Numeric] (the argument [snapshot]; snapshot)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def reset(
            yes: nil,
            all: nil,
            dry_run: nil,
            machine: nil,
            snapshot: nil,
            &
          )
            params = {
              "yes" => yes,
              "all" => all,
              "dry_run" => dry_run,
              "machine" => machine,
              "snapshot" => snapshot
            }
            _call("pmm.machine.reset", params, &)
          end

          # Stop and delete machines and their snapshots; a resource is kept
          #
          # Stop and delete each machine: its disk, its snapshots, its run and log
          # directories, its address reservations (tart: its VMs); a project's own
          # network goes with the last of its machines on it. The resource that
          # defines it is kept. -n prints the plan and changes nothing; without -y
          # the plan comes before the question.
          #
          # Method pmm.machine.remove (pmm remove; aliases: rm). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Print the plan: what each machine loses, the networks that go; change
          #   nothing
          # @param yes [Boolean] Do not ask before deleting
          # @param machine [String, Numeric, Array<String, Numeric>] (required; the argument machine...;
          #   machine)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            machine:,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.remove", params, &)
          end

          # Print a machine's directory; none: the machines' directory
          #
          # Method pmm.machine.path (pmm path). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric] (the argument [machine]; machine)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            yes: nil,
            machine: nil,
            &
          )
            params = {
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.path", params, &)
          end

          # Go to a machine's directory; none: the machines' directory
          #
          # Method pmm.machine.cd (pmm cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param machine [String, Numeric] (the argument [machine]; machine)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            machine: nil,
            &
          )
            params = {
              "yes" => yes,
              "machine" => machine
            }
            _call("pmm.machine.cd", params, &)
          end

          # Create and start machines
          #
          # Create and start machines; source/ is everything that source defines:
          # its images are built, then its machines (`anfs
          # install` uses this). ANFS_PMM_INSTALL=create starts nothing, ANFS_PMM_INSTALL=validate
          # only validates
          #
          # Method pmm.machine.install (pmm install). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before installing a whole source/
          # @param dry_run [Boolean] Print the plan: each image built, machine made, started
          # @param organization [String, Numeric] Whose machine a local one is (default: ANFS_SPACE's, else your
          #   own) (organization)
          # @param machine_spec [String, Numeric, Array<String, Numeric>] (required; the argument
          #   machine-spec...; machine-spec)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            machine_spec:,
            yes: nil,
            dry_run: nil,
            organization: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run,
              "organization" => organization,
              "machine_spec" => machine_spec
            }
            _call("pmm.machine.install", params, &)
          end

          # Machines against their rules: machine.yml or a pmm.yml; up runs it first
          #
          # Each machine named (a name, <org>/<name>, a project's, or a checkout's
          # by its directory: /, ., ~), or every one (in a project: its pmm.yml and
          # its machines): the settings' shapes, names, keys, sizes, the image,
          # media, disks, volumes, provision steps, user_data, networks. up, run and
          # install run it first and refuse on a fail.
          #
          # Method pmm.machine.validate (pmm validate). Grant: read. Package: anfs/pmm.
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
          # @param machine [String, Numeric, Array<String, Numeric>] (the argument [machine...]; machine)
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
            machine: nil,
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
              "machine" => machine
            }
            _call("pmm.machine.validate", params, &)
          end
        end

        # pmm snapshot: 3 methods
        class Snapshot < ::Anfs::SDK::Tool
          # The result of pmm.snapshot.list: a row with the fields build (String, nil), name (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            build: nil,
            name: nil
          )

          # A machine's snapshots: SNAPSHOT BUILD
          #
          # A machine's snapshots: SNAPSHOT BUILD. --all, the project's: SNAPSHOT MACHINES
          # MISSING, which of its machines have each snapshot and which do not
          #
          # Method pmm.snapshot.list (pmm snapshot list; aliases: ls). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param all [Boolean] The project's machines (pmm.yml)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Array<String>] Only the rows whose name matches: globs (--name=GLOBS)
          # @param build [String, Array<String>] Only the rows whose build matches: globs (--build=GLOBS)
          # @param sort [String, Array<String>] By these keys, -key descending (--sort=KEYS)
          # @param columns [String, Array<String>] Only these keys (--columns=KEYS)
          # @param limit [String, Array<String>] At most this many rows, a page (--limit=N; none: all): the
          #   result is then {rows, total, offset, next_cursor}
          # @param after [String, Array<String>] The rows after a page's last: its next_cursor (--after=CURSOR)
          # @param offset [String, Array<String>] The rows after the first N, a page by its number (--offset=N;
          #   not with after)
          # @param machine [String, Numeric] (the argument [machine]; machine)
          # @return [Array<ListResult>, Anfs::SDK::Page] a row each: the fields are ListResult's; given limit,
          # after or offset, a Page of them (rows, total, offset, next_cursor; each_page)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def list(
            all: nil,
            yes: nil,
            name: nil,
            build: nil,
            sort: nil,
            columns: nil,
            limit: nil,
            after: nil,
            offset: nil,
            machine: nil,
            &
          )
            params = {
              "all" => all,
              "yes" => yes,
              "name" => name,
              "build" => build,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "machine" => machine
            }
            _call("pmm.snapshot.list", params, &)
          end

          # Save the machine's disk
          #
          # Save the machine's disk; with no name, named for the time. A running
          # qemu machine is paused for it, a moment, not restarted: the disk is
          # saved as a power cut would leave it. --stop shuts it down for it and
          # starts it again (a clean disk); a tart machine always is. --all [name]:
          # every machine of the project (pmm.yml) at the same instant; with
          # --stop, or a machine that cannot be paused, they are stopped together
          # and started again in depends_on order
          #
          # Method pmm.snapshot.create (pmm snapshot create; aliases: new). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before replacing a snapshot of that name
          # @param all [Boolean] Every machine of the project; the one argument is the snapshot's name
          # @param stop [Boolean] Shut the machines down for it, and start them again
          # @param dry_run [Boolean] Print the plan: each disk saved, paused or stopped
          # @param machine [String, Numeric] (the argument [machine]; machine)
          # @param snapshot [String, Numeric] (the argument [snapshot]; snapshot)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            yes: nil,
            all: nil,
            stop: nil,
            dry_run: nil,
            machine: nil,
            snapshot: nil,
            &
          )
            params = {
              "yes" => yes,
              "all" => all,
              "stop" => stop,
              "dry_run" => dry_run,
              "machine" => machine,
              "snapshot" => snapshot
            }
            _call("pmm.snapshot.create", params, &)
          end

          # Delete a snapshot
          #
          # Method pmm.snapshot.remove (pmm snapshot remove; aliases: rm). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting
          # @param dry_run [Boolean] Print the plan: the snapshot, its layer; change nothing
          # @param machine [String, Numeric] (required; the argument machine; machine)
          # @param snapshot [String, Numeric] (required; the argument snapshot; snapshot)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            machine:,
            snapshot:,
            yes: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run,
              "machine" => machine,
              "snapshot" => snapshot
            }
            _call("pmm.snapshot.remove", params, &)
          end
        end

        # pmm image: 14 methods
        class Image < ::Anfs::SDK::Tool
          # The result of pmm.image.list: a row with the fields arch (String, nil), backend (String, nil), built
          # (String, nil), disk (String, nil), held (Array<String>), image (String, nil), key (String, nil),
          # sshkey (String, nil), status (String, nil), tested (String, nil), user (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            arch: nil,
            backend: nil,
            built: nil,
            disk: nil,
            held: :array,
            image: nil,
            key: nil,
            sshkey: nil,
            status: nil,
            tested: nil,
            user: nil
          )

          # The result of pmm.image.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Images, a row per built arch: IMAGE STATUS ARCH BUILT HELD
          #
          # Images, a row per built arch: IMAGE STATUS ARCH BUILT HELD. KEY, DISK,
          # BACKEND, USER, SSHKEY and TESTED are --columns or --json only.
          #
          # Method pmm.image.list (pmm image list; aliases: ls). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Array<String>] Only the rows whose image matches: globs (--image=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param arch [String, Array<String>] Only the rows whose arch matches: globs (--arch=GLOBS)
          # @param built [String, Array<String>] Only the rows whose built matches: globs (--built=GLOBS)
          # @param held [String, Array<String>] Only the rows whose held matches: globs (--held=GLOBS)
          # @param key [String, Array<String>] Only the rows whose key matches: globs (--key=GLOBS)
          # @param disk [String, Array<String>] Only the rows whose disk matches: globs (--disk=GLOBS)
          # @param backend [String, Array<String>] Only the rows whose backend matches: globs (--backend=GLOBS)
          # @param user [String, Array<String>] Only the rows whose user matches: globs (--user=GLOBS)
          # @param sshkey [String, Array<String>] Only the rows whose sshkey matches: globs (--sshkey=GLOBS)
          # @param tested [String, Array<String>] Only the rows whose tested matches: globs (--tested=GLOBS)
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
            image: nil,
            status: nil,
            arch: nil,
            built: nil,
            held: nil,
            key: nil,
            disk: nil,
            backend: nil,
            user: nil,
            sshkey: nil,
            tested: nil,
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
              "image" => image,
              "status" => status,
              "arch" => arch,
              "built" => built,
              "held" => held,
              "key" => key,
              "disk" => disk,
              "backend" => backend,
              "user" => user,
              "sshkey" => sshkey,
              "tested" => tested,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("pmm.image.list", params, &)
          end

          # Resource, its from: chain, the files a build reads, its builds
          #
          # Method pmm.image.show (pmm image show). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (required; the argument image; image)
          # @return [Hash] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            image:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "image" => image
            }
            _call("pmm.image.show", params, &)
          end

          # A new image resource: a child or a copy of one
          #
          # A new resource, in $_PMM_IMAGES_DIR: a child of an image (--from), or
          # a copy of one to change, which is how a root image is started (--copy).
          # With --source, --commit commits it there
          #
          # Method pmm.image.create (pmm image create; aliases: new). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param from [String, Numeric] Built on that image (IMAGE)
          # @param copy [String, Numeric] A copy of that image's directory (IMAGE)
          # @param source [String, Numeric] In that source's images/ instead (SOURCE)
          # @param commit [Boolean] Commit what it writes in its source (ANFS_COMMIT=auto: always)
          # @param no_commit [Boolean] Leave what it writes uncommitted, though ANFS_COMMIT=auto
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param name [String, Numeric] (required; the argument name)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            name:,
            from: nil,
            copy: nil,
            source: nil,
            commit: nil,
            no_commit: nil,
            yes: nil,
            &
          )
            params = {
              "from" => from,
              "copy" => copy,
              "source" => source,
              "commit" => commit,
              "no_commit" => no_commit,
              "yes" => yes,
              "name" => name
            }
            _call("pmm.image.create", params, &)
          end

          # Build an image (and its from: parents) unless the build is current
          #
          # Method pmm.image.build (pmm image build). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Rebuild
          # @param verbose [Boolean] Show the steps' output
          # @param arch [String, Numeric] For that architecture (ARCH)
          # @param console [Boolean] Show the installer's console
          # @param test [Boolean] Run test.sh on the result
          # @param dry_run [Boolean] Print the plan: each image and parent built or not, why
          # @param organization [String, Numeric] Whose build a local image's is (default: ANFS_SPACE's, else
          #   your own) (organization)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric, Array<String, Numeric>] (required; the argument image...; image)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def build(
            image:,
            force: nil,
            verbose: nil,
            arch: nil,
            console: nil,
            test: nil,
            dry_run: nil,
            organization: nil,
            yes: nil,
            &
          )
            params = {
              "force" => force,
              "verbose" => verbose,
              "arch" => arch,
              "console" => console,
              "test" => test,
              "dry_run" => dry_run,
              "organization" => organization,
              "yes" => yes,
              "image" => image
            }
            _call("pmm.image.build", params, &)
          end

          # Boot a throwaway copy of the build and run the image's test.sh
          #
          # Method pmm.image.test (pmm image test). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param arch [String, Numeric] Of that architecture (ARCH)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (required; the argument image; image)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def test(
            image:,
            arch: nil,
            yes: nil,
            &
          )
            params = {
              "arch" => arch,
              "yes" => yes,
              "image" => image
            }
            _call("pmm.image.test", params, &)
          end

          # Write the build as one standalone qcow2 and its manifest
          #
          # Method pmm.image.export (pmm image export). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param compress [Boolean] Compressed
          # @param output [String, Numeric] There (default:
          #   $ANFS_PMM_DATA_HOME/exports/<image>-<arch>-<key>.qcow2) (FILE)
          # @param arch [String, Numeric] Of that architecture (ARCH)
          # @param yes [Boolean] Do not ask before overwriting an -o file that exists
          # @param image [String, Numeric] (required; the argument image; image)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def export(
            image:,
            compress: nil,
            output: nil,
            arch: nil,
            yes: nil,
            &
          )
            params = {
              "compress" => compress,
              "output" => output,
              "arch" => arch,
              "yes" => yes,
              "image" => image
            }
            _call("pmm.image.export", params, &)
          end

          # Make an export this machine's build of its image
          #
          # Make an export (a qcow2 and the manifest export writes beside it) this
          # host's current build of its image, verified: the checksums, and the
          # resource key, which must be this host's resource's (the whole from:
          # chain), else it is refused. machines run from it; its parents need no
          # build here
          #
          # Method pmm.image.import (pmm image import). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param force [Boolean] Import it though the resource here differs: stale, built again at a machine's
          #   up
          # @param dry_run [Boolean] Check the manifest and say what it would do; change nothing
          # @param name [String, Numeric] As that image (its resource here must be the one the build is of)
          #   (NAME)
          # @param arch [String, Numeric] Refuse unless the build is of that architecture (ARCH)
          # @param move [Boolean] Move the files rather than copy them (push and pull do)
          # @param from [String, Numeric] Where it came from, for its record (FROM)
          # @param inbox [Boolean] Print the directory push copies into, and make it
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param file [String, Numeric] (the argument [file]; file)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def import(
            force: nil,
            dry_run: nil,
            name: nil,
            arch: nil,
            move: nil,
            from: nil,
            inbox: nil,
            yes: nil,
            file: nil,
            &
          )
            params = {
              "force" => force,
              "dry_run" => dry_run,
              "name" => name,
              "arch" => arch,
              "move" => move,
              "from" => from,
              "inbox" => inbox,
              "yes" => yes,
              "file" => file
            }
            _call("pmm.image.import", params, &)
          end

          # Copy a build to another host, a build there too
          #
          # Export the build (compressed; an export of it already there is used), copy
          # it to the host over ssh (rsync: resumable, compressed) and import it
          # there. A host is an ssh host: the tailnet name. s3:// and oci:// are
          # later transports
          #
          # Method pmm.image.push (pmm image push). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what it would do; change nothing
          # @param arch [String, Numeric] Of that architecture (ARCH)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (required; the argument image; image)
          # @param host [String, Numeric] (required; the argument host)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def push(
            image:,
            host:,
            dry_run: nil,
            arch: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "arch" => arch,
              "yes" => yes,
              "image" => image,
              "host" => host
            }
            _call("pmm.image.push", params, &)
          end

          # Copy another host's build here, a build here too
          #
          # Export the image's build on the host, copy it here over ssh (rsync:
          # resumable, compressed) and import it
          #
          # Method pmm.image.pull (pmm image pull). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param dry_run [Boolean] Say what it would do; change nothing
          # @param arch [String, Numeric] Of that architecture (ARCH)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (required; the argument image; image)
          # @param host [String, Numeric] (required; the argument host)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def pull(
            image:,
            host:,
            dry_run: nil,
            arch: nil,
            yes: nil,
            &
          )
            params = {
              "dry_run" => dry_run,
              "arch" => arch,
              "yes" => yes,
              "image" => image,
              "host" => host
            }
            _call("pmm.image.pull", params, &)
          end

          # Delete every build of the image; the resource is kept
          #
          # Method pmm.image.remove (pmm image remove; aliases: rm). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting
          # @param force [Boolean] Even if other builds or machines are on it
          # @param dry_run [Boolean] Print the plan: each build that goes; change nothing
          # @param image [String, Numeric, Array<String, Numeric>] (required; the argument image...; image)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            image:,
            yes: nil,
            force: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "force" => force,
              "dry_run" => dry_run,
              "image" => image
            }
            _call("pmm.image.remove", params, &)
          end

          # Delete superseded builds nothing is on
          #
          # Method pmm.image.prune (pmm image prune). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before deleting
          # @param dry_run [Boolean] Print the plan: each disk, record, workspace that goes
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def prune(
            yes: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run
            }
            _call("pmm.image.prune", params, &)
          end

          # Print an image's directory; none: the images' directory
          #
          # Method pmm.image.path (pmm image path). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param disk [Boolean] The built disk instead
          # @param arch [String, Numeric] Of that architecture (ARCH)
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (the argument [image]; image)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            disk: nil,
            arch: nil,
            yes: nil,
            image: nil,
            &
          )
            params = {
              "disk" => disk,
              "arch" => arch,
              "yes" => yes,
              "image" => image
            }
            _call("pmm.image.path", params, &)
          end

          # Go to an image's directory; none: the images' directory
          #
          # Method pmm.image.cd (pmm image cd). Grant: terminal (it needs a person at a terminal: raises
          # NeedsTerminal). Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param image [String, Numeric] (the argument [image]; image)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def cd(
            yes: nil,
            image: nil,
            &
          )
            params = {
              "yes" => yes,
              "image" => image
            }
            _call("pmm.image.cd", params, &)
          end

          # Images against their rules: image.yml, from:, the ISO (build runs it)
          #
          # Each image named (a name, <org>/<name>, or a checkout's by its
          # directory: /, ., ~), or every one: image.yml, its from: chain, its root
          # (an ISO or cloud image a release of iso's catalog with a pinned sha256,
          # an answer file that renders, an installer), its provision steps and
          # build:. image build runs it first and refuses on a fail.
          #
          # Method pmm.image.validate (pmm image validate). Grant: read. Package: anfs/pmm.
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
          # @param image [String, Numeric, Array<String, Numeric>] (the argument [image...]; image)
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
            image: nil,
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
              "image" => image
            }
            _call("pmm.image.validate", params, &)
          end
        end

        # pmm network: 7 methods
        class Network < ::Anfs::SDK::Tool
          # The result of pmm.network.list: a row with the fields kind (String, nil), machines (String, nil),
          # network (String, nil), status (String, nil), subnet (String, nil).
          ListResult = ::Anfs::SDK::Result.define(
            kind: nil,
            machines: nil,
            network: nil,
            status: nil,
            subnet: nil
          )

          # The result of pmm.network.show: the object with the fields bridge (String, nil), definition (String,
          # nil), dhcp (String, nil), dhcp_from (String, nil), dhcp_to (String, nil), dns (String, nil),
          # dns_servers (String, nil), domain (String, nil), host (String, nil), interface (String, nil), kind
          # (String, nil), machines (String, nil), machines_from (String, nil), members (Array<Hash>), network
          # (String, nil), status (String, nil), subnet (String, nil).
          #
          # ShowResult::MembersItem: address (String, nil), mac (String, nil), machine (String, nil).
          ShowResult = ::Anfs::SDK::Result.define(
            bridge: nil,
            definition: nil,
            dhcp: nil,
            dhcp_from: nil,
            dhcp_to: nil,
            dns: nil,
            dns_servers: nil,
            domain: nil,
            host: nil,
            interface: nil,
            kind: nil,
            machines: nil,
            machines_from: nil,
            members: ::Anfs::SDK::Result.many(
              address: nil,
              mac: nil,
              machine: nil
            ),
            network: nil,
            status: nil,
            subnet: nil
          )

          # The result of pmm.network.validate: a row with the fields detail (String, nil), field (String, nil),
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

          # Networks: NETWORK STATUS KIND SUBNET MACHINES
          #
          # Method pmm.network.list (pmm network list; aliases: ls). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param network [String, Array<String>] Only the rows whose network matches: globs (--network=GLOBS)
          # @param status [String, Array<String>] Only the rows whose status matches: globs (--status=GLOBS)
          # @param kind [String, Array<String>] Only the rows whose kind matches: globs (--kind=GLOBS)
          # @param subnet [String, Array<String>] Only the rows whose subnet matches: globs (--subnet=GLOBS)
          # @param machines [String, Array<String>] Only the rows whose machines matches: globs
          #   (--machines=GLOBS)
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
            network: nil,
            status: nil,
            kind: nil,
            subnet: nil,
            machines: nil,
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
              "network" => network,
              "status" => status,
              "kind" => kind,
              "subnet" => subnet,
              "machines" => machines,
              "sort" => sort,
              "columns" => columns,
              "limit" => limit,
              "after" => after,
              "offset" => offset,
              "pattern" => pattern
            }
            _call("pmm.network.list", params, &)
          end

          # Make a network now; recorded with pmm's data, not in networks.yml
          #
          # Method pmm.network.create (pmm network create; aliases: new). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param kind [String, Numeric] nat, open, isolated or bridged (KIND)
          # @param subnet [String, Numeric] For nat, open and isolated: 10.20.0.0/24 (CIDR)
          # @param interface [String, Numeric] For bridged: a bridge the host has (BRIDGE)
          # @param domain [String, Numeric] Names resolve under it: web1.lab (DOMAIN)
          # @param dry_run [Boolean] Print the plan: the libvirt network, bridge, record
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param network [String, Numeric] (required; the argument network; network)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def create(
            network:,
            kind: nil,
            subnet: nil,
            interface: nil,
            domain: nil,
            dry_run: nil,
            yes: nil,
            &
          )
            params = {
              "kind" => kind,
              "subnet" => subnet,
              "interface" => interface,
              "domain" => domain,
              "dry_run" => dry_run,
              "yes" => yes,
              "network" => network
            }
            _call("pmm.network.create", params, &)
          end

          # Settings, bridge, addresses, the machines on it
          #
          # Method pmm.network.show (pmm network show). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param network [String, Numeric] (required; the argument network; network)
          # @return [ShowResult] a frozen Data: the fields are ShowResult's
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def show(
            network:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "network" => network
            }
            _call("pmm.network.show", params, &)
          end

          # Print the file a host's networks are in (networks.yml)
          #
          # Method pmm.network.path (pmm network path). Grant: read. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask (-y): every command takes it
          # @param network [String, Numeric] (required; the argument network; network)
          # @return [String] as the JSON has it (no result declared)
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def path(
            network:,
            yes: nil,
            &
          )
            params = {
              "yes" => yes,
              "network" => network
            }
            _call("pmm.network.path", params, &)
          end

          # Make the host's networks from networks.yml
          #
          # Make the host's networks from ~/.config/anfs/tools/pmm/networks.yml, and give
          # an installed one (a project's own too) what its definition says. A machine's
          # networks are made with it; a project's own with its machines, or here before
          # any of them, by its name (<project>_<name>) where its pmm.yml is. A change of
          # kind (nat, open, isolated) stops the machines on the network that run,
          # defines it again and restarts it, then starts them again: -n plans it, -y
          # does it; without -y it is refused
          #
          # Method pmm.network.install (pmm network install). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Change an installed network's kind, stopping what runs on it
          # @param dry_run [Boolean] Print the plan: each network made, kept or changed; change nothing
          # @param network [String, Numeric, Array<String, Numeric>] (required; the argument network...;
          #   network)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def install(
            network:,
            yes: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run,
              "network" => network
            }
            _call("pmm.network.install", params, &)
          end

          # Take networks away
          #
          # Take networks away; refused while machines are on one. networks.yml
          # is kept
          #
          # Method pmm.network.remove (pmm network remove; aliases: rm). Grant: write. Package: anfs/pmm.
          # Experimental: it may change or go in any release.
          #
          # @param yes [Boolean] Do not ask before taking them away
          # @param dry_run [Boolean] Print the plan: each network stopped and forgotten
          # @param network [String, Numeric, Array<String, Numeric>] (required; the argument network...;
          #   network)
          # @return [Array<Hash>, String] an action's messages (its JSON Lines), or the text it printed
          # @yield [Anfs::SDK::Output] with a block (a streaming call): each line as it comes; the result
          #   is then {"exit" => 0}
          def remove(
            network:,
            yes: nil,
            dry_run: nil,
            &
          )
            params = {
              "yes" => yes,
              "dry_run" => dry_run,
              "network" => network
            }
            _call("pmm.network.remove", params, &)
          end

          # Networks against their rules: networks.yml's (pmm's config)
          #
          # Each network named, or every one networks.yml defines: its kind,
          # subnet (no other network's), interface, domain and dns. network install
          # runs it first and refuses on a fail.
          #
          # Method pmm.network.validate (pmm network validate). Grant: read. Package: anfs/pmm.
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
          # @param network [String, Numeric, Array<String, Numeric>] (the argument [network...]; network)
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
            network: nil,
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
              "network" => network
            }
            _call("pmm.network.validate", params, &)
          end
        end

        # pmm config: 5 methods
        class Config < ::Anfs::SDK::Tool
          # The result of pmm.config.list: a row with the fields class_ (String, nil; on the wire: class),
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

          # The result of pmm.config.validate: a row with the fields detail (String, nil), field (String, nil),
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
          # Method pmm.config.list (pmm config list; aliases: ls). Grant: read. Package: anfs/pmm.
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
            _call("pmm.config.list", params, &)
          end

          # Print a setting's value; exit 1 when it has none
          #
          # Method pmm.config.show (pmm config show). Grant: read. Package: anfs/pmm.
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
            _call("pmm.config.show", params, &)
          end

          # Set settings in pmm.local.env (NAME=VALUE)
          #
          # Method pmm.config.update (pmm config update; aliases: set). Grant: write. Package: anfs/pmm.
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
            _call("pmm.config.update", params, &)
          end

          # Take settings out of pmm.local.env
          #
          # Method pmm.config.remove (pmm config remove; aliases: rm). Grant: write. Package: anfs/pmm.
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
            _call("pmm.config.remove", params, &)
          end

          # Its settings: each one declared; what the environment overrides
          #
          # Its settings: a name its local file or the environment sets that it does
          # not declare (a typo, a setting gone), and a setting the environment
          # overrides. Never a value.
          #
          # Method pmm.config.validate (pmm config validate). Grant: read. Package: anfs/pmm.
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
            _call("pmm.config.validate", params, &)
          end
        end

        # pmm git: 3 methods, the groups history
        class Git < ::Anfs::SDK::Tool
          # The pmm git history commands
          def history
            @history ||= History.new(@client)
          end

          # The result of pmm.git.diff: a row with the fields files (Numeric, nil), note (String, nil), record
          # (String, nil), status (String, nil).
          DiffResult = ::Anfs::SDK::Result.define(
            files: nil,
            note: nil,
            record: nil,
            status: nil
          )

          # The result of pmm.git.status: a row with the fields files (Array<String>), record (String, nil),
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
          # Method pmm.git.diff (pmm git diff). Grant: read. Package: anfs/pmm.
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
            _call("pmm.git.diff", params, &)
          end

          # Its records with uncommitted changes
          #
          # Each record whose files have changes not committed, staged or not, or are
          # new: STATUS changed, new or removed; --json also its files.
          #
          # Method pmm.git.status (pmm git status). Grant: read. Package: anfs/pmm.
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
            _call("pmm.git.status", params, &)
          end

          # Its checks at a git hook: pre-commit, commit-msg, pre-push
          #
          # What it checks of a commit or a push being made, as the hook runner
          # (lib/anfs/git-hooks/run) calls it, with the hook's arguments (commit-msg:
          # the message's file). Most tools have none: nothing, exit 0. 1: refused.
          #
          # Method pmm.git.check (pmm git check). Grant: read. Package: anfs/pmm.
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
            _call("pmm.git.check", params, &)
          end

          # pmm git history: 2 methods
          class History < ::Anfs::SDK::Tool
            # The result of pmm.git.history.list: a row with the fields author (String, nil), commit (String,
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

            # The result of pmm.git.history.show: the object with the fields author (String, nil), body (String,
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
            # Method pmm.git.history.list (pmm git history list; aliases: ls). Grant: read. Package: anfs/pmm.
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
              _call("pmm.git.history.list", params, &)
            end

            # One commit as its records: what it changed of each
            #
            # The commit's subject, body and trailers, then each of its records it
            # changed: its status (added, changed, removed) and a summary.
            #
            # Method pmm.git.history.show (pmm git history show). Grant: read. Package: anfs/pmm.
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
              _call("pmm.git.history.show", params, &)
            end
          end
        end

        # pmm installation: 1 method
        class Installation < ::Anfs::SDK::Tool
          # The result of pmm.installation.validate: a row with the fields detail (String, nil), field (String,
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
          # Method pmm.installation.validate (pmm installation validate). Grant: read. Package: anfs/pmm.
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
            _call("pmm.installation.validate", params, &)
          end
        end
      end
    end
  end
end
