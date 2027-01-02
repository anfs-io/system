# frozen_string_literal: true

require "test_helper"

# The organisation-first ui (anfs-ky0g6): the organisations, the catalog core reads (anfs catalog
# list), and their pages under /<org>.
module OrgFixtures
  ORGS = [
    { "organization" => "lgat", "origin" => "lgat-io", "resolve" => "auto", "priority" => 1, "layer" => "machine",
      "ui" => true, "sources" => %w[anfs] },
    { "organization" => "anfs", "origin" => "anfs-io", "resolve" => "auto", "priority" => 2, "layer" => "default",
      "ui" => true, "sources" => %w[kernel extensions] },
    { "organization" => "admin", "origin" => nil, "resolve" => "auto", "priority" => nil, "layer" => "machine",
      "ui" => false, "sources" => [] }
  ].freeze

  # `anfs catalog list --json`'s rows, as core writes them
  def self.catalog_row(id, source:, spec:, implementations: {}, error: nil)
    org, name = id.split("/", 2)
    spec ||= {}
    { "id" => id, "status" => error ? "refused" : "ok", "source" => source, "description" => spec["description"],
      "organization" => org, "name" => name, "categories" => Array(spec["categories"]), "provider" => spec["provider"],
      "path" => "/src/#{source}/#{id}", "error" => error, "spec" => (unless spec.empty?
                                                                       spec
                                                                     end), "implementations" => implementations }
  end

  SITE = { "description" => "A static site served at a hostname over HTTPS", "categories" => ["web"],
           "inputs" => { "hostname" => { "description" => "The site's hostname", "required" => true },
                         "assets" => { "description" => "The built files", "required" => true, "path" => true } },
           "outputs" => { "url" => { "description" => "The site's URL" } } }.freeze
  BLUEPRINTS = [
    catalog_row("anfs/static-site", source: "anfs/extensions", spec: SITE,
                                    implementations: { "cloudflare" => ["main.tf"], "digitalocean" => ["main.tf"] }),
    catalog_row("anfs/broken", source: "anfs/extensions", spec: nil,
                               error: "its blueprint.yml cannot be read as a mapping"),
    catalog_row("anfs/twice", source: "anfs/extensions", spec: { "description" => "Two" },
                              error: "defined by two of anfs's sources (anfs/extensions, anfs/kernel): refused until " \
                                     "one of them drops it"),
    catalog_row("lgat/site", source: "lgat/anfs", spec: { "description" => "lgat's" })
  ].map { it.merge("kind" => "blueprints") }.freeze
  TARGETS = [
    catalog_row("anfs/cf-prod", source: "anfs/extensions",
                                spec: { "description" => "Cloudflare, production", "provider" => "cloudflare",
                                        "credentials" => { "api_token" => { "env" => "CF_TOKEN" } } })
  ].map { it.merge("kind" => "targets") }.freeze

  # hrm's people: a kind of the register the ui has no page of its own for (its generic pages)
  PEOPLE = [
    catalog_row("anfs/rob", source: "anfs/extensions",
                            spec: { "description" => "Rob, who runs anfs", "email" => "rob@example.com",
                                    "roles" => %w[owner maintainer], "links" => { "github" => "rob" } })
  ].map { it.merge("kind" => "people") }.freeze

  # Every kind's resources, in one list (the ui asks for no kind of its own: Anfs::Catalog); a kind
  # of the register's with none of the organisations' has no row
  def catalog_answer(params)
    return FakeTools.failure("asked for #{params}: the ui reads every kind in one call") unless params.empty?

    BLUEPRINTS + TARGETS + PEOPLE
  end

  def org_tools(orgs = ORGS) = FakeTools.new({ "anfs.organization.list" => orgs })
end

