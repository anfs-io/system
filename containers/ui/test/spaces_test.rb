# frozen_string_literal: true

require "test_helper"

# Spaces (anfs-iaonu): wsm's list on the shared list page, a space's page from wsm show, and a
# space's skill's page from wsm skill show (the skill page's view)
module SpacesData
  # `wsm list --json`'s shape (core AGENTS.md's keys table), with the ui's holder
  ROWS_LISTED =
    [
      { "space" => "lgat/spikes", "state" => "ok", "status" => "ok", "dir" => "#{Dir.home}/spaces/lgat/spikes",
        "note" => nil, "id" => "7angykwsww", "coordinator" => "ok", "holder" => "acme-agent (live)" },
      { "space" => "lgat/next", "state" => "incomplete", "status" => "partial", "dir" => "#{Dir.home}/spaces/lgat/next",
        "note" => "2 missing, 1 leftover, coordinator outdated", "id" => "m7d35btpfe", "coordinator" => "outdated",
        "next" => "wsm install lgat/next", "reason" => "2 missing, 1 leftover, coordinator setup changed",
        "holder" => nil },
      { "space" => "cnfs/apps", "status" => nil, "dir" => nil, "note" => nil, "id" => "uv73o3ltzq",
        "coordinator" => nil, "holder" => nil },
      { "space" => "rjayroach/evals", "status" => nil, "dir" => nil, "note" => "no id", "id" => nil,
        "coordinator" => nil, "holder" => nil }
    ].freeze
  # `wsm show lgat/spikes --json` (its keys as core AGENTS.md lists them)
  SHOWN =
    { "space" => "lgat/spikes", "status" => "ok", "dir" => "#{Dir.home}/spaces/lgat/spikes", "note" => nil,
      "id" => "7angykwsww", "coordinator" => "ok",
      "files" => [{ "file" => "space.yml", "status" => "ok" }, { "file" => "notes.md", "status" => "missing" }],
      "links" => [], "sections" => { "pcm" => { "containers" => ["web"] }, "pmm" => { "machines" => ["debian-13"] } },
      "skills" => [{ "skill" => "lgat/spikes/teach", "status" => "ok", "repo" => "mattpocock/skills",
                     "name" => "teach" },
                   { "skill" => "lgat/spikes/*", "status" => "*", "repo" => "owner/repo", "name" => "*" }],
      "repos" => [{ "repository" => "lgat/spikes/anchor", "status" => "unpushed",
                    "url" => "git@github.com:lgat-io/spikes-anchor", "ahead" => "2", "path" => "anchor",
                    "dir" => "#{Dir.home}/spaces/lgat/spikes/anchor", "name" => "anchor" }],
      "recorded" => [{ "what" => "coordinator", "recorded" => "acme-agent hooks", "wanted" => "acme-agent hooks" }],
      "space_yml" => <<~YAML }.freeze
        # the spikes
        id: 7angykwsww
        repositories:
          - url: git@github.com:lgat-io/spikes-anchor
            path: anchor

        # psm: the skills the space declares
        psm:
          skills:
            - repo: mattpocock/skills
              skills: [teach, wayfinder]

        # pcm: the containers the space runs
        pcm:
          containers: [web]

        # pmm: the machines the space runs
        pmm:
          machines: [debian-13]

        # agm: the agents that work in the space, what their sessions get, the hooks around them
        agm:
          agents:
            coordinator:
              window: 5s
      YAML
  # `wsm skill show lgat/spikes/teach --json`
  SKILL =
    { "skill" => "lgat/spikes/teach", "status" => "ok", "how" => "npx", "space" => "lgat/spikes",
      "repo" => "mattpocock/skills", "name" => "teach", "path" => "/home/u/spaces/lgat/spikes/.agents/skills/teach",
      "links" => [{ "path" => "/home/u/spaces/lgat/spikes/.acme-agent/skills/teach", "state" => "ok" }],
      "skill_md" => "---\nname: teach\ndescription: Teach the user.\n---\n\n# Teach\n\nExplain **it**.\n" }.freeze
  # `wsm show lgat/next --json` (wsm 0.23): partial, its coordinator policy changed since install; its
  # repositories by name (spec's path not its name)
  NEXT_SHOWN =
    { "space" => "lgat/next", "state" => "incomplete", "status" => "partial", "dir" => "#{Dir.home}/spaces/lgat/next",
      "note" => "2 missing, coordinator outdated", "id" => "m7d35btpfe", "coordinator" => "outdated",
      "next" => "wsm install lgat/next", "reason" => "2 missing, coordinator setup changed",
      "files" => [], "links" => [], "sections" => { "agm" => { "hooks" => {} } }, "skills" => [],
      "repos" => [{ "repository" => "lgat/next/app", "status" => "missing", "url" => "git@github.com:lgat-io/app",
                    "ahead" => nil, "path" => "app", "dir" => "#{Dir.home}/spaces/lgat/next/app", "name" => "app" },
                  { "repository" => "lgat/next/refs/spec", "status" => "clean", "url" => "https://example.com/spec.git",
                    "ahead" => "0", "path" => "refs/spec", "dir" => "#{Dir.home}/spaces/lgat/next/refs/spec",
                    "name" => "spec" }],
      "recorded" => [{ "what" => "coordinator", "recorded" => nil, "wanted" => "acme-agent hooks" },
                     { "what" => "anfs", "recorded" => nil, "wanted" => nil }],
      "space_yml" => "id: m7d35btpfe\nrepositories:\n  - url: git@github.com:lgat-io/app\n" \
                     "agm:\n  hooks:\n    before-edit:\n      guard:\n        level: block\n" }.freeze
  # `wsm repo list --json`'s rows for them (the Repositories kind's)
  REPO_ROWS =
    [{ "repository" => "lgat/next/app", "status" => "missing", "url" => "git@github.com:lgat-io/app" },
     { "repository" => "lgat/next/refs/spec", "status" => "clean", "url" => "https://example.com/spec.git" }].freeze
