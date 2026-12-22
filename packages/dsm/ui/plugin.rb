# frozen_string_literal: true

# dsm's records pages in anfs-ui (anfs-skck, anfs-xhlj, anfs-hgiui): a Linear-like front end on a
# docs store's items, for people who don't work in chat; the ui's Work place. Read with the Ruby
# SDK's typed methods (plugin.read { it.dsm.list(repo:) }: dsm.list, dsm.show, ... through anfs
# rpc; dsm's package.yml opens it, meta: {rpc: true}; its cli_cmd --grant read are the reads, the rest
# writes); written only by dsm.state, dsm.set, dsm.answer and dsm.notice.respond as the ui's jobs
# (an action's typed call), and only by a viewer who may
# act (the ui's may_act?: this machine, unless ANFS_UI_REMOTE_ACTIONS=1): elsewhere the pages read
# only, and say so. The project (a docs store) is, in an organisation, the one the page's space
# reads (anfs-r569a: /<org>/<space path>/items; DsmUi.context), its links naming none; in Admin a
# setting per browser (a cookie, or ?repo=<id>, which every link of the page then carries), the
# first docs store wsm knows the source of by default; ?repo= an override in both. Waiting on
# you is every project's. A unit is its own top-level resource (/units/<unit>: its objective, its
# items, its feature catalog in build order, its documents; anfs-n5llj), as the documents are
# (/docs, /docs/decisions, /docs/<path>: dsm doc, decision and show <path>, format 2.1;
# anfs-v19zc): the plugin's branches (anfs/ui's
# Anfs::Plugin#branch). Ids, units and documents' paths are Roda's named matchers (:item_id, :unit,
# :doc_path) and every URL is one of Roda's paths (item_path, unit_path, ...), both defined here
# once (anfs/ui 0.16's matcher and path: the standard "Roda apps"). A write is the verb on the
# resource: PATCH /items/:id with state= or priority=, run as the ui's job (plugin_act: same
# origin, the CSRF token, may act).
#
# The list and the board are filtered here, over the one list read (lib/filters.rb: the declared
# filters, the URL is the view), not by passing dsm list its flags: dsm list reads the
# source's index (anfs-adru2: brought current first, 0.2 s for 588 items) whatever the filter, the
# bar's choices and counts need every item anyway, and one read, kept and served stale while it is
# read again (the ui's Anfs::Plugin#read), serves the list, the board, Home and every filter change.
# The index is dsm's, on the host: this container never opens it (SQLite over a macOS bind mount
# has no locking shared with the host's writer).
# What the list does not show by default (done and dropped) is not rendered: it is a link away.
# The list is paged here too (anfs-i1rk: the ui's Anfs::Pager over the filtered list), not by dsm:
# dsm list has no limit or offset, and paging there would save nothing: the bar's counts and the
# groups need every item whole.
require_relative "lib/dsm_ui"