class OrganizationsTest < UiTest
  include OrgFixtures

  test "lists the declared organisations in their order, refusing the ui's own words" do
    orgs = Anfs::Organizations.new(rpc: org_tools(ORGS + [ORGS.first.merge("organization" => "items")]))

    assert_equal %w[lgat anfs items], orgs.all.map(&:name)
    assert_equal %w[admin], orgs.refused.map(&:first)
    assert_has orgs.refused.first.last, "one of the ui's own words"
    assert_equal "/lgat/spaces/next", orgs["lgat"].path("spaces", "next")
    assert_nil orgs["admin"]
  end

  test "remembers the cookie's organisation, else the first, else none" do
    orgs = Anfs::Organizations.new(rpc: org_tools)

    assert_equal "anfs", orgs.remembered("anfs").name
    assert_equal "lgat", orgs.remembered("gone").name
    assert_nil Anfs::Organizations.new(rpc: org_tools([])).remembered("anfs")
  end

  test "keeps the last good list when a read fails, and says why" do
    clock = ManualClock.new
    answers = [ORGS, FakeTools.failure("no API")]
    orgs = Anfs::Organizations.new(rpc: FakeTools.new { answers.shift }, clock:)

    assert_equal 2, orgs.all.size
    clock.advance(Anfs::Organizations::TTL)
    assert_equal 2, orgs.all.size # served while it is read again
    clock.settle
    assert_equal 2, orgs.all.size
    assert_has orgs.error, "no API"
  end

  # Every page asks for them: read in the request when older than TTL, a page waited 0.3-1.4 s on
  # it under load (harvest, anfs-qypns)
  test "serves the list while it is read again, the new one once read" do
    clock = ManualClock.new
    gate = Queue.new
    answers = [ORGS, ORGS + [ORGS.first.merge("organization" => "rws")]]
    tools = FakeTools.new do
      gate.pop if answers.size == 1
      answers.shift
    end
    orgs = Anfs::Organizations.new(rpc: tools, clock:)

    assert_equal %w[lgat anfs], orgs.all.map(&:name)
    clock.advance(Anfs::Organizations::TTL)
    assert_equal %w[lgat anfs], orgs.all.map(&:name), "served at once while the tool is asked"
    gate << :go
    clock.settle
    assert_equal %w[lgat anfs rws], orgs.all.map(&:name)
    assert_equal 2, tools.calls.size
  end

  test "owns an address in its namespace only" do
    assert Anfs::Organizations.owns?("lgat", "lgat/next")
    assert Anfs::Organizations.owns?("lgat", "lgat")
    refute Anfs::Organizations.owns?("lgat", "lgatx/next")
    refute Anfs::Organizations.owns?("", "lgat")
  end

  test "reads its words from the kernel's one list, the file `anfs organization create` reads" do
    skip "core's checkout is not here" unless CORE

    assert_equal File.join(CORE, Anfs::ReservedNames::PATH), Anfs::ReservedNames.file
    assert_includes Anfs::ReservedNames.all, "admin"
    refute_includes Anfs::ReservedNames.all, "items" # a plugin's pages are under /admin and /<org>
    Dir.mktmpdir do |dir|
      File.write(file = File.join(dir, "words"), "# a comment\n\nadmin\n  help \n")
      assert_equal %w[admin help], Anfs::ReservedNames.words(file)
      assert_equal [], Anfs::ReservedNames.words(File.join(dir, "none"))
    end
  end

  test "reads a space's resources from the same file: what is no kind, the ui's own or a plugin's" do
    skip "core's checkout is not here" unless CORE

    assert_equal({ "events" => "core", "sources" => "core", "repos" => "core", "sessions" => "agm", "item" => "wim",
                   "document" => "dsm", "records" => "dsm", "reports" => "dsm" },
                 Anfs::ReservedNames.resource_words)
    Dir.mktmpdir do |dir|
      File.write(file = File.join(dir, "words"), "admin\nhelp top\nitems resource wim\nspaces  resource\n")
      assert_equal %w[admin help], Anfs::ReservedNames.words(file)
      assert_equal({ "items" => "wim", "spaces" => "core" }, Anfs::ReservedNames.resource_words(file))
    end
  end

  test "a space's resources are every kind of the register too, whose its tool's (core for core's)" do
    tools = FakeTools.new({ "anfs.kind.list" => FakeTools::CATALOG_KINDS })
    Dir.mktmpdir do |dir|
      File.write(file = File.join(dir, "words"), "admin\nevents resource core\n")
      resources = Anfs::ReservedNames.space_resources(tools, file)

      assert_equal %w[containers events images isos machines packages skills spaces stacks],
                   resources.select { |_, whose| whose == "core" }.keys.sort
      assert_equal %w[docs questions register], resources.select { |_, whose| whose == "dsm" }.keys.sort
      assert_equal %w[items units], resources.select { |_, whose| whose == "wim" }.keys.sort
      assert_equal %w[agents routines], resources.select { |_, whose| whose == "agm" }.keys.sort
      assert_equal %w[blueprints targets], resources.select { |_, whose| whose == "pim" }.keys.sort
      assert_equal [["anfs.kind.list", {}]], tools.calls
      # a register that cannot be read: none, so nothing is checked
      assert_equal({}, Anfs::ReservedNames.space_resources(FakeTools.new { FakeTools.failure("no API") }, file))
    end
  end

  test "every page of a space the ui has is a space's resource: a core kind of the register or a core line" do
    core = Anfs::ReservedNames.resources.select { |_, whose| whose == "core" }.keys
    assert_empty OrganizationRoutes::RESOURCES - core
    assert_empty Anfs::ReservedNames.resources.keys & Anfs::ReservedNames.all # a space's word, not the top's
  end

  test "places a plugin's path in Admin, or in an organisation; one already there as it is" do
    assert_equal "/admin/items/x", Anfs.place(nil, "/items/x")
    assert_equal "/lgat/items?repo=a", Anfs.place("lgat", "/items?repo=a")
    assert_equal "/lgat/items", Anfs.place(Anfs::Organizations::Organization.new(name: "lgat"), "/lgat/items")
    assert_equal "/admin/items", Anfs.place(nil, "/admin/items")
    assert_equal "#top", Anfs.place(nil, "#top")
  end
