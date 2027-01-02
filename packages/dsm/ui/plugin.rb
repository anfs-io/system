# frozen_string_literal: true

# dsm's docs store pages in anfs-ui (anfs-skck, anfs-v19zc, anfs-zil8n, anfs-nvjor; the work pages,
# items, units and the graph, are wim's plugin's since anfs-rp3dk): a store's documents, its
# decisions log, a document, search over the store and those above it, the questions asked of the
# person (the inbox) and the register; the ui's Work place. Read with the Ruby SDK's typed methods
# (plugin.read { it.call("dsm.document.list", store: repo) }: dsm.document.list, dsm.record.show, ... through anfs rpc;
# dsm's package.yml opens it, meta: {rpc: true}; its commands' verbs say which are reads); written
# only by dsm.notice.respond as the ui's job (an action's typed call), and only by a viewer who may
# act (the ui's may_act?: this machine, unless ANFS_UI_REMOTE_ACTIONS=1): elsewhere the pages read
# only, and say so. The units' decisions are wim's (wim.item.list kind: decision, read through anfs rpc as any
# tool's, never its plugin's code); an item's and a unit's pages are wim's plugin's, linked by
# their paths (DsmUi.item_href). An item's questions are answered on its page (wim's plugin's
# write, dsm.record.answer).
#
# The project (a docs store) is, in an organisation, the one the page's space reads (anfs-r569a:
# /<org>/<space path>/docs; DsmUi.context): the path says it, no link names one; Admin's lists are
# every store's, each record linked to its space's page. The questions are every project's. The
# documents (/docs, /docs/decisions, /docs/search, /docs/<path>: dsm document list, decision list, search
# and show <path>, format 2.1; anfs-v19zc; the images a document links, /docs/<path>.png: dsm
# attachment show, anfs-7hf2x) are the plugin's own resource, the register (/register), the
# questions (/questions) and a space's reports (/reports, /reports/<id>: the documents of kind
# report, beret 1z8u88k7lm) its branches (anfs/ui's Anfs::Plugin#branch). Ids and documents' paths
# are Roda's named matchers (:record_id, :doc_path, :attachment_path) and every URL of its own is
# one of Roda's paths (doc_path, notice_path, ...), both defined here once (anfs/ui 0.16's matcher and path: the
# standard "Roda apps"). A write is the verb on the resource: POST /register/:id/responses, run as
# the ui's job (plugin_act: same origin, the CSRF token, may act).
#
# The lists are filtered here, over the one read (lib/docs.rb's DocFilters, lib/notices.rb's,
# lib/questions.rb's: the declared filters, the URL is the view), and paged here (the ui's
# Anfs::Pager.of the filtered list). The index is dsm's, on the host: this container never opens
# it (SQLite over a macOS bind mount has no locking shared with the host's writer).
require_relative "lib/dsm_ui"

