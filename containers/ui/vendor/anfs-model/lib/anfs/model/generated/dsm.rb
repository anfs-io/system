# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The dsm tool's records
    module Dsm
      # A document store's items: ITEM NAME KIND STATE PROGRESS UNIT TITLE (dsm item: its key id)
      class Item < ::Anfs::Model::Base
        model "dsm.item",
              key: :id,
              list: {
                method: "dsm.item.list",
                filters: %w[
                  id name kind state progress unit_id title type epic_id parent_id blocked_by_ids
                  external_blocked_by needs created_at closed_at repo_names objective priority refs
                  generated verified tags status path needs_line needs_at blocks merged unmerged
                  branches commits done_tasks_count tasks_count url blocked depth unblocks_count
                  version effective_epic_id rollup_count rollup_done_count
                ],
                options: %w[
                  unblocked blocked_by up at store space sort columns limit after offset dir
                ]
              },
              show: {
                method: "dsm.item.show",
                key: "ref",
                params: %w[url source store space yes ref]
              },
              create: {
                method: "dsm.item.create",
                key: nil,
                params: %w[
                  kind from unit state blocked_by needs body name field commit message trailer
                  source store space yes title
                ],
                fields: "field"
              },
              update: {
                method: "dsm.item.update",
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
          :depth, :done_tasks_count, :effective_epic_id, :epic_id, :external_blocked_by,
          :generated, :id, :kind, :merged, :name, :needs, :needs_at, :needs_line, :objective,
          :parent_id, :path, :priority, :progress, :refs, :repo_names, :rollup_count,
          :rollup_done_count, :state, :status, :store, :tags, :tasks_count, :title, :type,
          :unblocks_count, :unit_id, :unmerged, :url, :verified, :version, :attached_to,
          :backlinks, :body, :catalog, :children, :commit_log, :decision_ids, :decision_makers,
          :description, :documents, :features, :fields, :files, :frozen, :items, :justifies,
          :linked_from, :links_to, :sections, :superseded_by, :superseded_ids, :updated, :from,
          :unit, :blocked_by, :message, :trailer, :source
        )

        # Close an item: its workflow's done state, or dropped with --drop (dsm.item.close)
        def close(**params, &)
          run_verb("dsm.item.close", "id", %w[store space], params, &)
        end

        # Items against their own rules: front matter, type, id, title, kind, state (dsm.item.validate)
        def self.validate(**params, &) = client.call("dsm.item.validate", wire(params), &)
      end

      # The store's documents: DOCUMENT KIND DATE STATUS UNIT TITLE (dsm document: its key id)
      class Document < ::Anfs::Model::Base
        model "dsm.document",
              key: :id,
              list: {
                method: "dsm.document.list",
                filters: %w[
                  path kind date status unit_id title created_at description item_ids attached_to
                  attached_kind decision_ids superseded_ids superseded_by justifies linked_from
                  updated generated verified tags typed frozen file url fields id state items open
                  done objective type name refs item_id n priority progress area slug what ref
                  deferred p line by supersedes part_id
                ],
                options: %w[
                  all front_matter at store space sort columns limit after offset dir
                ]
              },
              show: {
                method: "dsm.document.show",
                key: "ref",
                params: %w[url front_matter source store space yes ref]
              },
              create: {
                method: "dsm.document.create",
                key: nil,
                params: %w[
                  kind attach from name replace dry_run commit message trailer unit items
                  description source store space yes title
                ],
                fields: nil
              },
              update: {
                method: "dsm.document.update",
                key: "ref",
                params: %w[
                  store no_commit message trailer note if items space yes ref assignment
                ],
                assignment: "assignment",
                if: "if"
              },
              scope: %w[front_matter store space],
              version: :version

        attributes(
          :area, :attached_kind, :attached_to, :by, :created_at, :date, :decision_ids, :deferred,
          :description, :done, :fields, :file, :frozen, :generated, :id, :item_id, :item_ids,
          :items, :justifies, :kind, :line, :linked_from, :n, :name, :objective, :open, :p,
          :part_id, :path, :priority, :progress, :ref, :refs, :slug, :state, :status,
          :superseded_by, :superseded_ids, :supersedes, :tags, :title, :type, :typed, :unit_id,
          :updated, :url, :verified, :what, :backlinks, :blob, :body, :branches, :commit,
          :commit_log, :decision_makers, :documents, :files, :links_to, :sections, :version,
          :attach, :from, :replace, :message, :trailer, :unit, :source
        )

        # Rewrite the documents' generated parts: each unit's list of its items (dsm.document.render)
        def self.render(**params, &) = client.call("dsm.document.render", wire(params), &)

        # Its docs against their rules: those named, or every one (dsm.document.validate)
        def self.validate(**params, &) = client.call("dsm.document.validate", wire(params), &)
      end

      # The ADRs, newest first: DECISION DATE STATUS UNIT TITLE (dsm decision: its key id)
      class Decision < ::Anfs::Model::Base
        model "dsm.decision",
              key: :id,
              list: {
                method: "dsm.decision.list",
                filters: %w[
                  id date status unit_id title ref kind path line by supersedes superseded_by
                  justifies
                ],
                options: %w[store space sort columns limit after offset dir]
              },
              scope: [],
              version: nil

        attributes(
          :by, :date, :id, :justifies, :kind, :line, :path, :ref, :status, :superseded_by,
          :supersedes, :title, :unit_id
        )
      end

      # The records of the types dsm keeps: RECORD TYPE NAME TITLE (dsm record: its key id)
      class Record < ::Anfs::Model::Base
        model "dsm.record",
              key: :id,
              list: {
                method: "dsm.record.list",
                filters: %w[
                  id type name title path url fields markers done_tasks_count tasks_count links
                  commit blob file body git text files
                ],
                options: %w[
                  sql view where keys up at store space sort columns limit after offset dir
                ]
              },
              show: {
                method: "dsm.record.show",
                key: "ref",
                params: %w[text url front_matter up source store space yes ref]
              },
              create: {
                method: "dsm.record.create",
                key: nil,
                params: %w[
                  type from body_from slug name words commit message items trailer source store
                  space yes assignment
                ],
                fields: nil
              },
              update: {
                method: "dsm.record.update",
                key: "ref",
                params: %w[
                  from no_refresh body_from if words commit message items trailer source store space
                  yes ref assignment
                ],
                assignment: "assignment",
                if: "if"
              },
              scope: %w[up store space],
              version: :blob

        attributes(
          :blob, :body, :commit, :done_tasks_count, :fields, :file, :files, :git, :id, :links,
          :markers, :name, :path, :store, :tasks_count, :text, :title, :type, :url, :attached_to,
          :backlinks, :branches, :commit_log, :created_at, :decision_ids, :decision_makers,
          :description, :documents, :frozen, :generated, :item_ids, :justifies, :kind,
          :linked_from, :links_to, :refs, :sections, :status, :superseded_by, :superseded_ids,
          :tags, :unit_id, :updated, :verified, :version, :from, :body_from, :slug, :words,
          :message, :items, :trailer, :source
        )

        # Where references are: REF STATUS STORE RECORD TYPE (dsm.record.resolve)
        def self.resolve(**params, &) = client.call("dsm.record.resolve", wire(params), &)

        # Commit records in one commit, a Dsm-Item: per item (dsm.record.commit)
        def commit(**params, &)
          run_verb("dsm.record.commit", "ref", %w[store space], params, &)
        end

        # Ask the person questions about a record, answered beside it in the ui (dsm.record.ask)
        def ask(**params, &)
          run_verb("dsm.record.ask", "id", %w[store space], params, &)
        end

        # Answer a record's question: the one write path, the ui's and yours (dsm.record.answer)
        def answer(**params, &)
          run_verb("dsm.record.answer", "id", %w[store space], params, &)
        end

        # Wait until a record's questions are answered (dsm.record.wait)
        def wait(**params, &)
          run_verb("dsm.record.wait", "id", %w[store space], params, &)
        end
      end

      # The register, in order: NOTICE STATE DATE POSTED_BY ROLE STATUS TITLE (dsm notice: its key
      # id)
      class Notice < ::Anfs::Model::Base
        model "dsm.notice",
              key: :id,
              list: {
                method: "dsm.notice.list",
                filters: %w[
                  id state date poster_id role status title summary posted_at audience
                  responsible_ids consulted_ids informed_ids comments_due_on expires_on
                  superseded_id superseded_by document visible owed pending written path url asker
                  register
                ],
                options: %w[store in_force space sort columns limit after offset pattern]
              },
              show: {
                method: "dsm.notice.show",
                key: "id",
                params: %w[store url space yes id]
              },
              scope: %w[store space],
              version: nil

        attributes(
          :asker, :audience, :comments_due_on, :consulted_ids, :date, :document, :expires_on, :id,
          :in_force, :informed_ids, :owed, :path, :pending, :posted_at, :poster_id, :register,
          :responsible_ids, :role, :state, :status, :summary, :superseded_by, :superseded_id,
          :title, :url, :visible, :written
        )

        # Post a notice to the register: what everyone is expected to know (dsm.notice.post)
        def self.post(**params, &) = client.call("dsm.notice.post", wire(params), &)

        # Respond to a notice as a Responsible or Consulted space (dsm.notice.respond)
        def respond(**params, &)
          run_verb("dsm.notice.respond", "id", %w[store space], params, &)
        end

        # Make a proposal final: in force from now (dsm.notice.finalize)
        def finalize(**params, &)
          run_verb("dsm.notice.finalize", "id", %w[store space], params, &)
        end

        # Withdraw a notice: out of force, kept in the register (dsm.notice.withdraw)
        def withdraw(**params, &)
          run_verb("dsm.notice.withdraw", "id", %w[store space], params, &)
        end

        # Its register against their rules: those named, or every one (dsm.notice.validate)
        def self.validate(**params, &) = client.call("dsm.notice.validate", wire(params), &)
      end

      # The document stores: STORE SPACE KIND SOURCE REPOS (dsm store: its key store)
      class Store < ::Anfs::Model::Base
        model "dsm.store",
              key: :store,
              list: {
                method: "dsm.store.list",
                filters: %w[
                  space kind source repos id file settings source_id prefix ids deprecated up above
                  spaces format rules
                ],
                options: %w[store sort columns limit after offset pattern]
              },
              show: {
                method: "dsm.store.show",
                key: "store",
                params: %w[path space yes store]
              },
              create: {
                method: "dsm.store.create",
                key: nil,
                params: %w[
                  url prefix license schemas item trailer dry_run yes space repo
                ],
                fields: nil
              },
              scope: [],
              version: nil

        attributes(
          :above, :deprecated, :file, :format, :id, :ids, :kind, :prefix, :repos, :rules,
          :settings, :source, :source_id, :space, :spaces, :store, :up, :adr, :docs, :for_space,
          :id_pattern, :planned, :priorities, :register, :unresolved, :url, :license, :schemas,
          :item, :trailer, :repo
        )

        # Print a document store's directory (dsm.store.path)
        def path(**params, &)
          run_verb("dsm.store.path", "store", [], params, &)
        end

        # Go to a document store's directory; none: the current directory's (dsm.store.cd)
        def cd(**params, &)
          run_verb("dsm.store.cd", "store", [], params, &)
        end
      end

      # The commits that touched its records, newest first (dsm git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "dsm.git.history",
              key: :commit,
              list: {
                method: "dsm.git.history.list",
                filters: %w[repository commit date items subject sha time author files],
                options: %w[
                  source store space rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "dsm.git.history.show",
                key: "commit",
                params: %w[source store space yes commit]
              },
              scope: %w[source store space],
              version: nil

        attributes(
          :author, :commit, :date, :files, :items, :repository, :sha, :store, :subject, :time,
          :body, :records, :trailers
        )
      end

      # The branches of the store's repos: REPOSITORY BRANCH COMMIT RECORDS UNMERGED (dsm git
      # branch: its key branch)
      class GitBranch < ::Anfs::Model::Base
        model "dsm.git.branch",
              key: :branch,
              list: {
                method: "dsm.git.branch.list",
                filters: %w[repository branch commit records unmerged sha],
                options: %w[source store space sort columns limit after offset id]
              },
              scope: [],
              version: nil

        attributes(
          :branch, :commit, :records, :repository, :sha, :unmerged
        )
      end
    end
  end
end