end

# The app with Spaces' rows and repositories, wsm's show reads answered, as this machine
class SpacesTest < AppTest
  include SpacesData

  ANSWERS = { ["wsm.space.show", { "space" => "lgat/spikes" }] => SHOWN,
              ["wsm.skill.show", { "skill" => "lgat/spikes/teach" }] => SKILL,
              ["wsm.space.show", { "space" => "lgat/next" }] => NEXT_SHOWN }.freeze

  def setup = header("Host", "localhost")

  def tools
    @tools ||= FakeTools.new do |method, params|
      ANSWERS.fetch([method, params]) { FakeTools.failure("wsm: nothing defined under #{params.values.last}") }
    end
  end

  def store = (@store ||= store_with("spaces" => ROWS_LISTED, "repos" => REPO_ROWS))
  def jobs = (@jobs ||= FakeJobs.new)
  def plugins = (@plugins ||= Anfs::Plugins.new([], rpc: tools))

  def app
    @app ||= begin
      store = self.store
      jobs = self.jobs
      rpc = tools
      plugins = self.plugins
      Class.new(App) { opts.merge!(store:, jobs:, rpc:, plugins:) }.app
    end
  end

  def body = last_response.body
  def reads = tools.reads
  def sidebar = body[%r{<aside id="space-filters".*?</aside>}m]
  def listed = body.scan(/data-space="([^"]+)"/).flatten
  def page = body[%r{<section id="space".*</section>}m]
  def token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]

  # A row's action from this machine, its CSRF token the page's
  def post_here(path, params = {})
    post path, { "_csrf" => token }.merge(params), { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
  end
end

class SpacesListTest < SpacesTest
  test "is the shared list page: the title, the count, the facets with their counts, a sort per column" do
    get "/admin/spaces"

    assert last_response.ok?
    assert_has body, '<turbo-frame id="spaces-page" target="_top">', "<h1>Spaces</h1>", "4 spaces",
               'class="filter-layout', 'class="filter-fold-line'
    assert_has sidebar, "Status", "Source", "Note", "Coordinator", 'placeholder="Search spaces…"'
    assert_match(/name="source" value="lgat" .*?>2</m, sidebar)
    assert_match(/name="status" value="not installed" .*?>2</m, sidebar)
    assert_match(/name="note" value="missing" .*?>1</m, sidebar)
    assert_match(/name="note" value="coordinator outdated" .*?>1</m, sidebar)
    assert_match(/name="coordinator" value="live" .*?>1</m, sidebar)
    assert_match(/name="coordinator" value="none" .*?>3</m, sidebar)
    assert_has body, 'data-sort-key="space"', 'data-sort-key="coordinator"', 'data-sort-key="status"',
               'href="/admin/spaces?sort=space&dir=asc"', "acme-agent (live)"
  end

  test "puts what needs attention first, by id within a status; a header sorts the whole list" do
    get "/admin/spaces"
    assert_equal %w[lgat/next lgat/spikes cnfs/apps rjayroach/evals], listed

    get "/admin/spaces", sort: "space", dir: "desc"
    assert_equal %w[rjayroach/evals lgat/spikes lgat/next cnfs/apps], listed
  end

  test "filters by a facet (the count says so, Clear clears it) and by Home's q tokens" do
    get "/admin/spaces", source: "lgat"
    assert_has body, "2 of 4 spaces"
    # a source the ui has no organisation of is only a filter (one it has: its list, OrgPages's test)
    assert_match %r{href="/admin/spaces\?source=lgat"[^>]*title="Only source lgat"}, body
    assert_match %r{<a href="/admin/spaces" [^>]*class="spaces-clear}, body
    assert_equal %w[lgat/next lgat/spikes], listed

    get "/admin/spaces", note: "no id"
    assert_equal %w[rjayroach/evals], listed

    get "/admin/spaces", q: "status:not-installed source:cnfs"
    assert_equal %w[cnfs/apps], listed

    get "/admin/spaces", q: "source:lgat"
    assert_has body, "~/spaces/lgat/spikes"
    refute_has body, Dir.home
  end

  test "explains Status and Note, each from the kind" do
    get "/admin/spaces"

    assert_has body, 'popovertarget="help-spaces-note"', 'popovertarget="help-spaces-status"'
    note = body[%r{<div id="help-spaces-note".*?</div>}m]
    assert_has note, "<strong>Spaces: Note</strong>", "<dt><code>N missing</code></dt>", "wsm id create"
  end

  test "opens a space's page from its row, keeping the list's view for the way back" do
    get "/admin/spaces", source: "lgat"
    assert_has body, 'href="/admin/spaces/lgat/spikes?back=%2Fadmin%2Fspaces%3Fsource%3Dlgat"'
  end

  test "keeps the kind's row actions (install, remove) and answers them with a refresh" do
    get "/admin/spaces", {}, { "REMOTE_ADDR" => "127.0.0.1" }
    assert_has body, '<form method="delete" action="/admin/spaces/lgat/spikes"',
               'action="/admin/spaces/cnfs/apps/install"'

    post_here "/admin/spaces/cnfs/apps/install"
    assert_equal [[Anfs::KINDS.fetch("spaces"), "install", "cnfs/apps"]], jobs.started
    assert_equal PageUpdates::REFRESH, body
  end

  test "is refreshed whole by its page updates" do
    watch = App.allocate.send(:watch, "spaces")

    assert_equal [nil, %w[spaces]], [watch.target, watch.keys]
  end
end

class SpacePageTest < SpacesTest
  test "shows its properties, its space.yml rendered and as written, its skills and repositories" do
    get "/admin/spaces/lgat/spikes"

    assert last_response.ok?
    assert_equal [["wsm.space.show", { "space" => "lgat/spikes" }]], reads
    assert_has body, "<title>lgat/spikes · anfs</title>"
    assert_has page[%r{<dl class="space-facts.*?</dl>}m], "7angykwsww", "acme-agent (live)", "notes.md", ">missing<",
               ">Containers</dt>", ">web</dd>", ">Machines</dt>", ">debian-13</dd>"
    config = page[%r{<dl class="space-config-keys.*?</dl>\s*<details}m]
    assert_has config, ">repositories</dt>", "<th", ">url</th>", "git@github.com:lgat-io/spikes-anchor",
               ">psm</dt>", "teach, wayfinder", ">agm</dt>", ">window</dt>", "5s"
    refute_has config, "# the spikes"
    assert_has page, "space.yml as written", "# the spikes"
    skills = page[%r{<section class="space-skills.*?</section>}m]
    assert_has skills, 'class="space-skills-scroll', 'href="/admin/spaces/lgat/spikes/skills/teach"',
               "mattpocock/skills", "every skill of the repository"
    assert_equal 1, skills.scan("<a ").size
    repos = page[%r{<section class="space-repos.*?</section>}m]
    assert_has repos, 'class="space-repos-scroll', "anchor", "↑2", ">unpushed<"
    refute_has page, "filter-layout", "<aside"
  end

  test "has a breadcrumb back to the list as it was, and its action" do
    get "/admin/spaces/lgat/spikes", { back: "/admin/spaces?source=lgat" }, { "REMOTE_ADDR" => "127.0.0.1" }

    assert_match %r{href="/admin/spaces\?source=lgat"[^>]*>Spaces</a>}, body
    assert_has body, 'href="/admin/spaces/lgat/spikes/skills/teach?back=%2Fadmin%2Fspaces%3Fsource%3Dlgat"',
               '<form method="delete" action="/admin/spaces/lgat/spikes"'
  end

  test "says its status in plain words: what changed since install, the command, and Reinstall, confirmed" do
    get "/admin/spaces/lgat/next", {}, { "REMOTE_ADDR" => "127.0.0.1" }

    status = page[%r{<section class="space-status.*?</section>}m]
    assert_has status, "2 link(s) or copies missing", "Coordinator settings changed since install",
               "recorded at install <code>nothing</code>", "space.yml now <code>acme-agent hooks</code>",
               "[overflow-wrap:anywhere]\">wsm install lgat/next</code>"
    refute_has status, ">anfs:<"
    # one Reinstall, on the first row it puts right, asking first
    assert_equal 1, status.scan('action="/admin/spaces/lgat/next/install"').size
    assert_has status, 'data-turbo-confirm="Reinstall lgat/next?"', ">Reinstall<"
    # the coordinator's state is the status's to say: no Policy row
    refute_has page[%r{<dl class="space-facts.*?</dl>}m], "Policy", "outdated"

    post_here "/admin/spaces/lgat/next/install"
    assert_equal [[Anfs::KINDS.fetch("spaces"), "install", "lgat/next"]], jobs.started
    assert_equal Anfs::Request.of("wsm.space.install", spec: "lgat/next"),
                 Anfs::KINDS.fetch("spaces").action_call("install", "lgat/next")
  end

  test "offers Reinstall only where NEXT is wsm install (incomplete, stale), and only to a viewer who may act" do
    kind = Anfs::KINDS.fetch("spaces")
    row = typed_rows("spaces", ROWS_LISTED).find { it.space == "lgat/next" }
    assert_equal [%w[install lgat/next Reinstall]] * 2,
                 [row, row.with(state: "stale", next: "wsm install lgat/next; wsm id create lgat/next")].map(&kind.fix)
    assert_equal [nil] * 4, [row.with(next: "wsm install -f lgat/next"), row.with(next: "wsm id create lgat/next"),
                             row.with(state: "ok", next: nil), row.with(state: "invalid")].map(&kind.fix)
    assert kind.offers?(row, "install", "lgat/next")
    assert kind.offers?(row, "remove", "lgat/next")

    get "/admin/spaces/lgat/next", {}, { "REMOTE_ADDR" => "10.0.0.5" }
    assert_has page, "Coordinator settings changed since install"
    refute_has page, ">Reinstall<"
  end

  test "shows each repository by its name (its path where it differs), its status and action; no roles or policy" do
    get "/admin/spaces/lgat/next", {}, { "REMOTE_ADDR" => "127.0.0.1" }

    refute_has page, "space-policy", "space-roles", "space-role", "governed by"
    repos = page[%r{<section class="space-repos.*?</section>}m]
    app = repos[%r{<li [^>]*data-repository="lgat/next/app".*?</li>}m]
    assert_has app, ">app<", ">missing<", 'action="/admin/repos/lgat/next/app/install"', 'name="refresh" value="1"',
               'href="https://github.com/lgat-io/app"'
    spec = repos[%r{<li [^>]*data-repository="lgat/next/refs/spec".*?</li>}m]
    assert_has spec, ">spec<", ">refs/spec<", 'href="https://example.com/spec"'
    refute_has spec, "<form"

    post_here "/admin/repos/lgat/next/app/install", "refresh" => "1"
    assert_equal [[Anfs::KINDS.fetch("repos"), "install", "lgat/next/app"]], jobs.started
    assert_equal PageUpdates::REFRESH, body
  end

  test "offers Push on an unpushed repository, as Repositories does: confirmed, answered with a refresh" do
    store.put("repos", rows_result("repos", [{ "repository" => "lgat/spikes/anchor", "status" => "unpushed" }]))
    get "/admin/spaces/lgat/spikes", {}, { "REMOTE_ADDR" => "127.0.0.1" }

    anchor = page[%r{<li [^>]*data-repository="lgat/spikes/anchor".*?</li>}m]
    assert_has anchor, 'action="/admin/repos/lgat/spikes/anchor/push"', 'name="refresh" value="1"', ">Push<",
               'data-turbo-confirm="Push lgat/spikes/anchor?"'

    post_here "/admin/repos/lgat/spikes/anchor/push", "refresh" => "1"
    assert_equal [[Anfs::KINDS.fetch("repos"), "push", "lgat/spikes/anchor"]], jobs.started
    assert_equal PageUpdates::REFRESH, body
  end

  test "is refreshed whole when the spaces or the repositories change" do
    watch = App.allocate.send(:watch, "space")
    assert_equal [nil, %w[spaces repos]], [watch.target, watch.keys]
  end

  test "has the sections the plugins add, the space given to each; one that fails says so" do
    plugin = Anfs::Plugin.new("notes", label: "Notes", dir: Dir.mktmpdir, rpc: tools)
    section = Class.new(Phlex::HTML) do
      define_method(:initialize) { |id| @id = id }
      define_method(:view_template) { p(class: "notes-section") { "Notes of #{@id}" } }
    end
    plugin.space_section("Notes") { |space| section.new(space.space) if space.space == "lgat/next" }
    plugin.space_section("Broken") { |_space| raise "no store" }
    plugins.instance_variable_get(:@plugins)["notes"] = plugin

    get "/admin/spaces/lgat/next"
    assert_has page, 'data-plugin-section="notes"', "<h2", "Notes of lgat/next", "Could not be shown: no store"
    get "/admin/spaces/lgat/spikes"
    refute_has page, "Notes of"
  end

  test "is a 404 for a space wsm does not define" do
    get "/admin/spaces/lgat/nope"
    assert_equal 404, last_response.status
  end
end

class SpaceSkillTest < SpacesTest
  test "is the skill page under the space: Spaces › space › skill, wsm skill show's SKILL.md and links" do
    get "/admin/spaces/lgat/spikes/skills/teach", back: "/admin/spaces?source=lgat"

    assert last_response.ok?
    assert_equal [["wsm.skill.show", { "skill" => "lgat/spikes/teach" }]], reads
    assert_has body, "<title>teach · anfs</title>", ">teach</h1>", "Teach the user.", "<strong>it</strong>",
               "mattpocock/skills", "/home/u/spaces/lgat/spikes/.acme-agent/skills/teach"
    crumbs = body[%r{<nav aria-label="breadcrumb".*?</nav>}m]
    assert_match %r{href="/admin/spaces\?source=lgat"[^>]*>Spaces</a>}, crumbs
    assert_has crumbs, 'href="/admin/spaces/lgat/spikes?back=%2Fadmin%2Fspaces%3Fsource%3Dlgat"', "teach"
    facts = body[%r{<dl class="skill-facts.*?</dl>}m]
    assert_has facts, "Space", "lgat/spikes", "Repository", "Installed by", "npx"
    refute_has facts, ">Source<"
  end

  test "is a 404 for a skill the space does not declare, and for a space path's own skills segment" do
    get "/admin/spaces/lgat/spikes/skills/nope"
    assert_equal 404, last_response.status
  end
end

class SpaceConfigTest < UiTest
  test "reads a space.yml of two documents as one, and says when it is not a mapping" do
    html = Views::SpaceConfig.new("id: abcdefghij\n---\nrepositories:\n  - url: u\n    path: p\n").call
    assert_has html, ">id</dt>", "abcdefghij", ">repositories</dt>", ">path</th>"
    mixed = Views::SpaceConfig.new("psm:\n  skills:\n    - lib/hello\n    - repo: o/r\n      skills: [a, b]\n").call
    assert_has mixed, 'class="space-config-items', "lib/hello", ">repo</span>", "o/r", "a, b"
    assert_has Views::SpaceConfig.new("- a\n").call, "not a mapping"
    assert_has Views::SpaceConfig.new(": [").call, "not a mapping"
  end
end

# A space's Status, by its state (wsm show's state and reason)
class SpaceStatusTest < UiTest
  def status(fields) = Views::SpaceStatus.new(space: row_of("spaces", { "space" => "rws" }.merge(fields))).call

  test "an incomplete space: a row per reason, the repos and skill links too; ok and not installed: none" do
    html = status("state" => "incomplete", "status" => "partial", "next" => "wsm install rws; wsm id create rws",
                  "reason" => "1 repo missing, 2 skill links missing; no id")
    assert_has html, "1 repo(s) not cloned or not linked", "2 skill link(s) missing", "No id in space.yml",
               "wsm id create rws", "wsm install rws"
    refute_has status("state" => "ok", "status" => "ok"), "space-problem"
    refute_has status("state" => "not installed", "status" => "not installed", "reason" => "to use it here"),
               "space-problem"
  end

  test "an invalid space: its first error, and wsm validate" do
    html = status("state" => "invalid", "status" => "invalid", "reason" => "repositories: must be a list")
    assert_has html, "space.yml is refused", "repositories: must be a list", "wsm validate rws"
  end
end

class SpaceFiltersTest < UiTest
  test "reads the note's troubles without their counts, and the coordinator's lease" do
    assert_equal ["missing", "leftover", "duplicate id", "no id"],
                 Anfs::SpaceFilters.troubles(row_of("spaces",
                                                    "note" => "2 missing, 3 leftovers, duplicate id (also a/b), no id"))
    assert_equal [], Anfs::SpaceFilters.troubles(row_of("spaces", "status" => "invalid", "note" => "links: refused"))
    assert_equal "live", Anfs::SpaceFilters.lease(row_of("spaces", "holder" => "acme-agent:1 (live)"))
    assert_equal "none", Anfs::SpaceFilters.lease(row_of("spaces", "holder" => nil))
  end

  test "matches a space's id of any depth, never one with a skills segment in it" do
    assert_match(/\A#{App::SPACE_ID}\z/, "lgat/tech/web")
    refute_match(/\A#{App::SPACE_ID}\z/, "lgat/skills/x")
    assert_match(/\A#{App::SPACE_ID}\z/, "lgat/skillset")
  end
end
