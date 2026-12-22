# frozen_string_literal: true

require "test_helper"

# The organisation-first ui (anfs-ky0g6): the organisations, the catalog read from their sources,
# and their pages under /<org>.
module OrgFixtures
  ORGS = [
    { "organization" => "lgat", "origin" => "lgat-io", "resolve" => "auto", "priority" => 1, "layer" => "machine",
      "ui" => true, "sources" => %w[anfs] },
    { "organization" => "anfs", "origin" => "anfs-io", "resolve" => "auto", "priority" => 2, "layer" => "default",
      "ui" => true, "sources" => %w[kernel extensions] },
    { "organization" => "admin", "origin" => nil, "resolve" => "auto", "priority" => nil, "layer" => "machine",
      "ui" => false, "sources" => [] }
  ].freeze

  def org_tools(orgs = ORGS) = FakeTools.new({ "anfs.organization.list" => orgs })

  # A source's checkout with a blueprint (its contract, two implementations), a target and a
  # blueprint with no contract to read
  def source_dir(root, name)
    File.join(root, name).tap do |dir|
      write_file(dir, "blueprints/static-site/blueprint.yml", <<~YAML)
        description: "A static site served at a hostname over HTTPS"
        categories: [web]
        inputs:
          hostname: {description: "The site's hostname", required: true}
          assets: {description: "The built files", required: true, path: true}
        outputs:
          url: {description: "The site's URL"}
      YAML
      write_file(dir, "blueprints/static-site/cloudflare/main.tf", "# cloudflare\n")
      write_file(dir, "blueprints/static-site/digitalocean/main.tf", "# do\n")
      write_file(dir, "blueprints/static-site/notes/", nil)
      write_file(dir, "targets/cf-prod/target.yml", <<~YAML)
        description: "Cloudflare, production"
        provider: cloudflare
        credentials: {api_token: {env: CF_TOKEN}}
      YAML
      write_file(dir, "blueprints/broken/blueprint.yml", "description: [unclosed\n")
    end
  end

  def write_file(dir, path, text)
    file = File.join(dir, path)
    return FileUtils.mkdir_p(file) if text.nil?

    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, text)
  end

  def source_row(source, path, org: source.split("/").first)
    { "source" => source, "url" => "git@example.com:#{source}", "layer" => "default", "priority" => nil,
      "resolve" => "auto", "organization" => org, "ui" => true, "status" => "clean", "provides" => [], "path" => path }
  end
end

class OrganizationsTest < UiTest
  include OrgFixtures

  test "lists the declared organisations in their order, refusing the ui's words and a plugin's pages" do
    orgs = Anfs::Organizations.new(rpc: org_tools(ORGS + [ORGS.first.merge("organization" => "hello")]),
                                   taken: -> { %w[hello] })

    assert_equal %w[lgat anfs], orgs.all.map(&:name)
    assert_equal %w[admin hello], orgs.refused.map(&:first)
    assert_has orgs.refused.first.last, "one of the ui's own words"
    assert_has orgs.refused.last.last, "the start of a plugin's pages (/hello)"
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
    assert_equal 2, orgs.all.size
    assert_has orgs.error, "no API"
  end

  test "owns an address in its namespace only" do
    assert Anfs::Organizations.owns?("lgat", "lgat/next")
    assert Anfs::Organizations.owns?("lgat", "lgat")
    refute Anfs::Organizations.owns?("lgat", "lgatx/next")
    refute Anfs::Organizations.owns?("", "lgat")
  end

  test "refuses the same words `anfs organization add` refuses" do
    skip "core's checkout is not here" unless CORE

    bash = File.read(File.join(CORE, "distro/lib/anfs/sources.sh"))[/^GITSRC_RESERVED_ORGS="([^"]+)"/, 1]
    assert_equal bash.split, Anfs::Organizations::RESERVED
  end
end

class CatalogTest < UiTest
  include OrgFixtures

  def with_sources
    Dir.mktmpdir do |root|
      rows = [source_row("anfs/extensions", source_dir(root, "extensions")),
              source_row("anfs/kernel", File.join(root, "kernel-missing")),
              source_row("lgat/anfs", source_dir(root, "lgat"))]
      yield Anfs::Catalog.new(store: store_with("sources" => rows)), root
    end
  end

  test "reads an organisation's blueprints from its sources: the contract and the implementations" do
    with_sources do |catalog|
      found = catalog.find("blueprints", "anfs", "static-site")

      assert_attributes found, address: "anfs/static-site", source: "anfs/extensions", status: "ok",
                               description: "A static site served at a hostname over HTTPS", categories: %w[web]
      assert_equal %w[hostname assets], found.map("inputs").keys
      assert_equal %w[cloudflare digitalocean], found.implementations.map(&:first)
      assert_equal %w[broken static-site], catalog.list("blueprints", "anfs").map(&:name).sort
    end
  end

  test "says a contract it cannot read is refused, and which sources it could not read" do
    with_sources do |catalog|
      broken = catalog.find("blueprints", "anfs", "broken")

      assert_equal "refused", broken.status
      refute_nil broken.error
      assert_equal %w[anfs/kernel], catalog.unreadable("anfs")
    end
  end

  test "reads a target, and nothing of another organisation's" do
    with_sources do |catalog|
      assert_attributes catalog.find("targets", "anfs", "cf-prod"), provider: "cloudflare"
      assert_equal %w[cf-prod], catalog.list("targets", "lgat").map(&:name)
      assert_nil catalog.find("targets", "rws", "cf-prod")
      assert_nil catalog.find("blueprints", "anfs", "../etc")
    end
  end

  test "refuses a name two of an organisation's sources define" do
    Dir.mktmpdir do |root|
      rows = [source_row("anfs/extensions", source_dir(root, "a")), source_row("anfs/kernel", source_dir(root, "b"))]
      found = Anfs::Catalog.new(store: store_with("sources" => rows)).find("blueprints", "anfs", "static-site")

      assert_equal "refused", found.status
      assert_has found.error, "defined by two of anfs's sources", "core refuses the name"
    end
  end