# Its entries in the ui's rail (anfs/ui 0.25, anfs-nqwgb): Items and Documents in Work, each with its
# pages as its tree; the count (what waits on you) is the ui's Work count and the phone's Work.
Anfs::Plugin.define("items", label: "Items") do
  nav "Items", "/items", section: :work, icon: :work do
    nav "Board", "/items/board"
    nav "Waiting on you", "/items/waiting", count: -> { DsmUi::Counts.total(self, "waiting") }
    # Every project's open questions (anfs-nvjor: dsm question; the inbox)
    nav "Questions", "/items/questions", count: -> { DsmUi::Counts.total(self, "questions") }
    # dsm search over the store and those above it (anfs-yntw1, anfs-hw0r8)
    nav "Search", "/items/search"
  end
  # The top bar's search box (anfs/ui 0.31's search; an older ui has none): its words to the page
  search "/items/search", label: "Search items and documents" if respond_to?(:search)
  nav "Documents", "/docs", section: :work, icon: :docs do
    nav "Decisions", "/docs/decisions"
  end
  # The register (anfs-zil8n: dsm notice): what the organisation is expected to know; the count,
  # what the stores' spaces owe a response or an action (a megaphone, Lucide's)
  nav "Register", "/register", section: :work, icon: ["m3 11 18-5v12L3 14v-3z", "M11.6 16.8a3 3 0 1 1-5.8-1.6"],
                               count: -> { DsmUi::Counts.total(self, "notices") }

  # The docs store on a space's page (anfs/ui 0.33's space_section, anfs-qen3r; an older ui has none):
  # the store the space reads (dsm store show --space), its register, its open items, the notices in
  # force, links to Items, Register and Search on it. The guard is the workflow's, not the store's.
  # None for a space with no docs store, here or above.
  if respond_to?(:space_section)
    space_section("Records") do |space|
      facts = DsmUi::Space.facts(self, space)
      Views::Items::SpaceSection.new(facts:) if facts
    end
  end

  matcher :item_id, /(#{DsmUi::ID_PATTERN})/
  matcher :unit, /(#{DsmUi::UNIT_PATTERN})/
  matcher :doc_path, /(#{DsmUi::DOC_PATTERN})/
  # Every link carries the project the request named (?repo=; DsmUi.carry, anfs-mvlf2): repo:
  # names another, repo: false none (a list's own base path, to which its view adds the query)
  path(:items) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/items", query), repo) }
  path(:board) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/items/board", query), repo) }
  path(:search) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/items/search", query), repo) }
  path(:item) { |id, repo: nil| DsmUi.carry(self, "/items/#{id}", repo) }
  path(:answers) { |id, repo: nil| DsmUi.carry(self, "/items/#{id}/answers", repo) }
  path(:unit) { |unit, repo: nil| DsmUi.carry(self, "/units/#{unit}", repo) }
  path(:docs) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs", query), repo) }
  path(:decisions) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs/decisions", query), repo) }
  path(:doc) { |path, repo: nil| DsmUi.carry(self, "/docs/#{path}", repo) }
  path(:register) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/register", query), repo) }
  path(:notice) { |id, repo: nil| DsmUi.carry(self, "/register/#{id}", repo) }
  path(:responses) { |id, repo: nil| DsmUi.carry(self, "/register/#{id}/responses", repo) }

  # Home's three sections read the one dsm counts call, as the rail's counts do (anfs-tfja3): the
  # first rows of each store's list, the first few of them, then a line saying how many more.
  # The first: what waits on you, across every project, the longest waiting first (each item's
  # title: its ask is markdown, and on its page)
  # org: an organisation's name on its Home (its stores only; anfs/ui places every link under /<org>), nil on Admin's
  attention "Waiting on you", "/items/waiting" do |org = nil|
    DsmUi::Counts.lines(self, "waiting", "/items/waiting", org:) do |project, item|
      Anfs::Plugin::Line.new(text: "#{item["id"]} #{item["title"]}",
                             href: DsmUi.home_path(org, project, "/items/#{item["id"]}"),
                             note: DsmUi.age(item["created"]))
    end
  end

  # Home's: the questions asked of you, the longest waiting first (anfs-nvjor), each at its form
  attention "Questions for you", "/items/questions" do |org = nil|
    DsmUi::Counts.lines(self, "questions", "/items/questions", org:) do |project, row|
      href = DsmUi.home_path(org, project, "/items/#{row["item"]}")
      Anfs::Plugin::Line.new(text: "#{row["item"]} #{row["id"]}: #{row["prompt"]}",
                             href: "#{href}##{DsmUi::Questions.anchor(row)}",
                             note: DsmUi.age(DsmUi::Questions.asked_on(row)))
    end
  end

  # Home's: the notices the stores' spaces owe a response or an action, the oldest first
  attention "Notices for you", "/register" do |org = nil|
    DsmUi::Counts.lines(self, "notices", "/register", org:) do |project, row|
      Anfs::Plugin::Line.new(text: "#{row["id"]} #{row["title"]} (#{row["asker"]}: #{row["role"]})",
                             href: DsmUi.home_path(org, project, "/register/#{row["id"]}"),
                             note: DsmUi.age(row["date"]))
    end
  end

  routes do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    may_act = may_act?
    page = lambda do |title, view, bar = nil|
      plugin_page(title, Views::Items::Page.new(project:, projects:, failed:, view:, bar:, may_act:))
    end
    # The store's items and those of each store above it (its parent spaces' docs: anfs-hw0r8), each
    # row its store's (a facet when there are two)
    list = -> { project && DsmUi::Lists.read(plugin, project) }
    # The filter sidebar's view of the list (lib/filters.rb): the query string, over the items read
    filtered = lambda do |path, title, view|
      result = list.call
      rows = result&.ok? ? DsmUi.with_repos(Array(result.rows), project, projects) : []
      filters = DsmUi::Filters.parse(r.query_string, rows)
      path = DsmUi.at(self, path)
      page.call(title, view.new(result:, filters:, path:, column: r.params["column"], params: r.GET, fold: true),
                Views::Items::Sidebar.new(filters:, path:))
    end

    # The setting: which project, kept per browser
    r.get "project" do
      # in an organisation the store is its space's: go to the page there (carry: the space's path,
      # or ?repo= for a store no space has alone)
      if project && DsmUi.org(self)
        back = Anfs::Back.path(r.params["back"], allowed: DsmUi::PROJECT_BACK, fallback: DsmUi.at(self, "/items"))
        r.redirect(DsmUi.carry(self, DsmUi.bare(self, back), project.repo))
      end
      if project
        response.set_cookie(DsmUi::COOKIE, value: project.repo, path: "/", same_site: :strict,
                                           expires: Time.now + (365 * 86_400))
      end
      r.redirect(Anfs::Back.path(r.params["back"], allowed: DsmUi::PROJECT_BACK, fallback: DsmUi.at(self, "/items")))
    end

    r.is { filtered.call("/items", "Items", Views::Items::List) }
    # dsm search: the words in the store's index and its ancestors' (dsm reads them; the ui
    # never opens an index), each row in its own store; the facets narrow what it found
    r.get "search" do
      query = r.params["q"].to_s.strip[0, Anfs::Facets::QUERY_MAX]
      words = DsmUi.search_words(query)
      result = if project && !words.empty?
                 plugin.read { it.dsm.search(word: words, repo: project.repo, limit: DsmUi::SEARCH_LIMIT.to_s) }
               end
      rows = result&.ok? ? DsmUi.with_repos(Array(result.rows), project, projects) : []
      filters = DsmUi::SearchFilters.parse(r.query_string, rows)
      page.call("Search", Views::Items::Search.new(result:, filters:, query: words.join(" "), params: r.GET),
                Views::Items::SearchSidebar.new(filters:, path: DsmUi.at(self, Views::Items::SearchSidebar::PATH)))
    end
    r.get("board") { filtered.call("/items/board", "Board", Views::Items::Board) }
    r.get "waiting" do
      inbox = plugin.read { it.anfs.inbox.list }
      page.call("Waiting on you", Views::Items::Waiting.new(results: DsmUi.lists(plugin, projects), inbox:,
                                                            at: r.params["at"].to_i, multi: projects.size > 1))
    end
    # The inbox: every project's questions, open ones unless a state filter asks (lib/questions.rb)
    r.get "questions" do
      results = DsmUi::Questions.results(plugin, projects)
      rows = results.flat_map do |proj, result|
        result&.ok? ? Array(result.rows).map { DsmUi::Questions.with_project(proj, it) } : []
      end
      filters = DsmUi::QuestionFilters.parse(r.query_string, rows)
      plugin_page("Questions", Views::Items::Questions::Page.new(filters:, params: r.GET,
                                                                 failures: results.map(&:last).reject { it&.ok? }))
    end
    # An answer from the item's panel: dsm answer, as a job (the one write path)
    r.post(:item_id, "answers") { |id| plugin_act("answer", id) }
    # A unit's catalog was its own page: the unit's page has it now
    r.get("units", :unit) do |unit|
      query = r.query_string.to_s
      r.redirect(query.empty? ? unit_path(unit, repo: false) : "#{unit_path(unit, repo: false)}?#{query}", 301)
    end
    r.is :item_id do |id|
      r.get do
        item = project && plugin.read { it.dsm.show(ref: id, repo: project.repo) }
        questions = project && plugin.read { it.dsm.question(id:, repo: project.repo) }
        # its dependency graph both ways (anfs-rbv2c; dsm graph)
        graph = project && plugin.read { it.dsm.graph(id_arg: id, repo: project.repo) }
        page.call(id, Views::Items::Item.new(result: item, id:, back: DsmUi.back(r.params["back"], items_path),
                                             questions:, repo: project&.repo, may_act:, graph:))
      end
      # A change to it: the one write its params name (state=done, priority=2), as a job
      r.patch { plugin_act(DsmUi::WRITES.find { typecast_params.nonempty_str(it) }, id) }
    end
  end

  # A unit's page: its objective and text (dsm show <unit>), its items (the list read, filtered to
  # it, as the list filters), its feature catalog (dsm feature <unit>; what each priority means:
  # store show) and its documents
  branch "units" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    r.get :unit do |unit|
      next plugin_page(unit, Views::Items::Page.new(project:, projects:, failed:, view: nil)) unless project

      repo = project.repo
      list = plugin.read { it.dsm.list(repo:) }
      rows = list.ok? ? Array(list.rows).select { it.unit == unit }.map { DsmUi.with_repo(it) } : []
      filters = DsmUi::Filters.parse(r.query_string, rows)
      record = plugin.read { it.dsm.show(ref: unit, repo:) }
      features = plugin.read { it.dsm.feature(unit_arg: unit, repo:) }
      plugin_page(unit, Views::Units::Show.new(unit:, record:, list:, filters:, features:,
                                               detail: plugin.read { it.dsm.store.show(repo:) }, params: r.GET,
                                               graph: plugin.read { it.dsm.graph(unit:, repo:) }))
    end
  end

  # The register: its notices as posted (dsm notice list, read for the store's space), one
  # notice (dsm notice show) with its RACI statuses and the answer panel, whose form posts a
  # response (dsm notice respond, as a job)
  branch "register" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    r.is do
      result = project && plugin.read { it.dsm.notice.list(repo: project.repo) }
      filters = DsmUi::NoticeFilters.parse(r.query_string, result&.ok? ? Array(result.rows) : [])
      plugin_page("Register", Views::Register::Page.new(project:, projects:, failed:, result:, filters:, params: r.GET,
                                                        may_act: may_act?))
    end
    r.post(:item_id, "responses") { |id| plugin_act("respond", id) }
    r.get :item_id do |id|
      result = project && plugin.read { it.dsm.notice.show(id:, repo: project.repo) }
      plugin_page(id, Views::Register::Notice.new(result:, id:, repo: project&.repo, may_act: may_act?))
    end
  end

  # The documents: the list (dsm doc), the decisions log (dsm decision), a document (dsm
  # show <path>), filtered here over the one read as the items are
  branch "docs" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    page = lambda do |title, here, view|
      plugin_page(title, Views::Docs::Page.new(project:, projects:, failed:, view:, here:, may_act: may_act?))
    end
    r.is do
      result = project && plugin.read { it.dsm.doc(repo: project.repo) }
      filters = DsmUi::DocFilters.new(result&.ok? ? Array(result.rows) : [], r.query_string)
      page.call("Documents", DsmUi.at(self, "/docs"), Views::Docs::List.new(result:, filters:, params: r.GET))
    end
    r.get "decisions" do
      result = project && plugin.read { it.dsm.decision(repo: project.repo) }
      filters = DsmUi::DocFilters.new(result&.ok? ? Array(result.rows) : [], r.query_string,
                                      declared: DsmUi::DocFilters::DECISIONS)
      page.call("Decisions", DsmUi.at(self, "/docs/decisions"),
                Views::Docs::Decisions.new(result:, filters:, params: r.GET))
    end
    r.get :doc_path do |path|
      next if path.split("/").include?("..")

      result = project && plugin.read { it.dsm.show(ref: path, repo: project.repo) }
      title = result&.ok? ? result.rows.title || path : path
      plugin_page(title, Views::Docs::Document.new(result:, path:))
    end
  end

  # What a write runs (PATCH /items/:id: subject is the id): dsm state <id> <state>, draft, ready,
  # done or dropped
  action "state" do |params, anfs|
    id, repo, state = params.values_at("subject", "repo", "state")
    next unless DsmUi::ID.match?(id.to_s) && DsmUi::STATES.include?(state)
    next unless DsmUi.projects(self).first.any? { it.repo == repo }

    anfs.dsm.state(id:, state:, repo:)
  end

  # dsm answer <id> <q> [--note] [--discuss] [-- value] (dsm.answer): the answer panel's form (POST
  # /items/:id/answers); dsm checks the value against the question
  action "answer" do |params, anfs|
    next unless DsmUi.projects(self).first.any? { it.repo == params["repo"] }

    DsmUi::Questions.answer(anfs, params)
  end

  # dsm notice respond <id> --question Q --ack yes|no [--comment] [--discuss] (dsm.notice.respond):
  # the answer panel's form on a notice's page (POST /register/:id/responses)
  action "respond" do |params, anfs|
    next unless DsmUi.projects(self).first.any? { it.repo == params["repo"] }

    DsmUi::Notices.respond(anfs, params)
  end

  # dsm set <id> priority <0-4>
  action "priority" do |params, anfs|
    id, repo, value = params.values_at("subject", "repo", "priority")
    next unless DsmUi::ID.match?(id.to_s) && DsmUi::PRIORITIES.include?(value)
    next unless DsmUi.projects(self).first.any? { it.repo == repo }

    anfs.dsm.set(id:, field: "priority", value:, repo:)
  end

  # Inside an organisation too (anfs/ui's organization_pages, anfs-ky0g6): /<org>/items and the rest,
  # and in each of its spaces (/<org>/<space path>/items, anfs-r569a), the same routes over its own
  # stores only, the space's store (DsmUi.context), every path at the space's (DsmUi.carry); each a
  # `resource dsm` line of the kernel's reserved-names, so no space can be named as one
  organization_pages "items", "units", "docs", "register" if respond_to?(:organization_pages)
end
