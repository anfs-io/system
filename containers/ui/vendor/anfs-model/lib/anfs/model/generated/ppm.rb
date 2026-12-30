# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The ppm tool's records
    module Ppm
      # Available packages, and the version installed (ppm package: its key package)
      class Package < ::Anfs::Model::Base
        model "ppm.package",
              key: :package,
              list: {
                method: "ppm.package.list",
                filters: %w[
                  package status version latest description categories by value title dir
                ],
                options: %w[all meta sort columns limit after offset pattern]
              },
              show: {
                method: "ppm.package.show",
                key: "package",
                params: %w[files yes package]
              },
              remove: {
                method: "ppm.package.remove",
                key: "installed",
                params: %w[force dry_run by yes installed]
              },
              scope: [],
              version: :version

        attributes(
          :by, :categories, :description, :dir, :latest, :meta, :package, :status, :title, :value,
          :version, :brew, :cask, :config_only, :dependencies, :files, :installed_version, :kinds,
          :manifest_errors, :placed, :platforms, :questions, :scripts, :source_version, :stowed,
          :system, :upgraded
        )

        # Install packages and their dependencies (ppm.package.install)
        def self.install(**params, &) = client.call("ppm.package.install", wire(params), &)

        # Bring what the installed packages brought in up to date (ppm.package.upgrade)
        def upgrade(**params, &)
          run_verb("ppm.package.upgrade", "installed", [], params, &)
        end

        # Remove the packages nobody asks for any more (ppm.package.prune)
        def self.prune(**params, &) = client.call("ppm.package.prune", wire(params), &)

        # Print a package's directory; none: the sources' directory (ppm.package.path)
        def path(**params, &)
          run_verb("ppm.package.path", "package", [], params, &)
        end

        # Go to a package's directory; none: the sources' directory (ppm.package.cd)
        def cd(**params, &)
          run_verb("ppm.package.cd", "package", [], params, &)
        end

        # Move a package to another source, with its history (ppm.package.move)
        def move(**params, &)
          run_verb("ppm.package.move", "package", [], params, &)
        end

        # Packages against their rules: the manifest, the layer, no depends cycle (ppm.package.validate)
        def validate(**params, &)
          run_verb("ppm.package.validate", "package", [], params, &)
        end
      end

      # The software the installed packages bring in, and what waits (ppm software: its key
      # software)
      class Software < ::Anfs::Model::Base
        model "ppm.software",
              key: :software,
              list: {
                method: "ppm.software.list",
                filters: %w[software status kind version latest packages by_ppm],
                options: %w[greedy sort columns limit after offset pattern]
              },
              scope: [],
              version: :version

        attributes(
          :by_ppm, :kind, :latest, :packages, :software, :status, :version
        )
      end

      # Each category, with its number of packages (ppm category: its key category)
      class Category < ::Anfs::Model::Base
        model "ppm.category",
              key: :category,
              list: {
                method: "ppm.category.list",
                filters: %w[category packages],
                options: %w[sort columns limit after offset pattern]
              },
              scope: [],
              version: nil

        attributes(
          :category, :packages
        )
      end

      # The commits that touched its records, newest first (ppm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "ppm.git.history",
              key: :commit,
              list: {
                method: "ppm.git.history.list",
                filters: %w[
                  commit date author subject records versions was sha time trailers files
                ],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "ppm.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :versions,
          :was, :body
        )
      end
    end
  end
end
