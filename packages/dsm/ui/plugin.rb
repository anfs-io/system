# frozen_string_literal: true

# dsm's records pages in anfs-ui (anfs-skck, anfs-xhlj, anfs-hgiui): a Linear-like front end on a
# docs store's items, for people who don't work in chat; the ui's Work place. Read with the Ruby
# SDK's typed methods (plugin.read { it.dsm.item.list(repo:) }: dsm.item.list, dsm.item.show, ...
# through anfs rpc; dsm's package.yml opens it, meta: {rpc: true}; its commands' verbs say which are
# reads); written only by dsm.item.update, dsm.item.answer and dsm.notice.respond as the ui's jobs
# (an action's typed call), and only by a viewer who may
# act (the ui's may_act?: this machine, unless ANFS_UI_REMOTE_ACTIONS=1): elsewhere the pages read
# only, and say so. The project (a docs store) is, in an organisation, the one the page's space
# reads (anfs-r569a: /<org>/<space path>/items; DsmUi.context): the path says it, no link names
# one; Admin's lists are every store's, each record linked to its space's page. Waiting on
# you is every project's. A unit is its own top-level resource (/units/<unit>: its objective, its
# items, its feature catalog in build order, its documents; anfs-n5llj), as the documents are
# (/docs, /docs/decisions, /docs/<path>: dsm doc list, decision and show <path>, format 2.1;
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
# The list is paged here too (anfs-i1rk: the ui's Anfs::Pager.of the filtered list), not by dsm:
# dsm list pages (--limit, --offset: anfs-gptfs Q18), but the bar's counts, the groups and the
# derived orders (state's board order, waiting, updated) need every item whole.
require_relative "lib/dsm_ui"

