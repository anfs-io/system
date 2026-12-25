# frozen_string_literal: true

require "test_helper"

# Skills (anfs-ewljy): psm's list on the shared list page, and a skill's page from psm show
class SkillsTest < AppTest
  # `psm list --json` and `psm show --json`'s shapes (core AGENTS.md's keys table)
  ROWS_LISTED = [
    { "skill" => "anfs/pmm-images", "status" => "ok", "how" => "link", "by" => "stack:anfs/system,manual",
      "name" => "pmm-images", "path" => "/src/anfs/kernel/skills/pmm-images", "asked" => ["anfs/pmm-images"],
      "ref" => "4db0536" },
    { "skill" => "anfs/anfs-ui-page", "status" => "partial", "how" => "link", "by" => "stack:anfs/bus",
      "name" => "anfs-ui-page", "path" => "/src/anfs/kernel/skills/anfs-ui-page", "asked" => [], "ref" => nil },
    { "skill" => "acme/board", "status" => "missing src", "how" => "link", "by" => "manual", "name" => "board",
      "path" => "/src/acme/board/skills/board", "asked" => [], "ref" => nil },
    { "skill" => "owner/repo:find", "status" => "ok", "how" => "npx", "by" => "manual", "name" => "find",
      "path" => "owner/repo", "asked" => [], "ref" => nil }
  ].freeze
  SHOWN = {
    "skill" => "anfs/pmm-images", "status" => "ok", "how" => "link", "by" => %w[stack:anfs/system manual],
    "name" => "pmm-images", "path" => "/src/anfs/kernel/skills/pmm-images",
    "asked" => %w[anfs/pmm-images anfs/old-name], "ref" => "4db0536",
    "links" => [{ "path" => "/home/u/.agents/skills/pmm-images", "state" => "ok" },
                { "path" => "/home/u/.acme-agent/skills/pmm-images", "state" => "missing" }],
    "skill_md" => "---\nname: pmm-images\ndescription: Create pmm VM images.\nlicense: MIT\n---\n\n" \
                  "# pmm images\n\nUse **pmm**. <script>x</script>\n"
  }.freeze

  def setup = header("Host", "localhost")

  def tools
    @tools ||= FakeTools.new do |_method, params|
      next SHOWN if params["skill"] == SHOWN["skill"]

      FakeTools.failure("psm: not installed: #{params["skill"]} (psm ls)")
    end
  end

  def store = (@store ||= store_with("skills" => ROWS_LISTED))
  def jobs = (@jobs ||= FakeJobs.new)

  def app
    @app ||= begin
      store = self.store
      jobs = self.jobs
      rpc = tools
      Class.new(App) { opts.merge!(store:, jobs:, rpc:) }.app
    end
  end

  def body = last_response.body
  def sidebar = body[%r{<aside id="skill-filters".*?</aside>}m]
  def listed = body.scan(/data-skill="([^"]+)"/).flatten
end

class SkillsListTest < SkillsTest
  test "is the shared list page: the title, the count, the facets with their counts, a sort per column" do
    get "/admin/skills"

    assert last_response.ok?
    assert_has body, '<turbo-frame id="skills-page" target="_top">', "<h1>Skills</h1>", "4 skills",
               'class="filter-layout', 'aria-label="Filters"', 'class="filter-fold-line'
    refute_has body, "skills-clear", 'data-controller="filter"' # not the kind's Panel
    assert_has sidebar, "Status", "Source", "Installed by", "Asked for by", 'placeholder="Search skills…"'
    assert_match(/name="source" value="anfs" .*?>2</m, sidebar)
    assert_match(/name="by" value="manual" .*?>3</m, sidebar)
    assert_match(%r{name="by" value="stack:anfs/system" .*?>1<}m, sidebar)
    assert_has body, 'data-sort-key="skill"', 'data-sort-key="source"', 'data-sort-key="status"',
               'href="/admin/skills?sort=skill&dir=asc"'
  end

  test "puts what needs attention first, by name within a status; a header sorts the whole list" do
    get "/admin/skills"
    assert_equal %w[acme/board anfs/anfs-ui-page owner/repo:find anfs/pmm-images], listed

    get "/admin/skills", sort: "skill", dir: "desc"
    assert_equal %w[anfs/pmm-images owner/repo:find acme/board anfs/anfs-ui-page], listed
  end

  test "filters by a facet (the count says so, Clear clears it, the order kept) and by Home's q tokens" do
    get "/admin/skills", source: "anfs", sort: "skill", dir: "asc"
    assert_has body, "2 of 4 skills"
    assert_match %r{<a href="/admin/skills\?sort=skill&dir=asc" [^>]*class="skills-clear}, body
    assert_equal %w[anfs/anfs-ui-page anfs/pmm-images], listed

    get "/admin/skills", q: "status:missing-src"
    assert_equal %w[acme/board], listed

    get "/admin/skills", "how" => "npx"
    assert_equal %w[owner/repo:find], listed
    assert_match %r{name="source" value="owner/repo" .*?>1<}m, sidebar # an npx skill's source is its repo
  end

  test "opens a skill's page from its row, keeping the list's view for the way back" do
    get "/admin/skills", source: "anfs"

    assert_has body, 'href="/admin/skills/anfs/pmm-images?back=%2Fadmin%2Fskills%3Fsource%3Danfs"'
    get "/admin/skills"
    assert_has body, 'href="/admin/skills/anfs/pmm-images"'
  end

  test "keeps the kind's row action, the verb on the row, and answers it with a refresh" do
    store.put("skills", rows_result("skills", ROWS_LISTED + [{ "skill" => "anfs/bye", "status" => "replaced",
                                                               "how" => "link", "by" => "manual", "name" => "bye" }]))
    get "/admin/skills", {}, { "REMOTE_ADDR" => "127.0.0.1" }
    assert_equal [["anfs/bye"], ["anfs/anfs-ui-page"]], body.scan(%r{action="/admin/skills/([^"]+)/install"})

    token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]
    post "/admin/skills/anfs/bye/install", { "_csrf" => token },
         { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
    assert_equal [[Anfs::KINDS.fetch("skills"), "install", "anfs/bye"]], jobs.started
    assert last_response.headers["content-type"].start_with?("text/vnd.turbo-stream.html")
    assert_equal PageUpdates::REFRESH, body
  end

  test "is refreshed whole by its page updates when the list or a command of it changes" do
    watch = App.allocate.send(:watch, "skills")

    assert_nil watch.target
    assert_equal %w[skills], watch.keys
  end

  test "says Loading before the list is read, and why when it failed" do
    store = Anfs::Store.new
    local = Class.new(App) { opts.merge!(store:) }.app
    env = Rack::MockRequest.env_for("/admin/skills", "HTTP_HOST" => "localhost")
    assert_has local.call(env)[2].join, "Loading"

    store.put("skills", Anfs::Result.new(rows: nil, error: "psm: <broken>", exit_code: 2))
    assert_has local.call(env)[2].join, "psm skill list --json failed (exit 2)", "psm: &lt;broken&gt;"
  end
end

# anfs-ucuop: a linked skill's source is an organisation: its skills' page where the ui has it (the
# path, not ?source=); an npx skill's repo, and an organisation the ui has not, only a filter
class SkillsSourceTest < SkillsTest
  def app
    @app ||= begin
      store = self.store
      rpc = tools
      orgs = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => [{ "organization" => "anfs" }] }))
      Class.new(App) { opts.merge!(store:, rpc:, organizations: orgs) }.app
    end
  end

  test "links a source to its organisation's skills where the ui has it, else filters by it" do
    get "/admin/skills"

    assert_match %r{<a href="/anfs/skills"[^>]*>anfs</a>}, body
    refute_has body, 'href="/admin/skills?source=anfs"'
    assert_match %r{href="/admin/skills\?source=acme"[^>]*title="Only source acme"}, body
    assert_match %r{href="/admin/skills\?source=owner%2Frepo"[^>]*title="Only source owner/repo"}, body
    assert_match(/name="source" value="anfs" .*?>2</m, sidebar) # the filter across organisations stays
  end