end

class CatalogTest < UiTest
  include OrgFixtures

  def catalog(tools = FakeTools.new { |_, params| catalog_answer(params) }) = Anfs::Catalog.new(rpc: tools)

  test "reads an organisation's blueprints through core: the contract and the implementations" do
    found = catalog.find("blueprints", "anfs", "static-site")

    assert_attributes found, address: "anfs/static-site", source: "anfs/extensions", status: "ok",
                             description: "A static site served at a hostname over HTTPS", categories: %w[web]
    assert_equal %w[hostname assets], found.map("inputs").keys
    assert_equal [["cloudflare", ["main.tf"]], ["digitalocean", ["main.tf"]]], found.implementations
    assert_equal %w[broken static-site twice], catalog.list("blueprints", "anfs").map(&:name)
  end

  test "says what core refused, and why" do
    found = catalog.find("blueprints", "anfs", "twice")

    assert_equal "refused", found.status
    assert_has found.error, "defined by two of anfs's sources"
    assert_equal({}, catalog.find("blueprints", "anfs", "broken").spec)
  end

  test "reads a target, and nothing of another organisation's" do
    assert_attributes catalog.find("targets", "anfs", "cf-prod"), provider: "cloudflare"
    assert_equal %w[site], catalog.list("blueprints", "lgat").map(&:name)
    assert_nil catalog.find("targets", "rws", "cf-prod")
    assert_nil catalog.find("blueprints", "anfs", "../etc")
  end

  test "reads every kind in one call, however many kinds a page lists (jersey anfs-6deiy)" do
    tools = FakeTools.new { |_, params| catalog_answer(params) }
    found = catalog(tools)
    %w[blueprints targets people stacks].each { found.list(it, "anfs") }

    assert_equal [["anfs.catalog.list", {}]], tools.calls
    assert_equal %w[cf-prod], found.list("targets", "anfs").map(&:name)
    assert_empty found.list("stacks", "anfs")
  end

  test "keeps the last good list when a read fails, and says why" do
    clock = ManualClock.new
    answers = [BLUEPRINTS, FakeTools.failure("anfs: no catalog here")]
    found = Anfs::Catalog.new(rpc: FakeTools.new { answers.shift }, clock:)

    assert_equal 3, found.list("blueprints", "anfs").size
    clock.advance(Anfs::Catalog::TTL)
    assert_equal 3, found.list("blueprints", "anfs").size # served while it is read again
    clock.settle
    assert_equal 3, found.list("blueprints", "anfs").size
    assert_has found.error("blueprints"), "no catalog here"
  end
end

# The pages under /<org>: an app with two organisations, anfs's root space, a sub-space of each
module OrgPages
  include OrgFixtures

  def setup = header("Host", "localhost")

  def app
    @app ||= begin
      store = store_with(ROWS.merge("spaces" => spaces))
      tools = (@tools = page_tools)
      jobs = org_jobs
      env = org_env
      Class.new(App) do
        opts[:rpc] = tools
        opts[:store] = store
        opts[:jobs] = jobs
        opts[:local_only] = false
        opts[:organizations] = Anfs::Organizations.new(rpc: tools)
        opts[:catalog] = Anfs::Catalog.new(rpc: tools)
        opts[:env] = env
      end.app
    end
  end

  def org_jobs = (@org_jobs ||= FakeJobs.new)

  # The environment its pages read (Home's tiles: ANFS_UI_GRAFANA_URL), a test's to fill
  def org_env = (@org_env ||= {})

  # anfs/technical's blocks: pcm's names postgres
  TECHNICAL = { "pcm" => { "containers" => ["postgres"] } }.freeze

  def shown(space, **extra)
    { "space" => space, "status" => "ok", "dir" => "/s/#{space}", "note" => nil, "id" => "bbbbbbbbbb",
      "coordinator" => nil, "files" => [], "links" => [], "sections" => {}, "skills" => [],
      "repos" => [] }.merge(extra)
  end

  # Its organisations, the catalog, `wsm show` of anfs's root space and lgat/next; anything else fails
  # @answer: a test's own (method, params) answer in place of page_answer
  def page_tools = FakeTools.new { |method, params| (@answer || method(:page_answer)).call(method, params) }

  def page_answer(method, params)
    fixed = { "anfs.organization.list" => ORGS, "anfs.kind.list" => FakeTools::CATALOG_KINDS }
    return fixed[method] if fixed.key?(method)
    return catalog_answer(params) if method == "anfs.catalog.list"
    return root_shown if [method, params] == ["wsm.space.show", { "space" => "anfs" }]
    return shown("lgat/next") if [method, params] == ["wsm.space.show", { "space" => "lgat/next" }]
    return shown("anfs/technical", "sections" => TECHNICAL) if params == { "space" => "anfs/technical" }
    return shown("anfs/technical/web", "id" => "cccccccccc") if params == { "space" => "anfs/technical/web" }

    FakeTools.failure("wsm: nothing defined under #{params.values.last}")
  end

  def root_shown
    shown("anfs", "repos" => [{ "repository" => "anfs/kernel", "status" => "clean", "url" => "git@x:k",
                                "path" => "kernel", "role" => nil, "dir" => "/s/anfs/kernel" }])
  end

  def spaces
    [{ "space" => "anfs", "status" => "ok", "dir" => "/s/anfs", "note" => nil, "id" => "aaaaaaaaaa", "holder" => nil },
     { "space" => "anfs/orig", "status" => nil, "state" => "not installed", "dir" => nil, "note" => nil, "id" => nil,
       "holder" => nil, "description" => "The first anfs, kept to read" },
     { "space" => "lgat/next", "status" => "ok", "dir" => "/s/lgat/next", "note" => nil, "id" => "bbbbbbbbbb",
       "holder" => nil },
     { "space" => "anfs/technical", "status" => "ok", "dir" => "/s/anfs/technical", "note" => nil, "id" => "dddddddddd",
       "holder" => nil },
     { "space" => "anfs/technical/web", "status" => "ok", "dir" => "/s/anfs/technical/web", "note" => nil,
       "id" => "cccccccccc", "holder" => nil }]
  end

  def rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
