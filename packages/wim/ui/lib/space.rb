# frozen_string_literal: true

module WimUi
  # The work on a space's page (anfs-qen3r: anfs/ui's space_section, so the ui core knows nothing of
  # wim; anfs-rp3dk: the open items, the Records section's part that is wim's): the docs store the
  # space reads (dsm store show --space: its own, or the nearest up the tree; anfs-hgiui, the
  # space's dsm.stores is not wsm's), whose items are read as the Items pages read them (wim list
  # --store <store>). Nil for a space with no docs store; a store dsm does not list says so. The
  # store itself, its register and the notices in force are dsm's plugin's section (Docs store).
  module Space
    # What the section shows: the space, its docs store ({repository, from}: own or the space it is
    # inherited from), the store (a Project, nil when dsm does not list it) and its items (an
    # Anfs::Result, nil unread)
    Facts = Data.define(:space, :docs, :project, :list) do
      def open_items = Array(list&.rows).reject { Workflow.closed?(it.state) }
    end

    module_function

    def facts(plugin, space)
      id = space.space.to_s
      detail, stores = detail_and_stores(plugin, id)
      return unless (docs = docs_of(detail, id))

      project = stores.find { it.repo == docs["repository"] }
      return Facts.new(space: id, docs:, project: nil, list: nil) unless project

      Workflow.read!(plugin, [project.repo]) if plugin.respond_to?(:opts)

      Facts.new(space: id, docs:, project:, list: plugin.read(&WimUi.list_call(project.repo)))
    end

    # The store show of the space and every store (WimUi.projects), at once
    def detail_and_stores(plugin, id)
      WimUi.concurrently(-> { store_show(plugin, id) }, -> { WimUi.projects(plugin).first })
    end

    # The space's store show, kept as a read is and its failure too: a space with no docs store (an
    # organisation's root, often) is said so by dsm in about 3 s, and every page showing the space
    # asked again (the organisation's Home, 3.5 s a load; dill anfs-l3ntf)
    def store_show(plugin, id)
      plugin.cached([:store_show, id], Anfs::ReadCache::READ_TTL) { plugin.read { it.dsm.store.show(space: id) } }
    end

    # The store the space reads (store show's source.id), and whose it is: own, else its space's
    def docs_of(detail, id)
      return unless detail.ok?

      row = detail.rows
      repo = row.source&.id.to_s
      return if repo.empty?

      { "repository" => repo, "from" => row.space == id ? "own" : row.space.to_s }
    end
  end
end
