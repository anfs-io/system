# frozen_string_literal: true

# wim's work pages in anfs-ui (anfs-skck, anfs-xhlj, anfs-hgiui; split from dsm's plugin,
# anfs-rp3dk): a Linear-like front end on a docs store's items and units, for people who don't
# work in chat; the ui's Work place. Read with the Ruby SDK's typed methods (plugin.read {
# it.wim.item.list(store: repo) }: wim.item.list, wim.item.show, ... through anfs rpc; wim's package.yml
# opens it, meta: {rpc: true}; its commands' verbs say which are reads); written only by
# wim.item.update, dsm.record.answer and agm.message.answer (a message's buttons on Waiting on you,
# anfs-mhofg) as the ui's jobs (an action's typed call), and only by a
# viewer who may act (the ui's may_act?: this machine, unless ANFS_UI_REMOTE_ACTIONS=1): elsewhere
# the pages read only, and say so. What is dsm's (the docs stores: dsm.store.list|show; an item's
# questions: dsm.question.list; the store's version: dsm.count) is read through anfs rpc
# too, never its plugin's code: a plugin only calls the tools. The documents, the register, the
# questions' inbox and search are dsm's plugin's pages; this one links to them by their paths.
#
# The project (a docs store) is, in an organisation, the one the page's space reads (anfs-r569a:
# /<org>/<space path>/items; WimUi.context): the path says it, no link names one; Admin's lists
# are every store's, each record linked to its space's page. Waiting on you is every project's. A
# unit is its own top-level resource (/units/<unit>: its objective, its items, its feature catalog
# in build order, its documents; anfs-n5llj): the plugin's branch (anfs/ui's Anfs::Plugin#branch).
# Ids and units are Roda's named matchers (:item_ref, :unit) and every URL of its own is one of
# Roda's paths (item_path, unit_path, ...), both defined here once (anfs/ui 0.16's matcher and
# path: the standard "Roda apps"). A write is the verb on the resource: PATCH /items/:id with
# state= or priority=, run as the ui's job (plugin_act: same origin, the CSRF token, may act).
#
# The list and the board are filtered here, over the one list read (lib/filters.rb: the declared
# filters, the URL is the view), not by passing wim list its flags: wim list reads the store's
# index (anfs-adru2: brought current first, 0.2 s for 588 items) whatever the filter, the bar's
# choices and counts need every item anyway, and one read, kept and served stale while it is read
# again (the ui's Anfs::Plugin#read), serves the list, the board, Home and every filter change.
# The index is dsm's, on the host: this container never opens it (SQLite over a macOS bind mount
# has no locking shared with the host's writer).
# What the list does not show by default (done and dropped) is not rendered: it is a link away.
# The list is paged here too (anfs-i1rk: the ui's Anfs::Pager.of the filtered list), not by wim:
# wim list pages (--limit, --offset: anfs-gptfs Q18), but the bar's counts, the groups and the
# derived orders (state's board order, waiting, updated) need every item whole.
require_relative "lib/wim_ui"

