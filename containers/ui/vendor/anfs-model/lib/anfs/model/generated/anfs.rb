# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The anfs tool's records
    module Anfs
      # The organisations in priority order (anfs organization: its key organization)
      class Organization < ::Anfs::Model::Base
        model "anfs.organization",
              key: :organization,
              list: {
                method: "anfs.organization.list",
                filters: %w[organization origin resolve priority layer ui sources],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.organization.show",
                key: "organization",
                params: %w[yes organization]
              },
              create: {
                method: "anfs.organization.create",
                key: nil,
                params: %w[dry_run resolve priority yes name origin],
                fields: nil
              },
              update: {
                method: "anfs.organization.update",
                key: "organization",
                params: %w[dry_run yes organization field],
                assignment: nil,
                if: nil
              },
              remove: {
                method: "anfs.organization.remove",
                key: "organization",
                params: %w[dry_run yes organization]
              },
              scope: [],
              version: nil

        attributes(
          :layer, :organization, :origin, :priority, :resolve, :sources, :ui, :name
        )

        # Print what an organisation runs here: its directory (anfs.organization.path)
        def path(**params, &)
          run_verb("anfs.organization.path", "organization", [], params, &)
        end

        # Go to an organisation's directory; none: the organisations' root (anfs.organization.cd)
        def cd(**params, &)
          run_verb("anfs.organization.cd", "organization", [], params, &)
        end
      end

      # The kinds register: every kind, its class, tool and manifest (anfs kind: its key kind)
      class Kind < ::Anfs::Model::Base
        model "anfs.kind",
              key: :kind,
              list: {
                method: "anfs.kind.list",
                filters: %w[kind type noun tool manifest package flags path marker],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.kind.show",
                key: "kind",
                params: %w[yes kind]
              },
              scope: [],
              version: nil

        attributes(
          :flags, :kind, :manifest, :marker, :noun, :package, :path, :tool, :type, :summary
        )
      end

      # The feeds of the sources and what this machine has loaded of each (anfs feed: its key feed)
      class Feed < ::Anfs::Model::Base
        model "anfs.feed",
              key: :feed,
              list: {
                method: "anfs.feed.list",
                filters: %w[
                  feed status rows loaded schema table source checked error description
                ],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.feed.show",
                key: "feed",
                params: %w[yes feed]
              },
              create: {
                method: "anfs.feed.create",
                key: nil,
                params: %w[schema source dry_run commit no_commit yes name],
                fields: nil
              },
              remove: {
                method: "anfs.feed.remove",
                key: "feed",
                params: %w[dry_run yes commit no_commit feed]
              },
              scope: [],
              version: nil

        attributes(
          :checked, :description, :error, :feed, :loaded, :rows, :schema, :source, :status,
          :table, :etag, :fields, :path, :schema_version, :seconds, :name
        )

        # Fetch feeds again and load their tables: those named, or every one (anfs.feed.refresh)
        def refresh(**params, &)
          run_verb("anfs.feed.refresh", "feed", [], params, &)
        end

        # Print a feed's directory in its source (anfs.feed.path)
        def path(**params, &)
          run_verb("anfs.feed.path", "feed", [], params, &)
        end

        # Go to a feed's directory in its source (anfs.feed.cd)
        def cd(**params, &)
          run_verb("anfs.feed.cd", "feed", [], params, &)
        end

        # Its feeds against their rules: those named, or every one (anfs.feed.validate)
        def validate(**params, &)
          run_verb("anfs.feed.validate", "feed", [], params, &)
        end
      end

      # The sources in priority order, and where each stands (anfs source: its key source)
      class Source < ::Anfs::Model::Base
        model "anfs.source",
              key: :source,
              list: {
                method: "anfs.source.list",
                filters: %w[
                  source status branch ahead behind fetched_ago resolve priority url layer
                  organization origin clone ui provides upstream fetched path ref hooks
                ],
                options: %w[fetch sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.source.show",
                key: "source",
                params: %w[fetch yes source]
              },
              create: {
                method: "anfs.source.create",
                key: "source",
                params: %w[dry_run yes source origin],
                fields: nil
              },
              update: {
                method: "anfs.source.update",
                key: "source",
                params: %w[dry_run yes source field],
                assignment: nil,
                if: nil
              },
              remove: {
                method: "anfs.source.remove",
                key: "source",
                params: %w[dry_run yes source]
              },
              scope: %w[fetch],
              version: nil

        attributes(
          :ahead, :behind, :branch, :clone, :fetched, :fetched_ago, :hooks, :layer, :organization,
          :origin, :path, :priority, :provides, :ref, :resolve, :source, :status, :ui, :upstream,
          :url, :changed_field, :commit, :counts, :link, :linked, :untracked,
          renamed: {
            changed: "changed_field"
          }
        )

        # Print a source's directory, or the sources' directory (anfs.source.path)
        def path(**params, &)
          run_verb("anfs.source.path", "source", [], params, &)
        end

        # Go to a source's directory; none: the sources' directory (anfs.source.cd)
        def cd(**params, &)
          run_verb("anfs.source.cd", "source", [], params, &)
        end

        # Clone missing sources and pull the others (anfs.source.pull)
        def pull(**params, &)
          run_verb("anfs.source.pull", "source", [], params, &)
        end

        # Push the current branch of each source to its upstream (anfs.source.push)
        def self.push(**params, &) = client.call("anfs.source.push", wire(params), &)

        # Install everything a source holds (anfs.source.install)
        def install(**params, &)
          run_verb("anfs.source.install", "source", [], params, &)
        end

        # Core's repository rules on a checkout: layering, ownership, calls (anfs.source.validate)
        def self.validate(**params, &) = client.call("anfs.source.validate", wire(params), &)
      end

      # The services the packages keep running here, and how each is (anfs service: its key service)
      class Service < ::Anfs::Model::Base
        model "anfs.service",
              key: :service,
              list: {
                method: "anfs.service.list",
                filters: %w[service status pid package description kind id file],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.service.show",
                key: "service",
                params: %w[yes service]
              },
              scope: [],
              version: nil

        attributes(
          :description, :file, :id, :kind, :package, :pid, :service, :status
        )

        # Restart services: down, then up (one not loaded is loaded) (anfs.service.restart)
        def restart(**params, &)
          run_verb("anfs.service.restart", "service", [], params, &)
        end

        # Bring services down: those named, or --all; --save keeps what ran (anfs.service.down)
        def down(**params, &)
          run_verb("anfs.service.down", "service", [], params, &)
        end

        # Bring services up: those named, or --saved: what down --save saved (anfs.service.up)
        def up(**params, &)
          run_verb("anfs.service.up", "service", [], params, &)
        end
      end

      # The browsers this host pushes notifications to (anfs subscription: its key id)
      class Subscription < ::Anfs::Model::Base
        model "anfs.subscription",
              key: :id,
              list: {
                method: "anfs.subscription.list",
                filters: %w[id service label created],
                options: %w[sort columns limit after offset pattern]
              },
              create: {
                method: "anfs.subscription.create",
                key: nil,
                params: %w[endpoint p256dh auth label dry_run yes],
                fields: nil
              },
              remove: {
                method: "anfs.subscription.remove",
                key: "id",
                params: %w[dry_run yes id]
              },
              scope: [],
              version: nil

        attributes(
          :created, :id, :label, :service, :endpoint, :p256dh, :auth,
          secrets: %w[auth]
        )
      end

      # The event log's events, oldest first (anfs event: its key event)
      class Event < ::Anfs::Model::Base
        model "anfs.event",
              key: :event,
              list: {
                method: "anfs.event.list",
                filters: %w[
                  event subject space by host type actor domain severity source
                ],
                options: %w[
                  since cursor follow once all sort columns limit after offset spec
                ]
              },
              show: {
                method: "anfs.event.show",
                key: "event",
                params: %w[yes event]
              },
              scope: [],
              version: nil

        attributes(
          :actor, :by, :domain, :event, :host, :severity, :source, :space, :subject, :type
        )

        # The event log against the event spec, through anfsd validate (anfs.event.validate)
        def self.validate(**params, &) = client.call("anfs.event.validate", wire(params), &)
      end

      # The commits that touched its records, newest first (anfs git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "anfs.git.history",
              key: :commit,
              list: {
                method: "anfs.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "anfs.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end

      # The notify routes of the installed spaces (space.yml's anfsd.routes) (anfs bus route: its
      # key route)
      class BusRoute < ::Anfs::Model::Base
        model "anfs.bus.route",
              key: :route,
              list: {
                method: "anfs.bus.route.list",
                filters: %w[route status space on notify reason space_id],
                options: %w[sort columns limit after offset pattern]
              },
              scope: [],
              version: nil

        attributes(
          :notify, :on, :reason, :route, :space, :space_id, :status
        )
      end

      # The commits that touched its records, newest first (anfs bus git history: its key commit)
      class BusGitHistory < ::Anfs::Model::Base
        model "anfs.bus.git.history",
              key: :commit,
              list: {
                method: "anfs.bus.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "anfs.bus.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end

      # The commits that touched its records, newest first (anfs callback git history: its key
      # commit)
      class CallbackGitHistory < ::Anfs::Model::Base
        model "anfs.callback.git.history",
              key: :commit,
              list: {
                method: "anfs.callback.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "anfs.callback.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end

      # The commits that touched its records, newest first (anfs tool git history: its key commit)
      class ToolGitHistory < ::Anfs::Model::Base
        model "anfs.tool.git.history",
              key: :commit,
              list: {
                method: "anfs.tool.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "anfs.tool.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end

      # The installed packages' ui plugins the dashboard loads (anfs ui plugin: its key package)
      class UiPlugin < ::Anfs::Model::Base
        model "anfs.ui.plugin",
              key: :package,
              list: {
                method: "anfs.ui.plugin.list",
                filters: %w[package layer dir collection],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.ui.plugin.show",
                key: "package",
                params: %w[yes package]
              },
              scope: [],
              version: nil

        attributes(
          :collection, :dir, :layer, :package
        )
      end

      # The installed collections: the menu's sections, in order (anfs ui collection: its key
      # collection)
      class UiCollection < ::Anfs::Model::Base
        model "anfs.ui.collection",
              key: :collection,
              list: {
                method: "anfs.ui.collection.list",
                filters: %w[collection label door layers order icon dashboard],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "anfs.ui.collection.show",
                key: "collection",
                params: %w[yes collection]
              },
              scope: [],
              version: nil

        attributes(
          :collection, :dashboard, :door, :icon, :label, :layers, :order
        )
      end

      # The commits that touched its records, newest first (anfs ui git history: its key commit)
      class UiGitHistory < ::Anfs::Model::Base
        model "anfs.ui.git.history",
              key: :commit,
              list: {
                method: "anfs.ui.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "anfs.ui.git.history.show",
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
