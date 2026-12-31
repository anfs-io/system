# frozen_string_literal: true

module DsmUi
  # The docs store on a space's page (anfs-qen3r: anfs/ui's space_section, so the ui core knows
  # nothing of dsm): the docs store the space reads (dsm store show --space: its own, or the nearest
  # up the tree; anfs-hgiui, the space's dsm.stores is not wsm's), its register, and the notices in
  # force for the space (dsm notice list --space <space> --in-force). Nil for a space with no docs
  # store; a store dsm does not list says so. Its open items are wim's plugin's section (Work:
  # anfs-rp3dk).
  module Space
    # What the section shows: the space, its docs store ({repository, from}: own or the space it is
    # inherited from), the store (a Project, nil when dsm does not list it), its detail (store
    # show) and the notices in force (an Anfs::Result, nil unread)
    Facts = Data.define(:space, :docs, :project, :detail, :notices) do
      def in_force = notices&.ok? ? Array(notices.rows).select(&:in_force) : []
    end

    module_function

    def facts(plugin, space)
      id = space.space.to_s
      detail, stores = detail_and_stores(plugin, id)
      return unless (docs = docs_of(detail, id))

      project = stores.find { it.repo == docs["repository"] }
      return Facts.new(space: id, docs:, project: nil, detail:, notices: nil) unless project

      Facts.new(space: id, docs:, project:, detail:, notices: notices(plugin, id))
    end

    # The notices in force for the space, kept as a read is and its failure too (as store_show's):
    # a space whose tree's top keeps no register (anfs/technical: anfs's root has no store) is said
    # so by dsm, which anfsd never keeps, and every page of the space asked again (harvest,
    # anfs-qypns)
    def notices(plugin, id)
      plugin.cached([:notices, id], Anfs::ReadCache::READ_TTL) do
        plugin.read { it.dsm.notice.list(space: id, in_force: true) }
      end
    end

    # The store show of the space and every store (DsmUi.projects), at once
    def detail_and_stores(plugin, id)
      DsmUi.concurrently(-> { store_show(plugin, id) }, -> { DsmUi.projects(plugin).first })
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
