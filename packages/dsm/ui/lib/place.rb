# frozen_string_literal: true

module DsmUi
  # A request's projects, a failed read, and the one it is about: [projects, failed, project]. In
  # an organisation (its stores only) the store its place reads (anfs-r569a: /anfs/items the root
  # space's, /anfs/technical/items technical's: its own, or the one above it it uses, as dsm store
  # show --space says), which the request keeps (carry's links); nothing in the request names
  # another. In Admin EVERY (no store: its pages are every store's, DsmUi::Admin), when there is one
  def self.context(plugin, request, scope = nil)
    org = org(scope)
    return admin_context(plugin) unless org

    id = space(scope) || org.name
    # the store the place reads (store show), read at once with the stores' two reads
    shown, (projects, failed) = concurrently(-> { place_shown(plugin, id) }, -> { projects(plugin, org.name) })
    project = place_store(plugin, projects, id, shown)
    request.env[PLACE_STORE] = project&.repo
    [projects, failed, project]
  end

  def self.admin_context(plugin)
    projects, failed = projects(plugin)
    [projects, failed, (EVERY unless projects.empty?)]
  end

  # The store space id reads (dsm store show --space: its own, else the nearest above it), among
  # projects; else the one of the nearest space up its path that names one
  def self.place_store(plugin, projects, id, shown = place_shown(plugin, id))
    repo = shown.ok? && shown.rows.respond_to?(:source) ? shown.rows.source&.id.to_s : ""
    found = projects.find { it.repo == repo } unless repo.empty?
    found || nearest_store(projects, id)
  end

  def self.place_shown(plugin, id) = plugin.read { it.dsm.store.show(space: id) }

  def self.nearest_store(projects, id)
    segments = id.split("/")
    segments.size.downto(1).each do |n|
      found = projects.find { it.space == segments.first(n).join("/") }
      return found if found
    end
    nil
  end

  # A record's page in Admin (scope the app answering it): the store it is in (its id's prefix's,
  # else the only store), whose page is Admin's only when that store has no space (none here to be
  # at); one that has one is redirected to its space's page, the request's query kept. nil: no store
  # (a 404)
  def self.admin_store(scope, projects, id = nil)
    repo = store_of_id(id)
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

  # Admin's pages (/admin/items, /admin/docs, /admin/register): every store's records together,
  # each row with its store (repo), so its links go to the record's own space's page
  # (/anfs/items/<id>); a record's own page is its space's, never Admin's
  module Admin
    # A row with its store's repo, as DsmUi.with_repo does for dsm list's (any row: a document, a notice)
    class Row < SimpleDelegator
      attr_reader :repo

      def initialize(row, repo)
        super(row)
        @repo = repo
      end
    end

    module_function

    # Every store's read (a block of plugin.read's, given the store's repo) as one result: its rows
    # together, each its store's (tag: how a row is given its repo); the first failure when none was read
    def combined(plugin, projects, tag: ->(row, repo) { Row.new(row, repo) }, &read)
      joined(projects.map { |project| [project, plugin.read { |anfs| read.call(anfs, project.repo) }] }, tag)
    end

    def joined(results, tag)
      read_ok = results.select { |_, result| result.ok? }
      return results.first&.last if read_ok.empty?

      # a paged read's rows (dsm search --limit: {rows, next_cursor})
      rows = read_ok.flat_map do |project, result|
        Array(DsmUi.page_rows(result.rows)).map { tag.call(it, project.repo) }
      end
      read_ok.first.last.with(rows:)
    end

    # Every store's items: each store's list as its own pages read it (DsmUi::Lists, kept by its
    # version), its own rows only (that list has the stores above it too: theirs are theirs)
    def list(plugin, projects)
      results = projects.map do |project|
        result = DsmUi::Lists.read(plugin, project)
        own = result.ok? ? Array(result.rows).select { [nil, project.name].include?(DsmUi.field(it, :store)) } : nil
        [project, own ? result.with(rows: own) : result]
      end
      joined(results, ->(row, repo) { DsmUi.with_repo(row, repo) })
    end
  end
end
