# frozen_string_literal: true

module WimUi
  # A request's projects, a failed read, and the one it is about: [projects, failed, project]. In
  # an organisation (its stores only) the store its place reads (anfs-r569a: /anfs/items the root
  # space's, /anfs/technical/items technical's: its own, or the one above it it uses, as dsm store
  # show --space says), which the request keeps (carry's links); nothing in the request names
  # another. In Admin EVERY (no store: its pages are every store's, WimUi::Admin), when there is one
  def self.context(plugin, request, scope = nil)
    org = org(scope)
    return admin_context(plugin, scope) unless org

    id = space(scope) || org.name
    projects, failed = projects(plugin, org.name)
    project = place_store(projects, id)
    request.env[PLACE_STORE] = project&.repo
    learn!(scope, project, projects)
    [projects, failed, project]
  end

  def self.admin_context(plugin, scope = nil)
    projects, failed = projects(plugin)
    project = (EVERY unless projects.empty?)
    learn!(scope, project, projects)
    [projects, failed, project]
  end

  # The workflows of the stores a page lists read (their item types: Workflow), once each
  def self.learn!(scope, project, projects)
    Workflow.read!(scope, Models.stores(project, projects)) if scope && project
  end

  # The store space id reads, among projects: the one whose spaces name it (dsm store list's: what
  # dsm store show --space says, its own, else the nearest above it, with no call of its own: a
  # space that reads none, the root of an organisation that keeps its store below, was a failed
  # store show of seconds on every page, anfs-q78qb); else the one of the nearest space up its path
  # that names one; else the only store of the spaces below it (an organisation whose root space
  # keeps none: /anfs/items, its one store in anfs/technical)
  def self.place_store(projects, id)
    projects.find { it.spaces.include?(id) } || nearest_store(projects, id) || below_store(projects, id)
  end

  # The one store of the spaces below space id; nil when they have none, or several (which of them
  # the page is is not the ui's to choose)
  def self.below_store(projects, id)
    below = projects.select { it.space.to_s.start_with?("#{id}/") }
    below.first if below.one?
  end

  def self.nearest_store(projects, id)
    segments = id.split("/")
    segments.size.downto(1).each do |n|
      found = projects.find { it.space == segments.first(n).join("/") }
      return found if found
    end
    nil
  end

  # A record's page in Admin (scope the app answering it): the store it is in (the one that has its
  # id, else the only store), whose page is Admin's only when that store has no space (none here to be
  # at); one that has one is redirected to its space's page, the request's query kept. nil: no store
  # (a 404)
  def self.admin_store(scope, projects, id = nil)
    repo = store_of_id(id, scope)
    store = repo ? projects.find { it.repo == repo } : (projects.first if projects.one?)
    space = store && addressable_space(scope, store.repo)
    scope.request.env[PLACE_STORE] = store&.repo
    redirect_to_space(scope, space) if space
    store
  end

  # The request again at space's path (/admin/items/x?back=... as /rws/items/x?back=...)
  def self.redirect_to_space(scope, space)
    request = scope.request
    query = request.query_string.to_s
    request.redirect("/#{space}#{bare(scope, request.path)}#{"?#{query}" unless query.empty?}")
  end

  # Admin's project: every store's, none of them (its repo nil: a write in Admin names no store, 422)
  EVERY = Project.new(name: "every", repo: nil, source: nil, space: "Every space")

  # Admin's pages (/admin/items, /admin/units): every store's items together, each row with its
  # store (repo), so its links go to the item's own space's page (/anfs/items/<id>); an item's own
  # page is its space's, never Admin's
  module Admin
    module_function

    # Every store's read as one result: its rows together, each its store's (tag: how a row is
    # given its repo); the first failure when none was read
    def joined(results, tag)
      read_ok = results.select { |_, result| result.ok? }
      return results.first&.last if read_ok.empty?

      # a paged read's rows (wim list --limit: the SDK's Page)
      rows = read_ok.flat_map do |project, result|
        Array(WimUi.page_rows(result.rows)).map { tag.call(it, project.repo) }
      end
      read_ok.first.last.with(rows:)
    end

    # Every store's items: each store's list as its own pages read it (WimUi::Lists, kept by its
    # version), its own rows only (that list has the stores above it too: theirs are theirs)
    def list(plugin, projects)
      results = projects.map do |project|
        result = WimUi::Lists.read(plugin, project)
        own = result.ok? ? Array(result.rows).select { [nil, project.name].include?(WimUi.field(it, :store)) } : nil
        [project, own ? result.with(rows: own) : result]
      end
      joined(results, ->(row, repo) { WimUi.with_repo(row, repo) })
    end
  end
end