# Its entry in the ui's rail (anfs/ui 0.25, anfs-nqwgb): Items in Work, its pages as its tree; the
# count (what waits on you) is the ui's Work count and the phone's Work.
Anfs::Plugin.define("items", label: "Items") do
  nav "Items", "/items", section: :work, icon: :work do
    nav "Board", "/items/board"
    # the item graph and the store's statistics (elk, anfs-m8uj0, Q17: beside Board, no tab yet)
    nav "Graph", "/items/graph"
    nav "Stats", "/items/stats"
    nav "Waiting on you", "/items/waiting", count: -> { WimUi::Counts.total(self, "waiting") }
  end

  # The work on a space's page (anfs/ui 0.33's space_section, anfs-qen3r; an older ui has none):
  # the open items of the store the space reads (dsm store show --space), links to Items and the
  # Board on it; dsm's plugin's Docs store section is the store itself. None for a space with no
  # docs store, here or above.
  if respond_to?(:space_section)
    space_section("Work") do |space|
      facts = WimUi::Space.facts(self, space)
      Views::Items::SpaceSection.new(facts:) if facts
    end
  end

  matcher :item_ref, /(#{WimUi::REF_PATTERN})/
  matcher :unit, /(#{WimUi::UNIT_PATTERN})/
  matcher :message_id, /(#{WimUi::Messages::ID_PATTERN})/
  # Every link is at its store's place (WimUi.carry, anfs-r569a): no link names a store, the path
  # does. repo: the record's store when it is not the page's (an item of a store above; in Admin,
  # every row's: its space's page), none (nil, false) the page's own place; in Admin an item's store
  # is the one that has its id (WimUi.store_of_id)
  path(:items) { |repo: nil, **query| WimUi.carry(self, WimUi.with_query("/items", query), repo) }
  path(:board) { |repo: nil, **query| WimUi.carry(self, WimUi.with_query("/items/board", query), repo) }
  # the graph (?unit=) and the statistics (?since=, ?unit=): the page's store's, at its place
  path(:graph) { |**query| WimUi.at(self, WimUi.with_query("/items/graph", query)) }
  path(:stats) { |**query| WimUi.at(self, WimUi.with_query("/items/stats", query)) }
  path(:waiting) { WimUi.at(self, "/items/waiting") }
  path(:item) { |id, repo: nil| WimUi.carry(self, "/items/#{id}", repo, id:) }
  path(:answers) { |id, repo: nil| WimUi.carry(self, "/items/#{id}/answers", repo, id:) }
  path(:unit) { |unit, repo: nil| WimUi.carry(self, "/units/#{unit}", repo) }
  # a message's answers (agm's: every space's, so at the request's place)
  path(:message_answers) { |id| WimUi.at(self, "/items/waiting/messages/#{id}/answers") }

  # Home's section reads the one wim count call, as the rail's count does (anfs-tfja3): the first
  # rows of each store's list, the first few of them, then a line saying how many more: what waits
  # on you, across every project, the longest waiting first (each item's title: its ask is
  # markdown, and on its page). The questions and the notices are dsm's plugin's sections.
  # org: an organisation's name on its Home (its stores only), nil on Admin's; every line at its
  # record's space's page (WimUi.home_path)
  attention "Waiting on you", "/items/waiting" do |org = nil|
    WimUi::Counts.lines(self, "waiting", "/items/waiting", org:) do |project, item|
      Anfs::Plugin::Line.new(text: "#{item["id"]} #{item["title"]}",
                             href: WimUi.home_path(org, project, "/items/#{item["id"]}"),
                             note: WimUi.age(item["created_at"]))
    end
  end

  # Items on an organisation's Home (dill anfs-l3ntf, elk's NOW tiles): wim stats show's now for
  # the store at the organisation's place (its root space's, as /<org>/items reads), each figure a
  # link to the list filtered where a filter says it, else its Stats
  figures "Items", "/items/stats" do |org|
    WimUi.home_figures(self, org)
  end

  routes do |r|
    projects, failed, project = WimUi.context(plugin, r, self)
    # Admin's pages are every store's (project WimUi::EVERY): its rows link to their spaces' pages
    admin = WimUi.org(self).nil?
    may_act = may_act?
    # ?item=<id>: the item the page opens in its peek (elk Q7), one of the page's store's
    peek = r.params["item"].to_s[WimUi::REF] unless admin
    page = lambda do |title, view, bar = nil|
      plugin_page(title, Views::Items::Page.new(project:, projects:, failed:, view:, bar:, may_act:, peek:))
    end
    # The store's items and those of each store above it (its parent spaces' docs: anfs-hw0r8), each
    # row its store's (a facet when there are two); in Admin every store's. The list's are the
    # models' (WimUi::Models: every item and its unit, a store's in two calls, each row's repo
    # set); the board's still wim list's (the SDK's rows)
    board = -> { project && (admin ? WimUi::Admin.list(plugin, projects) : WimUi::Lists.read(plugin, project)) }
    items = -> { project && WimUi::Models.list(self, project, projects) }
    # The filter sidebar's view of the list (lib/filters.rb): the query string, over the items read;
    # the List's choices are not counted (anfs-c662z: the person, the counts off the Items list), the
    # Board's are
    filtered = lambda do |path, title, view, **extra|
      result = (view == Views::Items::List ? items : board).call
      rows = if !result&.ok? then []
             elsif view == Views::Items::List then Array(result.rows)
             else WimUi.with_repos(Array(result.rows), project, projects)
             end
      filters = WimUi::Filters.parse(r.query_string, rows)
      path = WimUi.at(self, path)
      page.call(title, view.new(result:, filters:, path:, column: r.params["column"], params: r.GET, fold: true,
                                **extra),
                Views::Items::Sidebar.new(filters:, path:, counts: view != Views::Items::List))
    end

    r.is { filtered.call("/items", "Items", Views::Items::List) }
    # The board, each card's open questions beside it (dsm question list --state open, the store's)
    r.get "board" do
      asked = WimUi::Questions.open_counts(plugin, project.repo) if project && !admin
      filtered.call("/items/board", "Board", Views::Items::Board, questions: asked || {})
    end
    r.get "waiting" do
      # the messages for the person, every space's (agm message ls --to person: agm's, by name), the
      # jobs' overlap, the items and the decisions proposed: read at once, the page waiting for the
      # slowest (each some seconds cold), not their sum
      results, messages, overlap, decisions = WimUi.concurrently(
        -> { WimUi.lists(plugin, projects) }, -> { plugin.read("agm.message.list", to: "person") },
        -> { WimUi.overlap(plugin) }, -> { WimUi.proposed_decisions(plugin, projects) }
      )
      # each message's latest answer, for a writer: running, or why it failed
      answered = may_act ? jobs.latest(plugin.key) : {}
      page.call("Waiting on you", Views::Items::Waiting.new(results:, messages:, at: r.params["at"].to_i,
                                                            multi: projects.size > 1, may_act:, answered:, decisions:,
                                                            drafts: WimUi.old_drafts(results), overlap:))
    end
    # The item graph (elk Q1-Q6): every open item of the page's store, the recommended one first
    # (wim graph show --all), filtered by the list's filters over the models' items (?unit= its Unit
    # facet), read at once; ?at= the selection; Admin's is no store's
    r.get "graph" do
      next page.call("Graph", Views::Items::GraphPage.new(admin: true)) if admin || !project

      list, result = WimUi.concurrently(items, -> { plugin.read { it.wim.graph.show(all: true, store: project.repo) } })
      filters = WimUi::Filters.parse(r.query_string, list&.ok? ? Array(list.rows) : [])
      path = WimUi.at(self, "/items/graph")
      page.call("Graph", Views::Items::GraphPage.new(result:, filters:, path:, at: r.params["at"].to_s[WimUi::REF]),
                Views::Items::Sidebar.new(filters:, path:, counts: false))
    end
    # The store's statistics (elk Q8, Q15): wim stats show over ?since= (14d by default), ?unit=
    r.get "stats" do
      unit = WimUi.unit_param(r.params["unit"])
      since = WimUi.since_param(r.params["since"])
      result = plugin.read { it.wim.stats.show(since:, unit:, store: project.repo) } if project && !admin
      page.call("Stats", Views::Items::Stats.new(result:, since:, unit:, admin:, view: r.params["view"]))
    end
    # A message's answer from its button: agm message answer <id> <answer>, as a job
    r.post("waiting/messages", :message_id, "answers") { |id| plugin_act("message", id) }
    # An answer from the item's panel: dsm answer, as a job (the one write path), in the page's store
    r.post(:item_ref, "answers") do |id|
      store = admin ? WimUi.admin_store(self, projects, id) : project
      plugin_act("answer", id, "repo" => store.repo) if store
    end
    # A unit's catalog was its own page: the unit's page has it now
    r.get("units", :unit) do |unit|
      query = r.query_string.to_s
      r.redirect(query.empty? ? unit_path(unit) : "#{unit_path(unit)}?#{query}", 301)
    end
    r.is :item_ref do |id|
      # Admin's: its store's space's page, else its store's (WimUi.admin_store)
      project = WimUi.admin_store(self, projects, id) if admin
      r.get do
        # the item on the models (its unit, blocked_by, blocks and external_blocked_by preloaded), its
        # record (dsm record show: its body, commits, documents, refs), its questions (dsm's records)
        # and its dependency graph both ways (anfs-rbv2c; wim graph show), at once (WimUi::Models.page)
        item, record, graph, questions = WimUi.page_of(self, plugin, project, id)
        # none of that id: a name (FORMAT.md 2.4: falcon, one word, never an id; walnut's quiet-otter,
        # which can look like one), its page at its id as wim show resolves it, in the page's store
        named = WimUi.named(plugin, project.repo, id) if project && !admin && item.nil?
        next r.redirect(item_path(named)) if named

        response.status = 404 if project && item.nil?
        view = Views::Items::Item.new(item:, record:, id:, back: WimUi.back(r.params["back"], items_path),
                                      questions: WimUi::Questions.hashes(questions), may_act:, graph:,
                                      peek: env["HTTP_TURBO_FRAME"] == Views::Peek::FRAME)
        # The peek's frame asks for the item alone (Views::Peek: its body, in the frame, no layout)
        next Views::Items::Peeked.new(view) if view.peek?

        page.call(id, view)
      end
      # A change to it: the one write its params name (state=done, priority=2), as a job, in the
      # page's store (the path's: no request names one)
      r.patch do
        plugin_act(WimUi::WRITES.find { typecast_params.nonempty_str(it) }, id, "repo" => project.repo) if project
      end
    end
  end

  # A unit's page: its objective and text (wim show <unit>), its items (the list read, filtered to
  # it, as the list filters), its feature catalog (wim list --kind feature --unit <unit>; what each priority
  # means: dsm store show) and its documents
  # An address (thistle, anfs-mdzl4): /<org>/<space path>/item/<name>, an item by its name in the
  # space's store, is the item's page, which finds it by its name (or its id)
  branch "item" do |r|
    r.get(:item_ref) { |name| r.redirect(item_path(name)) }
  end

  branch "units" do |r|
    projects, failed, project = WimUi.context(plugin, r, self)
    r.get :unit do |unit|
      # Admin's: its store's space's page, else its store's (WimUi.admin_store)
      project = WimUi.admin_store(self, projects) if WimUi.org(self).nil?
      next plugin_page(unit, Views::Items::Page.new(project:, projects:, failed:, view: nil)) unless project

      repo = project.repo
      # its five reads at once
      list, record, features, detail, graph = WimUi.read_all(
        plugin, ->(anfs) { anfs.wim.item.list(store: repo) }, ->(anfs) { anfs.wim.item.show(ref: unit, store: repo) },
        ->(anfs) { anfs.wim.item.list(kind: "feature", unit_id: unit, store: repo) },
        ->(anfs) { anfs.dsm.store.show(store: repo) },
        ->(anfs) { anfs.wim.graph.show(unit_id: unit, store: repo) }
      )
      rows = list.ok? ? Array(list.rows).select { it.unit_id == unit }.map { WimUi.with_repo(it) } : []
      filters = WimUi::Filters.parse(r.query_string, rows)
      plugin_page(unit, Views::Units::Show.new(unit:, record:, list:, filters:, features:, detail:, params: r.GET,
                                               graph:))
    end
  end

  # What a write runs (PATCH /items/:id: subject is the id): wim update <id> state=<state>, draft,
  # one of the store's states (its item type's: WimUi::Workflow) (wim.item.update)
  action "state" do |params, anfs|
    id, repo, state = params.values_at("subject", "repo", "state")
    next unless WimUi::REF.match?(id.to_s) && WimUi::Workflow.state?(repo, state)
    next unless WimUi.projects(self).first.any? { it.repo == repo }

    anfs.wim.item.update(id:, assignment: ["state=#{state}"], store: repo)
  end

  # dsm answer <id> <q> [--note] [--discuss] [-- value] (dsm.record.answer: the questions are dsm's
  # records): the answer panel's form (POST /items/:id/answers); dsm checks the value against the
  # question
  action "answer" do |params, anfs|
    next unless WimUi.projects(self).first.any? { it.repo == params["repo"] }

    WimUi::Questions.answer(anfs, params)
  end

  # agm message answer <id> <answer> --via ui -y (agm.message.answer): a message's button on Waiting
  # on you (POST /items/waiting/messages/:id/answers, answer=approve); agm checks it fits the message
  action("message") { |params, anfs| WimUi::Messages.answer(anfs, params) }

  # wim update <id> priority=<p>, one of the store's priorities (WimUi::Workflow) (wim.item.update)
  action "priority" do |params, anfs|
    id, repo, value = params.values_at("subject", "repo", "priority")
    next unless WimUi::REF.match?(id.to_s) && WimUi::Workflow.priority?(repo, value)
    next unless WimUi.projects(self).first.any? { it.repo == repo }

    anfs.wim.item.update(id:, assignment: ["priority=#{value}"], store: repo)
  end

  # Inside an organisation too (anfs/ui's organization_pages, anfs-ky0g6): /<org>/items and
  # /<org>/units, and in each of its spaces (/<org>/<space path>/items, anfs-r569a), the same routes
  # over its own stores only, the space's store (WimUi.context), every path at the space's
  # (WimUi.carry); each a record type wim declares in the kinds register (package.yml meta: kinds),
  # so no space can be named as one
  organization_pages "items", "units", "item" if respond_to?(:organization_pages)
end