# Its entries in the ui's rail (anfs/ui 0.25, anfs-nqwgb): Items and Documents in Work, each with its
# pages as its tree; the count (what waits on you) is the ui's Work count and the phone's Work.
Anfs::Plugin.define("items", label: "Items") do
  nav "Items", "/items", section: :work, icon: :work do
    nav "Board", "/items/board"
    nav "Waiting on you", "/items/waiting", count: -> { DsmUi::Counts.total(self, "waiting") }
    # Every project's open questions (anfs-nvjor: dsm question list; the inbox)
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
  # Every link is at its store's place (DsmUi.carry, anfs-r569a): no link names a store, the path
  # does. repo: the record's store when it is not the page's (an item of a store above; in Admin,
  # every row's: its space's page), none (nil, false) the page's own place; in Admin an item's or a
  # notice's id names its store by its prefix
  path(:items) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/items", query), repo) }
  path(:board) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/items/board", query), repo) }
  path(:search) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/items/search", query), repo) }
  path(:item) { |id, repo: nil| DsmUi.carry(self, "/items/#{id}", repo, id:) }
  path(:answers) { |id, repo: nil| DsmUi.carry(self, "/items/#{id}/answers", repo, id:) }
  path(:unit) { |unit, repo: nil| DsmUi.carry(self, "/units/#{unit}", repo) }
  path(:docs) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs", query), repo) }
  path(:decisions) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs/decisions", query), repo) }
  path(:doc) { |path, repo: nil| DsmUi.carry(self, "/docs/#{path}", repo) }
  path(:register) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/register", query), repo) }
  path(:notice) { |id, repo: nil| DsmUi.carry(self, "/register/#{id}", repo, id:) }
  path(:responses) { |id, repo: nil| DsmUi.carry(self, "/register/#{id}/responses", repo, id:) }

  # Home's three sections read the one dsm count call, as the rail's counts do (anfs-tfja3): the
  # first rows of each store's list, the first few of them, then a line saying how many more.
  # The first: what waits on you, across every project, the longest waiting first (each item's
  # title: its ask is markdown, and on its page)
  # org: an organisation's name on its Home (its stores only), nil on Admin's; every line at its
  # record's space's page (DsmUi.home_path)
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
    # Admin's pages are every store's (project DsmUi::EVERY): its rows link to their spaces' pages
    admin = DsmUi.org(self).nil?
    may_act = may_act?
    page = lambda do |title, view, bar = nil|
      plugin_page(title, Views::Items::Page.new(project:, projects:, failed:, view:, bar:, may_act:))
    end
    # The store's items and those of each store above it (its parent spaces' docs: anfs-hw0r8), each
    # row its store's (a facet when there are two); in Admin every store's
    list = -> { project && (admin ? DsmUi::Admin.list(plugin, projects) : DsmUi::Lists.read(plugin, project)) }
    # The filter sidebar's view of the list (lib/filters.rb): the query string, over the items read;
    # the List's choices are not counted (anfs-c662z: the person, the counts off the Items list), the
    # Board's are
    filtered = lambda do |path, title, view|
      result = list.call
      rows = result&.ok? ? DsmUi.with_repos(Array(result.rows), project, projects) : []
      filters = DsmUi::Filters.parse(r.query_string, rows)
      path = DsmUi.at(self, path)
      page.call(title, view.new(result:, filters:, path:, column: r.params["column"], params: r.GET, fold: true),
                Views::Items::Sidebar.new(filters:, path:, counts: view != Views::Items::List))
    end

    r.is { filtered.call("/items", "Items", Views::Items::List) }
    # dsm search: the words in the store's index and its ancestors' (dsm reads them; the ui
    # never opens an index), each row in its own store; the facets narrow what it found. In
    # Admin every store's
    r.get "search" do
      query = r.params["q"].to_s.strip[0, Anfs::Facets::QUERY_MAX]
      words = DsmUi.search_words(query)
      # a page of SEARCH_LIMIT rows: dsm search pages, the SDK's Page (DsmUi.page_rows)
      search = ->(anfs, repo) { anfs.dsm.search(word: words, repo:, limit: DsmUi::SEARCH_LIMIT.to_s) }
      tag = ->(row, repo) { DsmUi.with_repo(row, repo) }
      result = if words.empty? || project.nil? then nil
               elsif admin then DsmUi::Admin.combined(plugin, projects, tag:, &search)
               else plugin.read { search.call(it, project.repo) }
               end
      rows = result&.ok? ? DsmUi.with_repos(Array(DsmUi.page_rows(result.rows)), project, projects) : []
      # each store's search reads the stores above it too: a row once
      rows = rows.uniq { [it.type, it.ref, it.repo] } if admin
      filters = DsmUi::SearchFilters.parse(r.query_string, rows)
      page.call("Search", Views::Items::Search.new(result:, filters:, query: words.join(" "), params: r.GET),
                Views::Items::SearchSidebar.new(filters:, path: DsmUi.at(self, Views::Items::SearchSidebar::PATH)))
    end
    r.get("board") { filtered.call("/items/board", "Board", Views::Items::Board) }
    r.get "waiting" do
      # the messages for the person, every space's (agm message ls --to person: agm's, by name)
      messages = plugin.read("agm.message.list", to: "person")
      page.call("Waiting on you", Views::Items::Waiting.new(results: DsmUi.lists(plugin, projects), messages:,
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
    # An answer from the item's panel: dsm answer, as a job (the one write path), in the page's store
    r.post(:item_id, "answers") do |id|
      store = admin ? DsmUi.admin_store(self, projects, id) : project
      plugin_act("answer", id, "repo" => store.repo) if store
    end
    # A unit's catalog was its own page: the unit's page has it now
    r.get("units", :unit) do |unit|
      query = r.query_string.to_s
      r.redirect(query.empty? ? unit_path(unit) : "#{unit_path(unit)}?#{query}", 301)
    end
    r.is :item_id do |id|
      # Admin's: its store's space's page, else its store's (DsmUi.admin_store)
      project = DsmUi.admin_store(self, projects, id) if admin
      r.get do
        # the item, its questions and its dependency graph both ways (anfs-rbv2c; dsm graph show), at once
        repo = project&.repo
        item, questions, graph = if project
                                   DsmUi.read_all(plugin, ->(anfs) { anfs.dsm.item.show(ref: id, repo:) },
                                                  ->(anfs) { anfs.dsm.item.question.list(id:, repo:) },
                                                  ->(anfs) { anfs.dsm.graph.show(id_arg: id, repo:) })
                                 end
        page.call(id, Views::Items::Item.new(result: item, id:, back: DsmUi.back(r.params["back"], items_path),
                                             questions:, may_act:, graph:))
      end
      # A change to it: the one write its params name (state=done, priority=2), as a job, in the
      # page's store (the path's: no request names one)
      r.patch do
        plugin_act(DsmUi::WRITES.find { typecast_params.nonempty_str(it) }, id, "repo" => project.repo) if project
      end
    end
    # An item by its alias (FORMAT.md 2.4: /items/falcon): its page at its id, as dsm show resolves
    # the word (an active item's, else the most recently closed one's); in the page's store
    r.get(/([a-z]+)/) do |word|
      result = plugin.read { it.dsm.item.show(ref: word, repo: project.repo) } if project && !admin
      id = result&.ok? && result.rows.respond_to?(:id) ? result.rows.id.to_s : ""
      next unless DsmUi::ID.match?(id)

      r.redirect(item_path(id))
    end
  end

  # A unit's page: its objective and text (dsm show <unit>), its items (the list read, filtered to
  # it, as the list filters), its feature catalog (dsm feature list <unit>; what each priority means:
  # store show) and its documents
  branch "units" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    r.get :unit do |unit|
      # Admin's: its store's space's page, else its store's (DsmUi.admin_store)
      project = DsmUi.admin_store(self, projects) if DsmUi.org(self).nil?
      next plugin_page(unit, Views::Items::Page.new(project:, projects:, failed:, view: nil)) unless project

      repo = project.repo
      # its five reads at once
      list, record, features, detail, graph = DsmUi.read_all(
        plugin, ->(anfs) { anfs.dsm.item.list(repo:) }, ->(anfs) { anfs.dsm.item.show(ref: unit, repo:) },
        ->(anfs) { anfs.dsm.feature.list(unit_arg: unit, repo:) }, ->(anfs) { anfs.dsm.store.show(repo:) },
        ->(anfs) { anfs.dsm.graph.show(unit:, repo:) }
      )
      rows = list.ok? ? Array(list.rows).select { it.unit == unit }.map { DsmUi.with_repo(it) } : []
      filters = DsmUi::Filters.parse(r.query_string, rows)
      plugin_page(unit, Views::Units::Show.new(unit:, record:, list:, filters:, features:, detail:, params: r.GET,
                                               graph:))
    end
  end

  # The register: its notices as posted (dsm notice list, read for the store's space; in Admin every
  # store's), one notice (dsm notice show) with its RACI statuses and the answer panel, whose form
  # posts a response (dsm notice respond, as a job)
  branch "register" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    admin = DsmUi.org(self).nil?
    r.is do
      result = if admin then project && DsmUi::Admin.combined(plugin, projects) { |anfs, repo| anfs.dsm.notice.list(repo:) }
               else project && plugin.read { it.dsm.notice.list(repo: project.repo) }
               end
      filters = DsmUi::NoticeFilters.parse(r.query_string, result&.ok? ? Array(result.rows) : [])
      plugin_page("Register", Views::Register::Page.new(project:, projects:, failed:, result:, filters:, params: r.GET,
                                                        may_act: may_act?))
    end
    r.post(:item_id, "responses") do |id|
      store = admin ? DsmUi.admin_store(self, projects, id) : project
      plugin_act("respond", id, "repo" => store.repo) if store
    end
    r.get :item_id do |id|
      project = DsmUi.admin_store(self, projects, id) if admin
      result = project && plugin.read { it.dsm.notice.show(id:, repo: project.repo) }
      plugin_page(id, Views::Register::Notice.new(result:, id:, may_act: may_act?))
    end
  end

  # The documents: the list (dsm doc list), the decisions log (dsm decision list), a document (dsm
  # show <path>), filtered here over the one read as the items are; in Admin every store's lists,
  # each document at its space's page
  branch "docs" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    admin = DsmUi.org(self).nil?
    page = lambda do |title, here, view|
      plugin_page(title, Views::Docs::Page.new(project:, projects:, failed:, view:, here:, may_act: may_act?))
    end
    read = lambda do |&one|
      project && (admin ? DsmUi::Admin.combined(plugin, projects, &one) : plugin.read { one.call(it, project.repo) })
    end
    r.is do
      result = read.call { |anfs, repo| anfs.dsm.doc.list(repo:) }
      filters = DsmUi::DocFilters.new(result&.ok? ? Array(result.rows) : [], r.query_string)
      page.call("Documents", DsmUi.at(self, "/docs"), Views::Docs::List.new(result:, filters:, params: r.GET))
    end
    r.get "decisions" do
      result = read.call { |anfs, repo| anfs.dsm.decision.list(repo:) }
      filters = DsmUi::DocFilters.new(result&.ok? ? Array(result.rows) : [], r.query_string,
                                      declared: DsmUi::DocFilters::DECISIONS)
      page.call("Decisions", DsmUi.at(self, "/docs/decisions"),
                Views::Docs::Decisions.new(result:, filters:, params: r.GET))
    end
    r.get :doc_path do |path|
      next if path.split("/").include?("..")

      project = DsmUi.admin_store(self, projects) if admin

      result = project && plugin.read { it.dsm.item.show(ref: path, repo: project.repo) }
      title = result&.ok? ? result.rows.title || path : path
      plugin_page(title, Views::Docs::Document.new(result:, path:))
    end
  end

  # What a write runs (PATCH /items/:id: subject is the id): dsm update <id> state=<state>, draft,
  # ready, done or dropped (dsm.item.update)
  action "state" do |params, anfs|
    id, repo, state = params.values_at("subject", "repo", "state")
    next unless DsmUi::ID.match?(id.to_s) && DsmUi::STATES.include?(state)
    next unless DsmUi.projects(self).first.any? { it.repo == repo }

    anfs.dsm.item.update(id:, assignment: ["state=#{state}"], repo:)
  end

  # dsm answer <id> <q> [--note] [--discuss] [-- value] (dsm.item.answer): the answer panel's form (POST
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

  # dsm update <id> priority=<0-4> (dsm.item.update)
  action "priority" do |params, anfs|
    id, repo, value = params.values_at("subject", "repo", "priority")
    next unless DsmUi::ID.match?(id.to_s) && DsmUi::PRIORITIES.include?(value)
    next unless DsmUi.projects(self).first.any? { it.repo == repo }

    anfs.dsm.item.update(id:, assignment: ["priority=#{value}"], repo:)
  end

  # Inside an organisation too (anfs/ui's organization_pages, anfs-ky0g6): /<org>/items and the rest,
  # and in each of its spaces (/<org>/<space path>/items, anfs-r569a), the same routes over its own
  # stores only, the space's store (DsmUi.context), every path at the space's (DsmUi.carry); each a
  # record type dsm declares in the kinds register (package.yml meta: kinds), so no space can be
  # named as one
  organization_pages "items", "units", "docs", "register" if respond_to?(:organization_pages)
end
