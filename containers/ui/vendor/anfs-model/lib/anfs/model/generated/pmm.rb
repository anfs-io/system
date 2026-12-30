# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The pmm tool's records
    module Pmm
      # Every machine, defined, made or running (pmm machine: its key machine)
      class Machine < ::Anfs::Model::Base
        model "pmm.machine",
              key: :machine,
              list: {
                method: "pmm.machine.list",
                filters: %w[machine name status image address from],
                options: %w[all sort columns limit after offset pattern]
              },
              show: {
                method: "pmm.machine.show",
                key: "machine",
                params: %w[yes machine]
              },
              remove: {
                method: "pmm.machine.remove",
                key: "machine",
                params: %w[dry_run yes machine]
              },
              scope: [],
              version: nil

        attributes(
          :address, :from, :image, :machine, :name, :status, :arch, :backend, :build, :cpus,
          :created, :disk, :disk_size, :disks, :gui, :interfaces, :media, :memory, :nested,
          :networks, :newer_build, :ports, :provision, :provisioned, :resource, :screen, :size,
          :snapshots, :vm, :volumes
        )

        # Start a machine from an image (pmm.machine.run)
        def self.run(**params, &) = client.call("pmm.machine.run", wire(params), &)

        # Start machines: a defined one is made first if it is not yet (pmm.machine.up)
        def up(**params, &)
          run_verb("pmm.machine.up", "machine", [], params, &)
        end

        # Shut machines down (guest poweroff, then QMP, then kill) (pmm.machine.down)
        def down(**params, &)
          run_verb("pmm.machine.down", "machine", [], params, &)
        end

        # Run a running machine's provision: steps again (pmm.machine.apply)
        def apply(**params, &)
          run_verb("pmm.machine.apply", "machine", [], params, &)
        end

        # Log in to a running machine (pmm.machine.shell)
        def shell(**params, &)
          run_verb("pmm.machine.shell", "machine", [], params, &)
        end

        # Run a command in a running machine: <machine> -- <cmd>... (pmm.machine.exec)
        def exec(**params, &)
          run_verb("pmm.machine.exec", "machine", [], params, &)
        end

        # What a machine's last up logged (pmm.machine.logs)
        def logs(**params, &)
          run_verb("pmm.machine.logs", "machine", [], params, &)
        end

        # Running machines: MACHINE ARCH BACKEND PID SSH FROM (pmm.machine.ps)
        def self.ps(**params, &) = client.call("pmm.machine.ps", wire(params), &)

        # Recreate the machine from a snapshot, or onto its image's current build (pmm.machine.reset)
        def reset(**params, &)
          run_verb("pmm.machine.reset", "machine", [], params, &)
        end

        # Print a machine's directory; none: the machines' directory (pmm.machine.path)
        def path(**params, &)
          run_verb("pmm.machine.path", "machine", [], params, &)
        end

        # Go to a machine's directory; none: the machines' directory (pmm.machine.cd)
        def cd(**params, &)
          run_verb("pmm.machine.cd", "machine", [], params, &)
        end

        # Create and start machines (pmm.machine.install)
        def self.install(**params, &) = client.call("pmm.machine.install", wire(params), &)

        # Machines against their rules: machine.yml or a pmm.yml; up runs it first (pmm.machine.validate)
        def validate(**params, &)
          run_verb("pmm.machine.validate", "machine", [], params, &)
        end
      end

      # A machine's snapshots: SNAPSHOT BUILD (pmm snapshot: its key name)
      class Snapshot < ::Anfs::Model::Base
        model "pmm.snapshot",
              key: :name,
              list: {
                method: "pmm.snapshot.list",
                filters: %w[name build],
                options: %w[all sort columns limit after offset machine]
              },
              create: {
                method: "pmm.snapshot.create",
                key: "snapshot",
                params: %w[yes all stop dry_run machine snapshot],
                fields: nil
              },
              remove: {
                method: "pmm.snapshot.remove",
                key: "snapshot",
                params: %w[yes dry_run machine snapshot]
              },
              scope: %w[machine],
              version: nil

        attributes(
          :build, :name, :all, :stop
        )
      end

      # Images, a row per built arch: IMAGE STATUS ARCH BUILT HELD (pmm image: its key image)
      class Image < ::Anfs::Model::Base
        model "pmm.image",
              key: :image,
              list: {
                method: "pmm.image.list",
                filters: %w[
                  image status arch built held key disk backend user sshkey tested
                ],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "pmm.image.show",
                key: "image",
                params: %w[yes image]
              },
              create: {
                method: "pmm.image.create",
                key: nil,
                params: %w[from copy source commit no_commit yes name],
                fields: nil
              },
              remove: {
                method: "pmm.image.remove",
                key: "image",
                params: %w[yes force dry_run image]
              },
              scope: [],
              version: nil

        attributes(
          :arch, :backend, :built, :disk, :held, :image, :key_field, :sshkey, :status, :tested,
          :user, :from, :copy, :source, :name,
          renamed: {
            key: "key_field"
          }
        )

        # Build an image (and its from: parents) unless the build is current (pmm.image.build)
        def build(**params, &)
          run_verb("pmm.image.build", "image", [], params, &)
        end

        # Boot a throwaway copy of the build and run the image's test.sh (pmm.image.test)
        def test(**params, &)
          run_verb("pmm.image.test", "image", [], params, &)
        end

        # Write the build as one standalone qcow2 and its manifest (pmm.image.export)
        def export(**params, &)
          run_verb("pmm.image.export", "image", [], params, &)
        end

        # Make an export this machine's build of its image (pmm.image.import)
        def self.import(**params, &) = client.call("pmm.image.import", wire(params), &)

        # Copy a build to another host, a build there too (pmm.image.push)
        def push(**params, &)
          run_verb("pmm.image.push", "image", [], params, &)
        end

        # Copy another host's build here, a build here too (pmm.image.pull)
        def pull(**params, &)
          run_verb("pmm.image.pull", "image", [], params, &)
        end

        # Delete superseded builds nothing is on (pmm.image.prune)
        def self.prune(**params, &) = client.call("pmm.image.prune", wire(params), &)

        # Print an image's directory; none: the images' directory (pmm.image.path)
        def path(**params, &)
          run_verb("pmm.image.path", "image", [], params, &)
        end

        # Go to an image's directory; none: the images' directory (pmm.image.cd)
        def cd(**params, &)
          run_verb("pmm.image.cd", "image", [], params, &)
        end

        # Images against their rules: image.yml, from:, the ISO (build runs it) (pmm.image.validate)
        def validate(**params, &)
          run_verb("pmm.image.validate", "image", [], params, &)
        end
      end

      # Networks: NETWORK STATUS KIND SUBNET MACHINES (pmm network: its key network)
      class Network < ::Anfs::Model::Base
        model "pmm.network",
              key: :network,
              list: {
                method: "pmm.network.list",
                filters: %w[network status kind subnet machines],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "pmm.network.show",
                key: "network",
                params: %w[yes network]
              },
              create: {
                method: "pmm.network.create",
                key: "network",
                params: %w[kind subnet interface domain dry_run yes network],
                fields: nil
              },
              remove: {
                method: "pmm.network.remove",
                key: "network",
                params: %w[yes dry_run network]
              },
              scope: [],
              version: nil

        attributes(
          :kind, :machines, :network, :status, :subnet, :bridge, :definition, :dhcp, :dhcp_from,
          :dhcp_to, :dns, :dns_servers, :domain, :host, :interface, :machines_from, :members
        )

        # Print the file a host's networks are in (networks.yml) (pmm.network.path)
        def path(**params, &)
          run_verb("pmm.network.path", "network", [], params, &)
        end

        # Make the host's networks from networks.yml (pmm.network.install)
        def install(**params, &)
          run_verb("pmm.network.install", "network", [], params, &)
        end

        # Networks against their rules: networks.yml's (pmm's config) (pmm.network.validate)
        def validate(**params, &)
          run_verb("pmm.network.validate", "network", [], params, &)
        end
      end

      # The commits that touched its records, newest first (pmm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "pmm.git.history",
              key: :commit,
              list: {
                method: "pmm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "pmm.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end
    end
  end
end
