# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The wim tool's records
    module Wim
      # The items of a document store: ITEM NAME KIND STATE PROGRESS UNIT TITLE (wim item: its key
      # id)
      class Item < ::Anfs::Model::Base
        model "wim.item",
              key: :id,
              list: {
                method: "wim.item.list",
                filters: %w[
                  id name kind state progress unit_id title path needs needs_line needs_at
                  blocked_by_ids blocks created_at closed_at priority tags repo_names merged
                  unmerged branches commits done_tasks_count tasks_count url blocked depth
                  unblocks_count version epic_id parent_id effective_epic_id rollup_count
                  rollup_done_count
                ],
                options: %w[
                  unblocked blocked_by up at store space sort columns limit after offset dir
                ]
              },
              show: {
                method: "wim.item.show",
                key: "ref",
                params: %w[url source store space yes ref]
              },
              create: {
                method: "wim.item.create",
                key: nil,
                params: %w[
                  kind unit state blocked_by needs body name field commit message trailer source
                  store space yes title
                ],
                fields: "field"
              },
              update: {
                method: "wim.item.update",
                key: "id",
                params: %w[
                  store no_commit message trailer note if space yes id assignment
                ],
                assignment: "assignment",
                if: "if"
              },
              scope: %w[store space],
              version: :version

        attributes(
          :blocked, :blocked_by_ids, :blocks, :branches, :closed_at, :commits, :created_at,
          :depth, :done_tasks_count, :effective_epic_id, :epic_id, :id, :kind, :merged, :name,
          :needs, :needs_at, :needs_line, :parent_id, :path, :priority, :progress, :repo_names,
          :rollup_count, :rollup_done_count, :state, :store, :tags, :tasks_count, :title,
          :unblocks_count, :unit_id, :unmerged, :url, :version, :attached_to, :backlinks, :body,
          :catalog, :children, :commit_log, :decision_ids, :decision_makers, :description,
          :documents, :features, :fields, :files, :frozen, :generated, :items, :justifies,
          :linked_from, :links_to, :refs, :sections, :status, :superseded_by, :superseded_ids,
          :type, :updated, :verified, :unit, :blocked_by, :message, :trailer, :source
        )

        # Make an item a plan: kind plan, and the plan's sections it lacks (wim.item.promote)
        def promote(**params, &)
          run_verb("wim.item.promote", "id", %w[store space], params, &)
        end

        # Record the person's review of an item: verified: {by, at} (wim.item.verify)
        def verify(**params, &)
          run_verb("wim.item.verify", "id", %w[store space], params, &)
        end

        # Items against their own rules: front matter, type, id, title, kind, state (wim.item.validate)
        def self.validate(**params, &) = client.call("wim.item.validate", wire(params), &)
      end

      # A unit's feature catalog, one row per feature in build order (wim feature: its key feature)
      class Feature < ::Anfs::Model::Base
        model "wim.feature",
              key: :feature,
              list: {
                method: "wim.feature.list",
                filters: %w[
                  item unit n priority state progress feature area slug what ref done deferred p
                  file line
                ],
                options: %w[source store space sort columns limit after offset unit_arg]
              },
              scope: [],
              version: nil

        attributes(
          :area, :deferred, :done, :feature, :file, :item, :line, :n, :p, :priority, :progress,
          :ref, :slug, :state, :unit, :what
        )
      end

      # The units' decisions, newest first: DECISION DATE STATUS UNIT TITLE (wim decision: its key
      # id)
      class Decision < ::Anfs::Model::Base
        model "wim.decision",
              key: :id,
              list: {
                method: "wim.decision.list",
                filters: %w[
                  id date status unit title ref kind path line by supersedes superseded_by
                ],
                options: %w[store space sort columns limit after offset dir]
              },
              scope: [],
              version: nil

        attributes(
          :by, :date, :id, :kind, :line, :path, :ref, :status, :superseded_by, :supersedes,
          :title, :unit
        )
      end

      # The units: UNIT STATE ITEMS OPEN DONE OBJECTIVE (wim unit: its key unit)
      class Unit < ::Anfs::Model::Base
        model "wim.unit",
              key: :unit,
              list: {
                method: "wim.unit.list",
                filters: %w[unit state items open done objective path url],
                options: %w[at store space sort columns limit after offset dir]
              },
              show: {
                method: "wim.unit.show",
                key: "unit",
                params: %w[store space yes unit]
              },
              scope: %w[store space],
              version: nil

        attributes(
          :done, :items, :objective, :open, :path, :state, :unit, :url, :item_ids, :tags, :title
        )

        # Rewrite each unit's generated list of its items (## Items) (wim.unit.render)
        def self.render(**params, &) = client.call("wim.unit.render", wire(params), &)

        # Units against their own rules: front matter, type, id, objective, state (wim.unit.validate)
        def validate(**params, &)
          run_verb("wim.unit.validate", "unit", [], params, &)
        end
      end

      # The commits that touched its records, newest first (wim git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "wim.git.history",
              key: :commit,
              list: {
                method: "wim.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "wim.git.history.show",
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