end

class OrganizationPagesTest < AppTest
  include OrgPages

  test "/ goes to the first organisation, then to the one last shown" do
    get "/"
    assert_equal "/lgat", URI(last_response.location).path

    get "/anfs"
    assert_has Array(last_response["set-cookie"]).join("\n"), "anfs_ui.org=anfs"
    get "/"
    assert_equal "/anfs", URI(last_response.location).path
  end

  test "an organisation's Home is its root space: its repositories, events and sections, then its other spaces" do
    get "/anfs"

    assert last_response.ok?
    body = last_response.body
    assert_has body, "Organization", 'id="space"', "kernel", 'href="/anfs/technical"', 'href="/anfs/packages"',
               ">Events<"
    refute_has body, 'href="/anfs/anfs"', 'href="/lgat/next"', 'href="/anfs/spaces/', 'aria-label="Breadcrumb"'
    switcher = body[%r{<details[^>]*org-switcher.*?</details>}m]
    assert_has switcher, 'href="/lgat"', 'href="/anfs"', 'href="/new"', "New organization", 'href="/admin"'
    refute_has switcher, "All"
  end

  test "an organisation with no root space has its summary for a Home" do
    get "/lgat"

    assert last_response.ok?
    assert_has last_response.body, "Organization", 'href="/lgat/next"', "Recent activity"
    refute_has last_response.body, 'id="space"'
  end

  test "an organisation's rail: Home, its spaces and events, then its catalog" do
    get "/anfs"

    assert_has rail, 'href="/anfs"', 'href="/anfs/spaces"', 'href="/anfs/events"', 'href="/anfs/packages"',
               'href="/anfs/blueprints"', 'href="/anfs/targets"', 'href="/anfs/people"', 'href="/anfs/stacks"'
    refute_has rail, 'href="/admin/system"', 'href="/anfs/items"', 'href="/anfs/spaces/'
  end

  test "a reserved word or an unknown organisation is no organisation's page" do
    get "/nope"
    assert_equal 404, last_response.status
    get "/new"
    assert_has last_response.body, "anfs organization create"
  end
end

