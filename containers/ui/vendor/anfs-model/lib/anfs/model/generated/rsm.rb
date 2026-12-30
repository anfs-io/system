# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The rsm tool's records
    module Rsm
      # The report definitions in the sources (rsm definition: its key definition)
      class Definition < ::Anfs::Model::Base
        model "rsm.definition",
              key: :definition,
              list: {
                method: "rsm.definition.list",
                filters: %w[definition audience description path shadowed],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "rsm.definition.show",
                key: "definition",
                params: %w[yes definition]
              },
              scope: [],
              version: nil

        attributes(
          :audience, :definition, :description, :path, :shadowed, :appendix, :checks, :reads,
          :severity, :shadows, :since, :source, :title, :waits
        )

        # Report definitions against their rules: those named, or every one (rsm.definition.validate)
        def validate(**params, &)
          run_verb("rsm.definition.validate", "definition", [], params, &)
        end
      end

      # The reports a space runs: ENTRY DEFINITION AUDIENCE READS LAST (rsm entry: its key entry)
      class Entry < ::Anfs::Model::Base
        model "rsm.entry",
              key: :entry,
              list: {
                method: "rsm.entry.list",
                filters: %w[
                  entry definition audience reads last last_report repos subspaces schedule
                ],
                options: %w[store space sort columns limit after offset pattern]
              },
              scope: [],
              version: nil

        attributes(
          :audience, :definition, :entry, :last, :last_report, :reads, :repos, :schedule,
          :subspaces
        )
      end

      # The commits that touched its records, newest first (rsm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "rsm.git.history",
              key: :commit,
              list: {
                method: "rsm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "rsm.git.history.show",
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