# Its entries in the ui's rail (anfs/ui 0.25, anfs-nqwgb): Documents, Questions and the Register in
# Work, each with its pages as its tree; the counts (the questions and the notices waiting on you)
# are the ui's Work count and the phone's Work, beside wim's Items.
Anfs::Plugin.define("docs", label: "Docs store") do
  nav "Documents", "/docs", section: :work, icon: :docs do
    nav "Decisions", "/docs/decisions"
    # dsm search over the store and those above it (anfs-yntw1, anfs-hw0r8)
    nav "Search", "/docs/search"
    # every kind of the store's, drawn from its schemas (beret T047: DsmUi::Records)
    nav "Records", "/records"
  end
  # Every project's open questions (anfs-nvjor: dsm question list; the inbox), a speech bubble's ?
  # (Lucide's message-circle-question)
  nav "Questions", "/questions", section: :work,
                                 icon: ["M7.9 20A9 9 0 1 0 4 16.1L2 22Z", "M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3",
                                        "M12 17h.01"],
                                 count: -> { DsmUi::Counts.total(self, "questions") }
  # The register (anfs-zil8n: dsm notice): what the organisation is expected to know; the count,
  # what the stores' spaces owe a response or an action (a megaphone, Lucide's)
  nav "Register", "/register", section: :work, icon: ["m3 11 18-5v12L3 14v-3z", "M11.6 16.8a3 3 0 1 1-5.8-1.6"],
                               count: -> { DsmUi::Counts.total(self, "notices") }
  # A space's reports (the documents of kind report: beret, 1z8u88k7lm), beside Items and Documents
  nav "Reports", "/reports", section: :work,
                             icon: ["M3 3v16a2 2 0 0 0 2 2h16", "M18 17V9", "M13 17V5", "M8 17v-3"]
  # The top bar's search box (anfs/ui 0.31's search; an older ui has none): its words to the page
  search "/docs/search", label: "Search items and documents" if respond_to?(:search)

  # The docs store on a space's page (anfs/ui 0.33's space_section, anfs-qen3r; an older ui has none):
  # the store the space reads (dsm store show --space), its register, the notices in force, links to
  # Documents, Register and Search on it; its open items are wim's plugin's section (Work). The guard
  # is the workflow's, not the store's. None for a space with no docs store, here or above.
  if respond_to?(:space_section)
    space_section("Docs store") do |space|
      facts = DsmUi::Space.facts(self, space)
      Views::Docs::SpaceSection.new(facts:) if facts
    end
  end

  matcher :record_id, /(#{DsmUi::SEGMENT_PATTERN})/
  matcher :doc_path, /(#{DsmUi::DOC_PATTERN})/
  matcher :attachment_path, /(#{DsmUi::ATTACHMENT_PATTERN})/
  # Every link is at its store's place (DsmUi.carry, anfs-r569a): no link names a store, the path
  # does. repo: the record's store when it is not the page's (a record of a store above; in Admin,
  # every row's: its space's page), none (nil, false) the page's own place; in Admin a notice's id
  # names its store by its prefix
  path(:docs) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs", query), repo) }
  path(:decisions) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs/decisions", query), repo) }
  path(:search) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/docs/search", query), repo) }
  path(:doc) { |path, repo: nil| DsmUi.carry(self, "/docs/#{path}", repo) }
  path(:questions) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/questions", query), repo) }
  path(:register) { |repo: nil, **query| DsmUi.carry(self, DsmUi.with_query("/register", query), repo) }
  path(:notice) { |id, repo: nil| DsmUi.carry(self, "/register/#{id}", repo, id:) }
  path(:responses) { |id, repo: nil| DsmUi.carry(self, "/register/#{id}/responses", repo, id:) }
  # A space's reports, at its place (no store is named: the path says it)
  path(:reports) { |**query| DsmUi.at(self, DsmUi.with_query("/reports", query)) }
  path(:report) { |id, **query| DsmUi.at(self, DsmUi.with_query("/reports/#{id}", query)) }

  # Home's two sections read the one dsm count call, as the rail's counts do (anfs-tfja3): the first
  # rows of each store's list, the first few of them, then a line saying how many more (what waits
  # on you, the items, is wim's plugin's section). The questions asked of you, the longest waiting
  # first (anfs-nvjor), each at its form on its item's page.
  # org: an organisation's name on its Home (its stores only), nil on Admin's; every line at its
  # record's space's page (DsmUi.home_path)
  attention "Questions for you", "/questions" do |org = nil|
    DsmUi::Counts.lines(self, "questions", "/questions", org:) do |project, row|
      href = DsmUi.home_path(org, project, "/items/#{row["record_id"]}")
      Anfs::Plugin::Line.new(text: "#{row["record_id"]} #{row["id"]}: #{row["prompt"]}",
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

  # The documents: the list (dsm document list), the decisions log (the ADRs, dsm decision list, and the
  # units' decisions, wim list --kind decision), search (dsm search), a document (dsm show <path>),
  # filtered here over the one read; in Admin every store's lists, each document at its space's page
  routes do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    admin = DsmUi.org(self).nil?
    page = lambda do |title, here, view|
      plugin_page(title, Views::Docs::Page.new(project:, projects:, failed:, view:, here:, may_act: may_act?))
    end
    read = lambda do |&one|
      project && (admin ? DsmUi::Admin.combined(plugin, projects, &one) : plugin.read { one.call(it, project.repo) })
    end
    r.is do
      result = read.call { |anfs, repo| anfs.call("dsm.document.list", store: repo) }
      filters = DsmUi::DocFilters.new(result&.ok? ? Array(result.rows) : [], r.query_string)
      page.call("Documents", DsmUi.at(self, "/docs"), Views::Docs::List.new(result:, filters:, params: r.GET))
    end
    r.get "decisions" do
      # the two logs at once; the ADRs alone where wim is not (DsmUi.decisions)
      adrs = -> { read.call { |anfs, repo| anfs.dsm.decision.list(store: repo) } }
      units = -> { read.call { |anfs, repo| anfs.wim.item.list(kind: "decision", store: repo) } }
      adrs, units = DsmUi.concurrently(adrs, units)
      result = DsmUi.decisions(adrs, units)
      filters = DsmUi::DocFilters.new(result&.ok? ? Array(result.rows) : [], r.query_string,
                                      declared: DsmUi::DocFilters::DECISIONS)
      page.call("Decisions", DsmUi.at(self, "/docs/decisions"),
                Views::Docs::Decisions.new(result:, filters:, params: r.GET))
    end
    # dsm search: the words in the store's index and its ancestors' (dsm reads them; the ui
    # never opens an index), each row in its own store; the facets narrow what it found. In
    # Admin every store's
    r.get "search" do
      query = r.params["q"].to_s.strip[0, Anfs::Facets::QUERY_MAX]
      words = DsmUi.search_words(query)
      # a page of SEARCH_LIMIT rows: dsm search pages, the SDK's Page (DsmUi.page_rows)
      search = ->(anfs, repo) { anfs.dsm.search(word: words, store: repo, limit: DsmUi::SEARCH_LIMIT.to_s) }
      tag = ->(row, repo) { DsmUi.with_repo(row, repo) }
      result = if words.empty? || project.nil? then nil
               elsif admin then DsmUi::Admin.combined(plugin, projects, tag:, &search)
               else plugin.read { search.call(it, project.repo) }
               end
      rows = result&.ok? ? DsmUi.with_repos(Array(DsmUi.page_rows(result.rows)), project, projects) : []
      # each store's search reads the stores above it too: a row once
      rows = rows.uniq { [it.type, it.ref, it.repo] } if admin
      # Search or jump to's frame (the ui-kit's Views::Jump, ⌘K): the results by kind, a few each
      if env["HTTP_TURBO_FRAME"] == Views::Jump::FRAME
        next Views::Docs::Jump.new(rows:, query: words.join(" "), result:,
                                   all: DsmUi.at(self, Views::Docs::SearchSidebar::PATH))
      end

      filters = DsmUi::SearchFilters.parse(r.query_string, rows)
      sidebar = Views::Docs::SearchSidebar.new(filters:, path: DsmUi.at(self, Views::Docs::SearchSidebar::PATH))
      plugin_page("Search", Views::Docs::SearchPage.new(
                              project:, failed:, sidebar:, may_act: may_act?,
                              view: Views::Docs::Search.new(result:, filters:, query: words.join(" "), params: r.GET)
                            ))
    end
    # An image a document links by a relative path (its attachment's directory's:
    # items/<id>-<slug>.research/flow.png; anfs-7hf2x): its bytes as dsm attachment show reads
    # them, inside the store only; what dsm refuses is a 404
    r.get :attachment_path do |path|
      project = DsmUi.admin_store(self, projects) if admin
      result = project && plugin.read { it.dsm.attachment.show(path:, store: project.repo) }
      next unless result&.ok?

      DsmUi.attachment(response, result.rows)
    end
    r.get :doc_path do |path|
      next if path.split("/").include?("..")

      project = DsmUi.admin_store(self, projects) if admin

      result = project && plugin.read { it.dsm.record.show(ref: path, store: project.repo) }
      title = result&.ok? ? result.rows.title || path : path
      plugin_page(title, Views::Docs::Document.new(result:, path:))
    end
  end

  # An address (thistle, anfs-mdzl4): /<org>/<space path>/document/<name>, a document by its name (or
  # its id) in the space's store, is its page (doc_path): its path as dsm record show finds it, in
  # the store's directory dsm store show names; none: a 404
  branch "document" do |r|
    projects, _failed, project = DsmUi.context(plugin, r, self)
    r.get :record_id do |name|
      project = DsmUi.admin_store(self, projects) if DsmUi.org(self).nil?
      rel = project && DsmUi.document_path(plugin, project.repo, name)
      next unless rel

      r.redirect(doc_path(rel))
    end
  end

  # The generic pages of a store's records (beret, 1z8u88k7lm, T047: DsmUi::Records): its kinds
  # (/records), a kind's list (/records/<kind>) and a record's page (/records/<kind>/<id>), each
  # from its schema on the SDK's models (a class per schema, every store's); a plugin's claim of
  # the schema (record_list, record_view: the ui's Plugin DSL) is drawn in its place where the
  # store has the schema. A store's pages, at its space's place: in Admin, the only store's
  branch "records" do |r|
    projects, _failed, project = DsmUi.context(plugin, r, self)
    project = DsmUi.admin_store(self, projects) if DsmUi.org(self).nil?
    claims = opts[:plugins]
    store = project&.repo
    registry = store && DsmUi::Records.result { DsmUi::Records.registry(self, store) }
    next plugin_page("Records", Views::Records::Index.new(result: registry, project:)) unless registry&.ok?

    registry = registry.rows
    r.is do
      kinds = DsmUi::Records.result { DsmUi::Records.kinds(registry) }
      plugin_page("Records", Views::Records::Index.new(result: kinds, project:))
    end
    r.on :record_id do |name|
      kind = DsmUi::Records.kind(registry, name)
      next unless kind

      schemas = DsmUi::Records.schemas(registry)
      r.is do
        result = DsmUi::Records.list(kind, store)
        claim = claims&.record_list(kind.addresses, schemas:)
        context = { kind:, store:, app: self }
        next plugin_page(claim.label || kind.label, claim.render(result, context)) if claim && result.ok?

        rows = result.ok? ? result.rows : []
        filters = DsmUi::RecordLists.filters_class(registry, kind).parse(r.query_string, rows)
        plugin_page(kind.label, Views::Records::Page.new(kind:, result:, filters:, params: r.GET))
      end
      r.get :record_id do |id|
        result = DsmUi::Records.find(kind, store, id)
        next unless !result.ok? || result.rows

        record = result.rows
        # a type's page of a record whose kind has a page of its own: that one
        own = record && !kind.filter && record["kind"] && DsmUi::Records.kind(registry, record["kind"])
        next r.redirect(DsmUi.at(self, "/records/#{own.name}/#{id}")) if own && own.name != kind.name

        claim = claims&.record_view(kind.addresses, schemas:)
        next plugin_page(id, claim.render(record, { kind:, store:, app: self })) if claim && record

        body = record && DsmUi::Records.body(plugin, store, id)
        plugin_page(id, Views::Records::Show.new(kind:, result:, id:, body:))
      end
    end
  end

  # The inbox: every project's questions, open ones unless a state filter asks (lib/questions.rb),
  # each at its form on its item's page (wim's plugin's)
  branch "questions" do |r|
    projects, = DsmUi.context(plugin, r, self)
    r.is do
      results = DsmUi::Questions.results(plugin, projects)
      rows = results.flat_map do |proj, result|
        result&.ok? ? Array(result.rows).map { DsmUi::Questions.with_project(proj, it) } : []
      end
      filters = DsmUi::QuestionFilters.parse(r.query_string, rows)
      plugin_page("Questions", Views::Questions::Page.new(filters:, params: r.GET,
                                                          failures: results.map(&:last).reject { it&.ok? }))
    end
  end

  # The register: its notices as posted (dsm notice list, read for the store's space; in Admin every
  # store's), one notice (dsm notice show) with its RACI statuses and the answer panel, whose form
  # posts a response (dsm notice respond, as a job)
  branch "register" do |r|
    projects, failed, project = DsmUi.context(plugin, r, self)
    admin = DsmUi.org(self).nil?
    r.is do
      result = if admin then project && DsmUi::Admin.combined(plugin, projects) { |anfs, repo| anfs.dsm.notice.list(store: repo) }
               else project && plugin.read { it.dsm.notice.list(store: project.repo) }
               end
      filters = DsmUi::NoticeFilters.parse(r.query_string, result&.ok? ? Array(result.rows) : [])
      plugin_page("Register", Views::Register::Page.new(project:, projects:, failed:, result:, filters:, params: r.GET,
                                                        may_act: may_act?))
    end
    r.post(:record_id, "responses") do |id|
      store = admin ? DsmUi.admin_store(self, projects, id) : project
      plugin_act("respond", id, "repo" => store.repo) if store && DsmUi.ref?(id, store.repo)
    end
    r.get :record_id do |id|
      project = DsmUi.admin_store(self, projects, id) if admin
      next unless DsmUi.ref?(id, project&.repo) # a segment the store's rules say is no id: 404

      result = project && plugin.read { it.dsm.notice.show(id:, store: project.repo) }
      plugin_page(id, Views::Register::Notice.new(result:, id:, may_act: may_act?))
    end
  end

  # A space's reports (beret, 1z8u88k7lm: the documents of kind report, the schema anfs/report's):
  # the store's reports newest first (dsm document list --kind report --front-matter, one read), one
  # report whole (its row of that read, its text, dsm record show, and its items, dsm record list
  # --type items). Read only: a report skill writes a report once (dsm document create). Admin's is no
  # space's, so none; a segment that is no id by the store's rules, no page
  branch "reports" do |r|
    _projects, _failed, project = DsmUi.context(plugin, r, self)
    repo = project&.repo unless DsmUi.org(self).nil?
    space = DsmUi.space(self) || DsmUi.org(self)&.name
    result = DsmUi::Reports.list(plugin, repo) if repo

    # ?report=<id> the one the page opens in its peek
    r.is do
      filters = DsmUi::Reports::Filters.parse(r.query_string, result&.ok? ? result.rows : [])
      peek = r.params["report"].to_s
      peek = nil unless repo && DsmUi.ref?(peek, repo)
      plugin_page("Reports", Views::Reports::List.new(result:, filters:, params: r.GET, space:, store: repo, peek:))
    end

    # One report: its row, its text and its items, in the peek's frame its body alone
    r.get :record_id do |id|
      next if repo && !DsmUi.ref?(id, repo)

      report = Array(result.rows).find { it.id == id } if result&.ok?
      text, items = (if report
                       DsmUi.concurrently(-> { plugin.read { it.dsm.record.show(ref: id, store: repo) } },
                                          -> { DsmUi::Reports.items(plugin, repo, report.item_refs) })
                     end)
      response.status = 404 if result&.ok? && report.nil?
      view = Views::Reports::Show.new(id:, result:, report:, items: items || {}, text:, space:,
                                      peek: env["HTTP_TURBO_FRAME"] == Views::Peek::FRAME)
      next Views::Reports::Peeked.new(view) if view.peek?

      plugin_page(report&.name || id, view)
    end
  end

  # dsm notice respond <id> --question Q --ack yes|no [--comment] [--discuss] (dsm.notice.respond):
  # the answer panel's form on a notice's page (POST /register/:id/responses)
  action "respond" do |params, anfs|
    next unless DsmUi.projects(self).first.any? { it.repo == params["repo"] }

    DsmUi::Notices.respond(anfs, params)
  end

  # Inside an organisation too (anfs/ui's organization_pages, anfs-ky0g6): /<org>/docs and the rest,
  # and in each of its spaces (/<org>/<space path>/docs, anfs-r569a), the same routes over its own
  # stores only, the space's store (DsmUi.context), every path at the space's (DsmUi.carry); each a
  # record type dsm declares in the kinds register (package.yml meta: kinds), so no space can be
  # named as one (reports: a resource line of the kernel's reserved-names, the documents of kind
  # report having no kind of their own)
  organization_pages "docs", "register", "questions", "document", "records", "reports" if respond_to?(:organization_pages)
end
