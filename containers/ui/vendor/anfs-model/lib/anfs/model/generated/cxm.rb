# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The cxm tool's records
    module Cxm
      # The spaces with a cxm.context: SPACE SCHEDULE LAST DUE RECORD (cxm context: its key space)
      class Context < ::Anfs::Model::Base
        model "cxm.context",
              key: :space,
              list: {
                method: "cxm.context.list",
                filters: %w[space schedule last due record dir store context],
                options: %w[sort columns limit after offset pattern]
              },
              show: {
                method: "cxm.context.show",
                key: "space",
                params: %w[yes space]
              },
              create: {
                method: "cxm.context.create",
                key: "space",
                params: %w[schedule commit no_commit yes space],
                fields: nil
              },
              scope: [],
              version: nil

        attributes(
          :context, :dir, :due, :last, :record, :schedule, :space, :store
        )

        # The path of a space's CONTEXT.md (--record: its latest record) (cxm.context.path)
        def path(**params, &)
          run_verb("cxm.context.path", "space", [], params, &)
        end

        # Gather a space's facts; a record and CONTEXT.md when they changed (cxm.context.gather)
        def gather(**params, &)
          run_verb("cxm.context.gather", "space", [], params, &)
        end

        # Write CONTEXT.md from the latest record, when it differs (cxm.context.render)
        def render(**params, &)
          run_verb("cxm.context.render", "space", [], params, &)
        end

        # Spaces' cxm.context against what cxm reads (cxm.context.validate)
        def validate(**params, &)
          run_verb("cxm.context.validate", "space", [], params, &)
        end
      end

      # A space's records: RECORD DATE SUMMARY (cxm record: its key id)
      class Record < ::Anfs::Model::Base
        model "cxm.record",
              key: :id,
              list: {
                method: "cxm.record.list",
                filters: %w[
                  id date summary_by type kind title description created_at item_ids generated
                  verified tags refs space_id window space store definition digest summary facts
                  file
                ],
                options: %w[sort columns limit after offset space_arg]
              },
              scope: [],
              version: nil

        attributes(
          :created_at, :date, :definition, :description, :digest, :facts, :file, :generated, :id,
          :item_ids, :kind, :refs, :space, :space_id, :store, :summary, :summary_by, :tags,
          :title, :type, :verified, :window
        )

        # Spaces' records against Quire's rules for their kind (cxm.record.validate)
        def self.validate(**params, &) = client.call("cxm.record.validate", wire(params), &)
      end

      # The commits that touched its records, newest first (cxm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "cxm.git.history",
              key: :commit,
              list: {
                method: "cxm.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "cxm.git.history.show",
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
