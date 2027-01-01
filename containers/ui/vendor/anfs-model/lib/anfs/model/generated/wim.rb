# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The wim tool's records
    module Wim
      # A document store's records: ITEM NAME KIND STATE PROGRESS UNIT TITLE (wim item: its key id)
      class Item < ::Anfs::Model::Base
        model "wim.item",
              key: :id,
              list: {
                method: "wim.item.list",
                filters: %w[
                  id name kind state progress unit_id title type epic_id parent_id blocked_by_ids
                  external_blocked_by needs created_at closed_at repo_names objective priority refs
                  generated verified tags status path needs_line needs_at blocks merged unmerged
                  branches commits done_tasks_count tasks_count url blocked depth unblocks_count
                  version effective_epic_id rollup_count rollup_done_count items open done
                  description item_id n area item_ids slug what ref deferred p line date by
                  supersedes superseded_by part_id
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
                  kind from unit state blocked_by needs body name field commit message trailer
                  source store space yes title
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
          :area, :blocked, :blocked_by_ids, :blocks, :branches, :by, :closed_at, :commits,
          :created_at, :date, :deferred, :depth, :description, :done, :done_tasks_count,
          :effective_epic_id, :epic_id, :external_blocked_by, :generated, :id, :item_id,
          :item_ids, :items, :kind, :line, :merged, :n, :name, :needs, :needs_at, :needs_line,
          :objective, :open, :p, :parent_id, :part_id, :path, :priority, :progress, :ref, :refs,
          :repo_names, :rollup_count, :rollup_done_count, :slug, :state, :status, :store,
          :superseded_by, :supersedes, :tags, :tasks_count, :title, :type, :unblocks_count,
          :unit_id, :unmerged, :url, :verified, :version, :what, :attached_to, :backlinks, :body,
          :catalog, :children, :commit_log, :decision_ids, :decision_makers, :documents,
          :features, :fields, :files, :frozen, :justifies, :linked_from, :links_to, :sections,
          :superseded_ids, :updated, :from, :unit, :blocked_by, :message, :trailer, :source
        )

        # Items against their own rules: front matter, type, id, title, kind, state (wim.item.validate)
        def self.validate(**params, &) = client.call("wim.item.validate", wire(params), &)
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