end

class SkillPageTest < SkillsTest
  test "renders its SKILL.md (the front matter's description as the lead, raw HTML as text) and its properties" do
    get "/admin/skills/anfs/pmm-images"

    assert last_response.ok?
    assert_equal [["psm.skill.show", { "skill" => "anfs/pmm-images" }]], tools.reads
    assert_has body, "<title>pmm-images · anfs</title>", '<h1 class="m-0 text-xl font-semibold">pmm-images</h1>',
               "Create pmm VM images.", "<strong>pmm</strong>", 'class="markdown skill-md"'
    refute_has body, "<script>x", "name: pmm-images"
    facts = body[%r{<dl class="skill-facts.*?</dl>}m]
    assert_has facts, "Source", "anfs", "Installed by", "link", "stack:anfs/system, manual",
               "Asked as", "anfs/old-name", "4db0536", "/src/anfs/kernel/skills/pmm-images",
               "/home/u/.acme-agent/skills/pmm-images", ">missing<", "license", "MIT"
    assert_has body, 'aria-label="breadcrumb"'
    assert_match %r{<a [^>]*href="/admin/skills"[^>]*>Skills</a>}, body
  end

  test "goes back to the list as it was opened from, and only to the list" do
    get "/admin/skills/anfs/pmm-images", back: "/admin/skills?source=anfs&page=2"
    assert_match %r{href="/admin/skills\?source=anfs&page=2"[^>]*>Skills</a>}, body

    get "/admin/skills/anfs/pmm-images", back: "//evil.example/skills"
    assert_match %r{href="/admin/skills"[^>]*>Skills</a>}, body
  end

  test "is a 404 for a skill psm has no record of, and says why another read failed" do
    get "/admin/skills/anfs/nope"
    assert_equal 404, last_response.status

    failing = FakeTools.new { FakeTools.failure("psm: no answer", exit: 124) }
    store = self.store
    broken = Class.new(App) { opts.merge!(store:, rpc: failing) }.app
    response = broken.call(Rack::MockRequest.env_for("/admin/skills/anfs/pmm-images", "HTTP_HOST" => "localhost"))
    assert_has response[2].join, "psm show failed (exit 124)", "psm: no answer"
  end
end

class SkillPageViewTest < UiTest
  test "takes what a space's skill has of the same keys (anfs-iaonu), the rest left out" do
    trail = [["Spaces", "/admin/spaces"], ["lgat/spikes", "/admin/spaces/lgat/spikes"], ["teach", nil]]
    skill = Anfs::SDK::Tools::Wsm::Skill::ShowResult.from(
      "skill" => "lgat/spikes/teach", "name" => "teach", "status" => "ok", "space" => "lgat/spikes",
      "skill_md" => "Plain text, no front matter."
    )
    html = Views::SkillPage.new(trail:, skill:).call

    assert_has html, ">teach</h1>", "Plain text, no front matter.", "lgat/spikes"
    refute_has html, "Linked in", "Commit"
  end

  test "splits the front matter off, and keeps a document whose front matter is not YAML" do
    assert_equal [{ "name" => "a" }, "body"], Views::SkillPage.split("---\nname: a\n---\nbody")
    assert_equal [{}, "body"], Views::SkillPage.split("---\n: [\n---\nbody")
    assert_equal [{}, "no front"], Views::SkillPage.split("no front")
  end
end
