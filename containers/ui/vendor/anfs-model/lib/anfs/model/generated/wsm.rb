# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The wsm tool's records
    module Wsm
      # The spaces at and below here: each one's state, and what fixes it (wsm space: its key space)
      class Space < ::Anfs::Model::Base
        model "wsm.space",
              key: :space,
              list: {
                method: "wsm.space.list",
                filters: %w[
                  space state harness lease_summary next_summary status coordinator_kind note dir
                  missing wrong in_the_way leftover id coordinator coordinator_holder file lease
                  next reason parent stamp sections sources version description
                ],
                options: %w[sort columns limit after offset spec]
              },
              show: {
                method: "wsm.space.show",
                key: "space",
                params: %w[yes space]
              },
              create: {
                method: "wsm.space.create",
                key: "space",
                params: %w[answers commit no_commit yes space],
                fields: nil
              },
              remove: {
                method: "wsm.space.remove",
                key: "space",
                params: %w[dry_run yes space]
              },
              scope: [],
              version: :version

        attributes(
          :coordinator, :coordinator_holder, :coordinator_kind, :description, :dir, :file,
          :harness, :id, :in_the_way, :lease, :lease_summary, :leftover, :missing, :next,
          :next_summary, :note, :parent, :reason, :sections, :sources, :space, :stamp, :state,
          :status, :version, :wrong, :files, :links, :merged, :recorded, :repos, :settings,
          :skills, :space_yml, :answers
        )

        # Link spaces and clone their repositories (wsm.space.install)
        def self.install(**params, &) = client.call("wsm.space.install", wire(params), &)

        # Go to an installed space; none: the active one (wsm.space.cd)
        def self.cd(**params, &) = client.call("wsm.space.cd", wire(params), &)

        # Make a space the active one in this shell (the wsm shell function) (wsm.space.use)
        def use(**params, &)
          run_verb("wsm.space.use", "space", [], params, &)
        end

        # Complete a space, as its on_enter says, then run CMD in it (wsm.space.exec)
        def exec(**params, &)
          run_verb("wsm.space.exec", "space", [], params, &)
        end

        # Print that path; no QUERY means the active space (ANFS_SPACE, else .'s) (wsm.space.path)
        def self.path(**params, &) = client.call("wsm.space.path", wire(params), &)

        # Check space.yml against its schema (wsm.space.validate)
        def self.validate(**params, &) = client.call("wsm.space.validate", wire(params), &)

        # Move a space to another source, with its history (wsm.space.move)
        def self.move(**params, &) = client.call("wsm.space.move", wire(params), &)
      end

      # What wsm create would ask for a space: each package's block (wsm section: its key space)
      class Section < ::Anfs::Model::Base
        model "wsm.section",
              key: :space,
              list: {
                method: "wsm.section.list",
                filters: %w[key tool from default questions package space section],
                options: %w[sort columns limit after offset space_arg]
              },
              update: {
                method: "wsm.section.update",
                key: "space",
                params: %w[value commit no_commit yes space block],
                assignment: nil,
                if: nil
              },
              scope: [],
              version: nil

        attributes(
          :default, :from, :key_field, :package, :questions, :section, :space, :tool,
          renamed: {
            key: "key_field"
          }
        )
      end

      # Each repository under SPEC, and its git state (wsm repo: its key repository)
      class Repo < ::Anfs::Model::Base
        model "wsm.repo",
              key: :repository,
              list: {
                method: "wsm.repo.list",
                filters: %w[
                  repository status url ahead space path dir name source source_dir directories
                ],
                options: %w[instances sort columns limit after offset spec]
              },
              show: {
                method: "wsm.repo.show",
                key: "spec_or_repository",
                params: %w[
                  new space yes repository status id dir sort columns limit after offset
                  spec_or_repository
                ]
              },
              create: {
                method: "wsm.repo.create",
                key: nil,
                params: %w[url instances dry_run commit no_commit yes space name],
                fields: nil
              },
              scope: [],
              version: nil

        attributes(
          :ahead, :dir, :directories, :name, :path, :repository, :source, :source_dir, :space,
          :status, :url, :id, :instances
        )

        # Where a package's instances are, or where a write of them goes (wsm.repo.find)
        def self.find_(**params, &) = client.call("wsm.repo.find", wire(params), &)

        # Clone the repositories installed spaces declare (wsm.repo.install)
        def install(**params, &)
          run_verb("wsm.repo.install", "spec_or_repository", [], params, &)
        end

        # Push the current branch of each clone to its upstream (wsm.repo.push)
        def push(**params, &)
          run_verb("wsm.repo.push", "spec_or_repository", [], params, &)
        end

        # Move a repository to another space, its clone with it (wsm.repo.move)
        def move(**params, &)
          run_verb("wsm.repo.move", "repository", [], params, &)
        end

        # Print a repository's clone: a space and its path, or its id (wsm.repo.path)
        def self.path(**params, &) = client.call("wsm.repo.path", wire(params), &)

        # Go to a repository's clone: a space and its path, or its id (wsm.repo.cd)
        def self.cd(**params, &) = client.call("wsm.repo.cd", wire(params), &)
      end

      # Each skill an installed space has, and its state there (wsm skill: its key skill)
      class Skill < ::Anfs::Model::Base
        model "wsm.skill",
              key: :skill,
              list: {
                method: "wsm.skill.list",
                filters: %w[skill status repo space name from],
                options: %w[sort columns limit after offset spec]
              },
              show: {
                method: "wsm.skill.show",
                key: "skill",
                params: %w[yes skill]
              },
              remove: {
                method: "wsm.skill.remove",
                key: "spec",
                params: %w[yes dry_run spec]
              },
              scope: [],
              version: nil

        attributes(
          :from, :name, :repo, :skill, :space, :status, :how, :links, :path, :skill_md
        )

        # Install the skills of the installed spaces (wsm.skill.install)
        def install(**params, &)
          run_verb("wsm.skill.install", "spec", [], params, &)
        end
      end

      # The event log's events, oldest first (wsm event: its key event)
      class Event < ::Anfs::Model::Base
        model "wsm.event",
              key: :event,
              list: {
                method: "wsm.event.list",
                filters: %w[
                  event subject space by host type actor domain severity source
                ],
                options: %w[
                  since cursor follow once sort columns limit after offset spec
                ]
              },
              show: {
                method: "wsm.event.show",
                key: "event",
                params: %w[yes event]
              },
              scope: [],
              version: nil

        attributes(
          :actor, :by, :domain, :event, :host, :severity, :source, :space, :subject, :type
        )
      end

      # Each space's policies, as the spaces above it merge them (wsm policy: its key id)
      class Policy < ::Anfs::Model::Base
        model "wsm.policy",
              key: :id,
              list: {
                method: "wsm.policy.list",
                filters: %w[space field value from declared by id],
                options: %w[sort columns limit after offset spec]
              },
              scope: [],
              version: nil

        attributes(
          :by, :declared, :field, :from, :id, :space, :value
        )
      end

      # The commits that touched its records, newest first (wsm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "wsm.git.history",
              key: :commit,
              list: {
                method: "wsm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "wsm.git.history.show",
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