end

# The pages under /<org>: an app with two organisations, a source with a blueprint and a target
module OrgPages
  include OrgFixtures

  def setup = header("Host", "localhost")

  def app
    @app ||= begin
      root = @root = Dir.mktmpdir
      sources = [source_row("anfs/extensions", source_dir(root, "extensions"))]
      store = store_with(ROWS.merge("sources" => sources, "spaces" => spaces))
      tools = page_tools
      Class.new(App) do
        opts[:rpc] = tools
        opts[:store] = store
        opts[:jobs] = FakeJobs.new
        opts[:local_only] = false
        opts[:organizations] = Anfs::Organizations.new(rpc: tools)
        opts[:catalog] = Anfs::Catalog.new(store:)
      end.app
    end
  end

  # Its organisations, and `wsm show lgat/next`; anything else fails
  def page_tools
    shown = { "space" => "lgat/next", "status" => "ok", "dir" => "/s/lgat/next", "note" => nil, "id" => "bbbbbbbbbb",
              "coordinator" => nil, "files" => [], "links" => [], "containers" => [], "machines" => [], "skills" => [],
              "repos" => [] }
    FakeTools.new do |method, params|
      next ORGS if method == "anfs.organization.list"
      next shown if [method, params] == ["wsm.show", { "space" => "lgat/next" }]

      FakeTools.failure("wsm: nothing defined under #{params.values.last}")
    end
  end

  def teardown = (FileUtils.rm_rf(@root) if @root)

  def spaces
    [{ "space" => "anfs", "status" => "ok", "dir" => "/s/anfs", "note" => nil, "id" => "aaaaaaaaaa", "holder" => nil },
     { "space" => "anfs/orig", "status" => nil, "dir" => nil, "note" => nil, "id" => nil, "holder" => nil },
     { "space" => "lgat/next", "status" => "ok", "dir" => "/s/lgat/next", "note" => nil, "id" => "bbbbbbbbbb",
       "holder" => nil }]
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

  test "an organisation's Home: its spaces and its catalog, the switcher listing every one and Admin" do
    get "/anfs"

    assert last_response.ok?
    body = last_response.body
    assert_has body, "Organization", 'href="/anfs/spaces/anfs"', 'href="/anfs/spaces/orig"', 'href="/anfs/packages"'
    refute_has body, 'href="/lgat/spaces/next"'
    switcher = body[%r{<details[^>]*org-switcher.*?</details>}m]
    assert_has switcher, 'href="/lgat"', 'href="/anfs"', 'href="/new"', "New organization", 'href="/admin"'
    refute_has switcher, "All"
  end

  test "an organisation's rail: Home, its spaces and events, then its catalog" do
    get "/anfs"

    assert_has rail, 'href="/anfs"', 'href="/anfs/spaces"', 'href="/anfs/events"', 'href="/anfs/packages"',
               'href="/anfs/blueprints"', 'href="/anfs/targets"'
    refute_has rail, 'href="/admin/system"'
  end

  test "a reserved word or an unknown organisation is no organisation's page" do
    get "/nope"
    assert_equal 404, last_response.status
    get "/new"
    assert_has last_response.body, "anfs organization add"
  end
end

# Its catalog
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
    assert_has last_response.body, 'href="/anfs/blueprints/static-site"', "broken"

    get "/anfs/blueprints/static-site"
    body = last_response.body
    assert_has body, "A static site served at a hostname over HTTPS", "web", "Inputs", "hostname", "required, a path",
               "Outputs", "Implementations", "cloudflare", "digitalocean", "main.tf"
    refute_has body, "notes" # a folder with no files is no implementation
    refute_has body, "<form"
  end

  test "shows a target without its credentials' values" do
    get "/anfs/targets/cf-prod"

    assert_has last_response.body, "cloudflare", "api_token"
    refute_has last_response.body, "CF_TOKEN"
  end

  test "lists its spaces only, and opens one in its pages" do
    get "/anfs/spaces"
    assert_has last_response.body, 'href="/anfs/spaces/orig"'
    refute_has last_response.body, "lgat/next"

    get "/lgat/spaces/next"
    assert last_response.ok?
    assert_has last_response.body, 'href="/lgat/spaces"'
    get "/anfs/spaces/next"
    assert_equal 404, last_response.status
  end

  test "keeps Admin's pages under /admin, with the machine's rail" do
    get "/admin/packages"

    assert_has last_response.body, "acme/ppm"
    assert_has rail, 'href="/admin/system"'
  end
end
