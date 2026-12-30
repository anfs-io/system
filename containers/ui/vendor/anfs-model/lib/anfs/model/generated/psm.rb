# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The psm tool's records
    module Psm
      # Each recorded skill: ok, partial, missing, replaced, moved, waiting (psm skill: its key
      # skill)
      class Skill < ::Anfs::Model::Base
        model "psm.skill",
              key: :skill,
              list: {
                method: "psm.skill.list",
                filters: %w[skill status how by name path asked ref meta],
                options: %w[all sort columns limit after offset pattern]
              },
              show: {
                method: "psm.skill.show",
                key: "skill",
                params: %w[yes skill]
              },
              remove: {
                method: "psm.skill.remove",
                key: "skill",
                params: %w[dry_run yes by skill]
              },
              scope: [],
              version: nil

        attributes(
          :asked, :by, :how, :meta, :name, :path, :ref, :skill, :status, :kind, :links, :requires,
          :skill_md
        )

        # Install skills at the user scope, and record who asked (psm.skill.install)
        def self.install(**params, &) = client.call("psm.skill.install", wire(params), &)

        # Put every recorded skill in place for every harness (psm.skill.apply)
        def self.apply(**params, &) = client.call("psm.skill.apply", wire(params), &)

        # Upgrade the npx skills, then apply (psm.skill.upgrade)
        def self.upgrade(**params, &) = client.call("psm.skill.upgrade", wire(params), &)

        # Remove npx skills nobody recorded, and links whose skill is gone (psm.skill.prune)
        def self.prune(**params, &) = client.call("psm.skill.prune", wire(params), &)

        # Print a recorded skill's directory; none: psm's config directory (psm.skill.path)
        def path(**params, &)
          run_verb("psm.skill.path", "skill", [], params, &)
        end

        # Go to a recorded skill's directory; none: psm's config directory (psm.skill.cd)
        def cd(**params, &)
          run_verb("psm.skill.cd", "skill", [], params, &)
        end

        # Its skills against their rules: those named, or every one (psm.skill.validate)
        def validate(**params, &)
          run_verb("psm.skill.validate", "skill", [], params, &)
        end
      end

      # Agent ids detected from installed ppm packages (psm agent: its key agent)
      class Agent < ::Anfs::Model::Base
        model "psm.agent",
              key: :agent,
              list: {
                method: "psm.agent.list",
                filters: %w[agent],
                options: %w[sort columns limit after offset pattern]
              },
              remove: {
                method: "psm.agent.remove",
                key: "agent",
                params: %w[dry_run yes agent]
              },
              scope: [],
              version: nil

        attributes(
          :agent
        )
      end

      # The commits that touched its records, newest first (psm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "psm.git.history",
              key: :commit,
              list: {
                method: "psm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "psm.git.history.show",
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