# Its catalog and its spaces
class OrganizationCatalogPagesTest < AppTest
  include OrgPages

  test "lists its packages only, with the shared list's count, filters and sort" do
    get "/anfs/packages"

    body = last_response.body
    assert_has body, "anfs/ruby", "anfs/node", 'href="/anfs/packages/ruby"', "2 packages"
    refute_has body, "acme/ppm"

    get "/anfs/packages?status=installed&sort=name&dir=desc"
    assert_has last_response.body, "1 of 2 packages", "Clear"
  end

  test "shows a blueprint's contract and its implementations, read only" do
    get "/anfs/blueprints"
    assert_has last_response.body, 'href="/anfs/blueprints/static-site"', "broken", "3 blueprints"
    refute_has last_response.body, "lgat/site"

    get "/anfs/blueprints/static-site"
    body = last_response.body
    assert_has body, "A static site served at a hostname over HTTPS", "web", "Inputs", "hostname", "required, a path",
               "Outputs", "Implementations", "cloudflare", "digitalocean", "main.tf"
    refute_has body, "<form"
    get "/anfs/blueprints/twice"
    assert_has last_response.body, "refused", "defined by two of anfs&#39;s sources"
  end

  test "shows a target without its credentials' values" do
    get "/anfs/targets/cf-prod"

    assert_has last_response.body, "cloudflare", "api_token"
    refute_has last_response.body, "CF_TOKEN"
  end

  test "lists its other spaces, and opens one at its path; its root space is its Home" do
    get "/anfs/spaces"
    assert_has last_response.body, 'href="/anfs/orig"'
    refute_has last_response.body, "lgat/next", 'href="/anfs/anfs"'
    # a space is at its path, never under /spaces/ (Add a space's page is: new)
    refute_match %r{href="/anfs/spaces/(?!new")}, last_response.body

    get "/lgat/next"
    assert last_response.ok?
    crumbs = last_response.body[%r{<nav[^>]*breadcrumb.*?</nav>}mi]
    assert_has crumbs, 'href="/lgat"', "next"
    get "/anfs/next"
    assert_equal 404, last_response.status
    get "/anfs/anfs"
    assert_equal 404, last_response.status
    # no compatibility route for the old form
    get "/lgat/spaces/next"
    assert_equal 404, last_response.status
  end

  # anfs-ucuop: the organisation is the path's, so its list has no Source (no facet, column, sort or
  # param); Admin's links a source to its organisation's list, a filter only where the ui has none
  test "an organisation's spaces have no source; Admin's link a source to its organisation's list" do
    get "/anfs/spaces", source: "lgat", sort: "source"
    body = last_response.body
    assert last_response.ok?
    assert_has body, 'href="/anfs/orig"', 'href="/anfs/technical"'
    refute_has body, "source=", ">Source<", 'name="source"', 'data-sort-key="source"'

    get "/admin/spaces"
    body = last_response.body
    assert_has body, 'name="source" value="anfs"', 'href="/anfs/spaces"', 'href="/lgat/spaces"'
    refute_match %r{href="/admin/spaces\?source=(anfs|lgat)"}, body
  end

  test "reads a path segment by segment: a space, a space under it, then a resource of the last" do
    get "/anfs/technical"
    assert last_response.ok?
    assert_has last_response.body, 'href="/anfs/technical/web"'
    get "/anfs/technical/web"
    assert last_response.ok?
    crumbs = last_response.body[%r{<nav[^>]*breadcrumb.*?</nav>}mi]
    assert_has crumbs, 'href="/anfs"', 'href="/anfs/technical"', "web"

    get "/anfs/technical/spaces"
    assert_has last_response.body, 'href="/anfs/technical/web"'
    refute_has last_response.body, 'href="/anfs/orig"'
    get "/anfs/technical/web/spaces"
    assert last_response.ok?
    get "/anfs/technical/nope"
    assert_equal 404, last_response.status
    get "/anfs/technical/web/nope/items"
    assert_equal 404, last_response.status
  end

  test "a sub-space's containers are the ones it declares; the catalog's other kinds are the root's" do
    get "/anfs/technical/containers"
    assert last_response.ok?
    assert_has last_response.body, 'href="/anfs/technical/containers/postgres"', "1 containers"
    refute_has last_response.body, "anfs/redis"
    get "/anfs/technical/containers/postgres"
    assert_has last_response.body, "PostgreSQL"
    get "/anfs/technical/containers/redis"
    assert_equal 404, last_response.status
    get "/anfs/technical/packages"
    assert_equal 404, last_response.status
    get "/anfs/containers"
    assert_has last_response.body, "anfs/redis", "anfs/postgres"
  end

  test "a sub-space's events are its own" do
    get "/anfs/technical/events"
    assert last_response.ok?
    get "/anfs/technical/events/01900000-0000-7000-8000-000000000000"
    assert_equal 404, last_response.status
  end

  test "keeps Admin's pages under /admin, with the machine's rail" do
    get "/admin/packages"

    assert_has last_response.body, "acme/ppm"
    assert_has rail, 'href="/admin/telemetry"'
  end
end

