# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The pcm tool's records
    module Pcm
      # Every service defined, and its state (pcm container: its key container)
      class Container < ::Anfs::Model::Base
        model "pcm.container",
              key: :container,
              list: {
                method: "pcm.container.list",
                filters: %w[
                  container status version from description upstream license url memory toolkit tags
                ],
                options: %w[all tag sort columns limit after offset pattern]
              },
              show: {
                method: "pcm.container.show",
                key: "container",
                params: %w[yes container]
              },
              remove: {
                method: "pcm.container.remove",
                key: "container",
                params: %w[yes force dry_run container]
              },
              scope: [],
              version: :version

        attributes(
          :container, :description, :from, :license, :memory, :status, :tags, :toolkit, :upstream,
          :url, :version, :also_in, :bind, :container_mounts, :containers, :data, :data_size,
          :declared, :depends_on, :env, :images, :ingress, :mounts, :oneoffs, :packages, :path,
          :plugins, :privileges, :provides, :running_from, :secrets, :settings, :shadowed_by,
          :snapshots, :state_env, :used_by
        )

        # Print a container's directory; none: the containers' directory (pcm.container.path)
        def path(**params, &)
          run_verb("pcm.container.path", "container", [], params, &)
        end

        # Go to a container's directory; none: the containers' directory (pcm.container.cd)
        def cd(**params, &)
          run_verb("pcm.container.cd", "container", [], params, &)
        end

        # Validate and start services (pcm.container.install)
        def self.install(**params, &) = client.call("pcm.container.install", wire(params), &)

        # Start services (pcm.container.up)
        def up(**params, &)
          run_verb("pcm.container.up", "container", [], params, &)
        end

        # Build services' images (pcm.container.build)
        def build(**params, &)
          run_verb("pcm.container.build", "container", [], params, &)
        end

        # Stop services (pcm.container.down)
        def down(**params, &)
          run_verb("pcm.container.down", "container", [], params, &)
        end

        # Run a service's bind hook for a host-run consumer (pcm.container.bind)
        def bind(**params, &)
          run_verb("pcm.container.bind", "container", [], params, &)
        end

        # Run a service's unbind hook for that consumer (pcm.container.unbind)
        def unbind(**params, &)
          run_verb("pcm.container.unbind", "container", [], params, &)
        end

        # Running containers: CONTAINER STATUS SERVICE IMAGE PORTS FROM (pcm.container.ps)
        def self.ps(**params, &) = client.call("pcm.container.ps", wire(params), &)

        # Run a command in a running service's container (pcm.container.exec)
        def exec(**params, &)
          run_verb("pcm.container.exec", "container", [], params, &)
        end

        # A service's logs (pcm.container.logs)
        def logs(**params, &)
          run_verb("pcm.container.logs", "container", [], params, &)
        end

        # A one-off container of a service (pcm.container.run)
        def run(**params, &)
          run_verb("pcm.container.run", "container", [], params, &)
        end

        # A login shell in a running service's container (pcm.container.shell)
        def shell(**params, &)
          run_verb("pcm.container.shell", "container", [], params, &)
        end

        # Recreate the service from a snapshot or its resource (pcm.container.reset)
        def reset(**params, &)
          run_verb("pcm.container.reset", "container", [], params, &)
        end

        # Upgrade a container's image, carrying its data over (pcm.container.upgrade)
        def upgrade(**params, &)
          run_verb("pcm.container.upgrade", "container", [], params, &)
        end

        # Containers against pcm's rules: the definition alone; up runs it first (pcm.container.validate)
        def validate(**params, &)
          run_verb("pcm.container.validate", "container", [], params, &)
        end
      end

      # A service's snapshots: SNAPSHOT STATUS (active) (pcm snapshot: its key name)
      class Snapshot < ::Anfs::Model::Base
        model "pcm.snapshot",
              key: :name,
              list: {
                method: "pcm.snapshot.list",
                filters: %w[name status],
                options: %w[sort columns limit after offset container]
              },
              create: {
                method: "pcm.snapshot.create",
                key: "snapshot",
                params: %w[dry_run yes container snapshot],
                fields: nil
              },
              remove: {
                method: "pcm.snapshot.remove",
                key: "snapshot",
                params: %w[dry_run yes container snapshot]
              },
              scope: %w[container],
              version: nil

        attributes(
          :name, :status
        )
      end

      # The commits that touched its records, newest first (pcm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "pcm.git.history",
              key: :commit,
              list: {
                method: "pcm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "pcm.git.history.show",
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
