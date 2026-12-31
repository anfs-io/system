# frozen_string_literal: true

module WimUi
  # A store's list, read again only when the store's version moved (dsm count's version: the commit
  # its index was built from and a hash of what differs from it): the page's list is wim list --up,
  # 0.8 s and half a megabyte for a store of 700 items, and a store changes far less often than a
  # page is asked for. This keeps one while the version is the one it was read at, and reads it
  # again when it moves, asked of wim now (Plugin#read_now: the ui's cached read could answer with
  # the old version's list), never by forgetting what the ui read of every other tool: that made
  # every agent's commit to a store a cold ui, a space's page 10-30 s under load (harvest,
  # anfs-qypns).
  module Lists
    Kept = Data.define(:version, :result)
    LOCK = Mutex.new
    KEPT = {} # rubocop:disable Style/MutableConstant

    module_function

    # The result of wim list for the project's store and the stores above it (a plain read when the
    # store has stores above it, whose versions this does not see, or when it has no version)
    # Nothing kept yet (the ui's first read of it): the version and the list read at once
    def read(plugin, project)
      return fetch(plugin, project) unless project.above.empty?

      kept = LOCK.synchronize { KEPT[project.repo] }
      return first(plugin, project) unless kept

      version = Counts.version(plugin, project)
      return fetch(plugin, project) unless version
      return kept.result if kept.version == version

      fetch_now(plugin, project).tap { keep(project, version, it) }
    end

    # The first read: the version and the list at once, kept at that version (none: not kept)
    def first(plugin, project)
      version, result = WimUi.concurrently(-> { Counts.version(plugin, project) }, -> { fetch_now(plugin, project) })
      result.tap { keep(project, version, it) if version }
    end

    def keep(project, version, result)
      LOCK.synchronize { KEPT[project.repo] = Kept.new(version, result) } if result.ok?
    end

    def fetch(plugin, project) = plugin.read(&list(project))

    # The list asked of wim now, kept here by its version rather than by the ui's read
    def fetch_now(plugin, project) = plugin.read_now(&list(project))

    def list(project) = ->(anfs) { anfs.wim.item.list(store: project.repo, up: true) }

    def forget = LOCK.synchronize { KEPT.clear }
  end
end