# A sub-space's own places (anfs-r569a): its rail, and its row actions at its path
class OrganizationSubSpaceTest < AppTest
  include OrgPages

  test "a sub-space's rail: its spaces, events and plugins' pages are its own; the catalog the organisation's" do
    get "/anfs/technical/containers"

    assert_has rail, 'href="/anfs"', 'href="/anfs/technical/spaces"', 'href="/anfs/technical/events"',
               'href="/anfs/packages"'
    refute_has rail, 'href="/anfs/spaces"', 'href="/anfs/events"'
    assert_has last_response.body, 'href="/anfs/technical/events"' # the phone's tab too
  end

  test "a space's Install and Remove post to its path, and start the space's job" do
    get "/anfs/spaces"
    body = last_response.body
    assert_match %r{<form method="post" action="/anfs/orig/install"}, body
    assert_match %r{<form method="delete" action="/anfs/technical"}, body
    refute_has body, 'action="/admin/spaces/'
    get "/anfs/technical"
    assert_match %r{<form method="delete" action="/anfs/technical"}, last_response.body

    token = last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
    env = { "HTTP_ORIGIN" => "http://localhost", "HTTP_X_CSRF_TOKEN" => token }
    post "/anfs/orig/install", {}, env
    assert last_response.ok?
    delete "/anfs/technical", {}, env
    assert last_response.ok?
    assert_equal([%w[spaces install anfs/orig], %w[spaces remove anfs/technical]],
                 org_jobs.started.map { |kind, verb, subject| [kind.key, verb, subject] })
    post "/anfs/technical/web/remove", {}, env # Remove is a DELETE: no POST of it
    assert_equal 404, last_response.status
  end
end

# Add a space (hamster, anfs-8ph18): the spaces an organisation offers that are not installed here
class OrganizationAddSpaceTest < AppTest
  include OrgPages

  # The spaces' latest jobs, a test's to fill (the app is made at setup)
  def latest = (@latest ||= {})
  def org_jobs = (@org_jobs ||= FakeJobs.new(latest: { "spaces" => latest }))

  def job(subject, status, output = [], started_at: Time.now)
    Anfs::Jobs::Job.new("ab12cd34", "spaces", subject, "install", ["wsm", "install", subject], status,
                        (status == "ok" ? 0 : 1), output, started_at, nil, nil)
  end

  def offer = last_response.body[%r{<li[^>]*data-space="anfs/orig".*?</li>}m]

  test "Home offers the spaces not installed here, each with its description and Add; its Spaces are installed" do
    get "/anfs"

    body = last_response.body
    section = body[%r{<section[^>]*id="add-space".*?</section>}m]
    assert_has section, "Add a space", "orig", "anfs/orig", "The first anfs, kept to read", "can take a minute",
               '<form method="post" action="/anfs/orig/install"', ">Add<"
    spaces = body[%r{<section[^>]*aria-label="Spaces".*?</section>}m]
    assert_has spaces, 'href="/anfs/technical"'
    refute_has spaces, "anfs/orig"
  end

  test "its own page, from the Spaces list's header: the offers, under the organisation and its Spaces" do
    get "/anfs/spaces"
    assert_has last_response.body, 'href="/anfs/spaces/new"', "Add a space"

    get "/anfs/spaces/new"
    assert last_response.ok?
    body = last_response.body
    assert_has body, "<h1", "Add a space", 'aria-label="breadcrumb"', 'href="/anfs/spaces"', "The first anfs",
               'action="/anfs/orig/install"'
    refute_has body, "lgat/next"
  end

  test "while it is added, says so in plain words with its last line; no button" do
    latest["anfs/orig"] = job("anfs/orig", "running", ["space anfs/orig -> ~/x", "  cloned website"])
    get "/anfs/spaces/new"

    assert_has offer, "Adding…", "copying its repositories", "cloned website", 'href="/commands/ab12cd34"'
    refute_has offer, "<form"
  end

  test "a failure says why as wsm says it, with what to do, and Try again" do
    why = "wsm: clone failed: git@github.com:anfs-io/orig.git: no access to it (a private repository, or this " \
          "computer's key is not on your account there): ask its owner for access, then wsm install anfs/orig again"
    latest["anfs/orig"] = job("anfs/orig", "failed", ["ERROR: Repository not found.", why, "  0 cloned"])
    get "/anfs/spaces/new"

    again = "ask its owner for access, then Try again."
    assert_has offer, "orig could not be added.", "anfs-io/orig: No access to it", again, ">Try again<",
               'action="/anfs/orig/install"', "What it printed"
    refute_has offer, "wsm install anfs/orig again", "git@github.com"
  end

  test "a space just added opens from here" do
    latest["anfs/technical"] = job("anfs/technical", "ok", ["  cloned kernel"])
    get "/anfs/spaces/new"
    assert_has last_response.body, "technical is added.", 'href="/anfs/technical"', "Open technical"

    latest["anfs/technical"] = job("anfs/technical", "ok", started_at: Time.now - 7200)
    get "/anfs/spaces/new"
    refute_has last_response.body, "technical is added."
  end
end

# The part itself: its organisation's own space offered last, said to come with any of them
class AddSpacesTest < UiTest
  ORG = Anfs::Organizations::Organization.new(name: "acme", priority: 1, origin: nil, sources: [])

  def row(space, **extra)
    Anfs::Coordinators::Row.from({ "space" => space, "state" => "not installed", "dir" => nil }.merge(extra))
  end

  test "the root space is offered last, its own words; any of them brings it; nothing offered says so" do
    html = Views::Org::AddSpaces.new(org: ORG, offered: [row("acme/mkt", "description" => "Marketing"), row("acme")],
                                     jobs: {}).call
    assert_has html, "Adding any of them adds acme&#39;s own space too.", "Marketing", "acme&#39;s own space: what the"
    assert_operator html.index("acme/mkt"), :<, html.index("acme&#39;s own space:")
    assert_empty Views::Org::AddSpaces.new(org: ORG, offered: []).call
    assert_has Views::Org::AddSpaces.new(org: ORG, offered: [], page: true).call, "Every space acme offers is on"
    refute_has Views::Org::AddSpaces.new(org: ORG, offered: [row("acme/x")], jobs: nil).call, "<form"
  end
end

# A kind of the register the ui has no page of its own for: the catalog's generic pages
class OrganizationKindPagesTest < AppTest
  include OrgPages

  test "lists a kind of the register the ui has no page of its own for, and shows one of it, read only" do
    get "/anfs/people"
    assert last_response.ok?
    body = last_response.body
    assert_has body, "People", 'href="/anfs/people/rob"', "Rob, who runs anfs", "1 people"
    assert_includes @tools.calls, ["anfs.catalog.list", {}]

    get "/anfs/people/rob"
    assert last_response.ok?
    body = last_response.body
    assert_has body, 'id="catalog-resource"', "Rob, who runs anfs", "anfs/rob", "rob@example.com",
               "owner, maintainer", "github", 'href="/anfs/people"'
    get "/anfs/people/nobody"
    assert_equal 404, last_response.status
    get "/anfs/routines"
    assert_has last_response.body, "Routines", "0 routines"
  end

  test "a record type or a kind the register lacks has no catalog page; a kind no plugin offers has" do
    %w[/anfs/items /anfs/nope].each do |path|
      get path
      assert_equal 404, last_response.status, path
    end
    get "/anfs/agents" # agm's plugin is not loaded here: its kind is the catalog's
    assert_has last_response.body, "Agents", "0 agents"
  end

  test "a kind's page whose name has a hyphen has its page updates (rsm's report-definitions)" do
    # the page's updates' address is /updates/org-<key>: a 404 left it with none and an error
    get "/updates/org-report-definitions"
    assert_equal 200, last_response.status
  end
end

# Home's reads (anfs-z1jkv): at once, kept as a plugin's are, a failing one only its part
class OrganizationHomeReadsTest < AppTest
  include OrgPages

  test "reads the root space and the catalog at the same time" do
    latch = Latch.new(2)
    met = Queue.new
    @answer = lambda do |method, params|
      met << [method, latch.meet] if %w[wsm.space.show anfs.catalog.list].include?(method)
      page_answer(method, params)
    end
    get "/anfs"

    assert last_response.ok?
    assert_equal [["anfs.catalog.list", true], ["wsm.space.show", true]],
                 [met.pop(timeout: 5), met.pop(timeout: 5)].sort
  end

  test "keeps wsm show of the root space, until a command run from the ui has ended" do
    get "/anfs"
    get "/anfs"
    tools = @tools
    shows = -> { tools.calls.count { it == ["wsm.space.show", { "space" => "anfs" }] } }
    assert_equal 1, shows.call

    tools.changed!
    get "/anfs"
    assert_equal 2, shows.call
  end

  test "a root space that cannot be read is its part only: the rest of Home is shown" do
    @answer = lambda do |method, params|
      method == "wsm.space.show" ? FakeTools.failure("wsm: busy", exit: 3) : page_answer(method, params)
    end
    get "/anfs"

    assert last_response.ok?
    assert_has last_response.body, 'href="/anfs/technical"', "anfs/orig", 'href="/anfs/packages"'
    refute_has last_response.body, "kernel"
  end
end

# The telemetry stack's tiles are System's (the machine's), never an organisation's Home
class OrganizationHomeObserveTest < AppTest
  include OrgPages

  test "has no tiles to Grafana or GlitchTip, even with their URLs set" do
    org_env.merge!("ANFS_UI_GRAFANA_URL" => "http://localhost:8080/", "ANFS_UI_GLITCHTIP_URL" => "http://localhost:8000/")
    get "/anfs"

    assert last_response.ok?
    refute_has last_response.body, 'aria-label="Observe"', "localhost:8080", "localhost:8000"
  end
end

# A source's and a space's repository's tracked files (anfs-sgokm): /<org>/sources/<label>/<path> and
# /<org>/<space path>/repos/<repo>/<path>, from anfs file show --json (anfs.file.show): a directory's
# entries, Markdown rendered, code with numbered lines, a refusal's note, the raw bytes, 404 for
# what it does not track
class TrackedFileTest < AppTest
  include OrgPages

  def b64(text) = [text].pack("m0")

  # anfs file show --json's shape
  def file(path, text, **extra)
    { "path" => path, "kind" => "file", "type" => "text/plain", "size" => text.bytesize,
      "lines" => text.count("\n"), "binary" => false, "refused" => false, "note" => nil,
      "content" => b64(text), "entries" => [] }.merge(extra)
  end

  DIR = { "path" => ".", "kind" => "dir", "refused" => false, "entries" => [
    { "name" => "docs", "kind" => "dir", "secret" => false },
    { "name" => "README.md", "kind" => "file", "secret" => false },
    { "name" => "local.env", "kind" => "file", "secret" => true }
  ] }.freeze

  def answering(&block)
    @answer = lambda do |method, params|
      next page_answer(method, params) unless method == "anfs.file.show"

      block.call(params)
    end
  end

  test "a source's top lists its tracked entries, each at its page; a secret's name is not a link" do
    answering { |params| DIR.merge("repository" => params["source"]) }
    get "/anfs/sources/kernel"

    assert last_response.ok?
    body = last_response.body
    assert_has body, 'href="/anfs/sources/kernel/docs"', 'href="/anfs/sources/kernel/README.md"', "local.env",
               "not shown"
    refute_has body, 'href="/anfs/sources/kernel/local.env"'
    assert_equal([["anfs.file.show", { "source" => "anfs/kernel", "path" => "" }]],
                 @tools.calls.select { it.first == "anfs.file.show" })
  end

  test "a space's repository's file: its lines numbered, each an anchor; the raw link beside it" do
    answering { file("deployments/workspace.yml", "a: 1\nb: <script>\n", "repository" => "anfs/technical/infra") }
    get "/anfs/technical/repos/infra/deployments/workspace.yml"

    assert last_response.ok?
    body = last_response.body
    assert_has body, 'id="L1"', 'href="#L2"', "b: &lt;script&gt;",
               'href="/anfs/technical/repos/infra/deployments/workspace.yml?raw=1"',
               'href="/anfs/technical/repos/infra/deployments"', 'href="/anfs/technical"'
    refute_has body, "<script>\n"
    assert_includes @tools.calls, ["anfs.file.show", { "repo" => "anfs/technical/infra",
                                                       "path" => "deployments/workspace.yml" }]
  end

  test "Markdown is rendered, its source a view away" do
    answering { file("README.md", "# Title\n\nSome **bold**.\n") }
    get "/anfs/sources/kernel/README.md"

    assert_has last_response.body, "<strong>bold</strong>", 'href="/anfs/sources/kernel/README.md?view=source"'
    get "/anfs/sources/kernel/README.md?view=source"

    assert_has last_response.body, 'id="L3"', "Some **bold**."
  end

  test "a refused file says why, and has no raw bytes" do
    answering do
      { "path" => "x.pem", "kind" => "file", "refused" => true, "note" => "its name is a secret's: not shown",
        "entries" => [] }
    end
    get "/anfs/sources/kernel/x.pem"

    assert_has last_response.body, "Not shown", "its name is a secret&#39;s: not shown"
    refute_has last_response.body, "?raw=1"
    get "/anfs/sources/kernel/x.pem?raw=1"

    assert_equal 404, last_response.status
  end

  test "the raw bytes: text as plain text, nothing in them run" do
    answering { file("index.html", "<script>alert(1)</script>\n", "type" => "text/plain") }
    get "/anfs/sources/kernel/index.html?raw=1"

    assert last_response.ok?
    assert_equal "text/plain; charset=utf-8", last_response["content-type"]
    assert_equal "nosniff", last_response["x-content-type-options"]
    assert_has last_response["content-security-policy"], "sandbox", "default-src 'none'"
    assert_equal "<script>alert(1)</script>\n", last_response.body
  end

  test "what it does not track is a 404, and the path is sent as it was asked, unescaped" do
    answering { FakeTools.failure("anfs: no tracked file or directory '.env' here", exit: 66) }
    get "/anfs/sources/kernel/a%20b/.env"

    assert_equal 404, last_response.status
    assert_includes @tools.calls, ["anfs.file.show", { "source" => "anfs/kernel", "path" => "a b/.env" }]
    answering { FakeTools.failure("anfs: ../x: a path inside the clone", exit: 64) }
    get "/anfs/sources/kernel/%2e%2e/x"

    assert_equal 404, last_response.status
  end

  test "sources are the root space's only, and a path with a control character is asked for never" do
    answering { DIR }
    get "/anfs/technical/sources/kernel"

    assert_equal 404, last_response.status
    get "/anfs/sources/kernel/a%00b"

    assert_equal 404, last_response.status
    assert_empty(@tools.calls.select { it.first == "anfs.file.show" })
  end
end
