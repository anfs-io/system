# frozen_string_literal: true

require_relative "spec_helper"

# Spaces (anfs-iaonu): wsm's list on the shared list page, a space's page from wsm show, and a
# space's skill's page from wsm skill show (the skill page's view)
RSpec.describe "Spaces" do
  include Rack::Test::Methods

  # `wsm list --json`'s shape (core AGENTS.md's keys table), with the ui's holder
  let(:rows) do
    [
      { "space" => "lgat/spikes", "status" => "ok", "dir" => "#{Dir.home}/spaces/lgat/spikes", "note" => nil,
        "id" => "7angykwsww", "coordinator" => "ok", "holder" => "claude:5a52b1c0 (listening)" },
      { "space" => "lgat/next", "status" => "partial", "dir" => "#{Dir.home}/spaces/lgat/next",
        "note" => "2 missing, 1 leftover, coordinator outdated", "id" => "m7d35btpfe", "coordinator" => "outdated",
        "holder" => nil },
      { "space" => "cnfs/apps", "status" => nil, "dir" => nil, "note" => nil, "id" => "uv73o3ltzq",
        "coordinator" => nil, "holder" => nil },
      { "space" => "rjayroach/evals", "status" => nil, "dir" => nil, "note" => "no id", "id" => nil,
        "coordinator" => nil, "holder" => nil }
    ]
  end
  # `wsm show lgat/spikes --json` (its keys as core AGENTS.md lists them)
  let(:shown) do
    { "space" => "lgat/spikes", "status" => "ok", "dir" => "#{Dir.home}/spaces/lgat/spikes", "note" => nil,
      "id" => "7angykwsww", "coordinator" => "ok",
      "files" => [{ "file" => "space.yml", "status" => "ok" }, { "file" => "notes.md", "status" => "missing" }],
      "links" => [], "containers" => ["web"], "machines" => [],
      "skills" => [{ "skill" => "lgat/spikes/teach", "status" => "ok", "repo" => "mattpocock/skills",
                     "name" => "teach" },
                   { "skill" => "lgat/spikes/*", "status" => "*", "repo" => "owner/repo", "name" => "*" }],
      "repos" => [{ "repository" => "lgat/spikes/anchor", "status" => "unpushed",
                    "url" => "git@github.com:lgat-io/spikes-anchor", "ahead" => "2", "path" => "anchor",
                    "dir" => "#{Dir.home}/spaces/lgat/spikes/anchor", "role" => "code" }],
      "roles" => [], "policy" => [],
      "recorded" => [{ "what" => "coordinator", "recorded" => "claude hooks", "wanted" => "claude hooks" }],
      "space_yml" => <<~YAML }
        # the spikes
        id: 7angykwsww
        repositories:
          - url: git@github.com:lgat-io/spikes-anchor
            path: anchor
        skills:
          - repo: mattpocock/skills
            skills: [teach, wayfinder]
        coordinator:
          window: 5s
      YAML
  end
  # `wsm skill show lgat/spikes/teach --json`
  let(:skill) do
    { "skill" => "lgat/spikes/teach", "status" => "ok", "how" => "npx", "space" => "lgat/spikes",
      "repo" => "mattpocock/skills", "name" => "teach", "path" => "/home/u/spaces/lgat/spikes/.agents/skills/teach",
      "links" => [{ "path" => "/home/u/spaces/lgat/spikes/.claude/skills/teach", "state" => "ok" }],
      "skill_md" => "---\nname: teach\ndescription: Teach the user.\n---\n\n# Teach\n\nExplain **it**.\n" }
  end
  # `wsm show lgat/next --json` (wsm 0.22): partial, its coordinator policy changed since install; its
  # repositories with their roles, its docs store inherited from lgat, its policy as it resolves
  let(:next_shown) do
    { "space" => "lgat/next", "status" => "partial", "dir" => "#{Dir.home}/spaces/lgat/next",
      "note" => "2 missing, coordinator outdated", "id" => "m7d35btpfe", "coordinator" => "outdated",
      "files" => [], "links" => [], "containers" => [], "machines" => [], "skills" => [],
      "repos" => [{ "repository" => "lgat/next/app", "status" => "missing", "url" => "git@github.com:lgat-io/app",
                    "ahead" => nil, "path" => "app", "dir" => "#{Dir.home}/spaces/lgat/next/app", "role" => "code" },
                  { "repository" => "lgat/next/spec", "status" => "clean", "url" => "https://example.com/spec.git",
                    "ahead" => "0", "path" => "spec", "dir" => "#{Dir.home}/spaces/lgat/next/spec",
                    "role" => "reference" }],
      "roles" => [{ "role" => "docs", "repository" => "lgat/docs", "from" => "lgat" },
                  { "role" => "register", "repository" => "lgat/docs", "from" => "default" }],
      "policy" => [
        { "key" => "guard", "value" => "block", "from" => "lgat", "space" => "lgat", "line" => "7", "note" => nil },
        { "key" => "governs", "value" => "lgat/admin", "from" => "own", "space" => "lgat/next", "line" => "5",
          "note" => nil },
        { "key" => "approvals.merge", "value" => "person", "from" => "default", "space" => nil, "line" => nil,
          "note" => nil }
      ],
      "recorded" => [{ "what" => "coordinator", "recorded" => nil, "wanted" => "claude hooks" },
                     { "what" => "anfs", "recorded" => nil, "wanted" => nil }],
      "space_yml" => "id: m7d35btpfe\nrepositories:\n  - url: git@github.com:lgat-io/app\n" \
                     "policy:\n  governs: [lgat/admin]\n" }
  end
  # `wsm repo list --json`'s rows for them (the Repositories kind's)
  let(:repo_rows) do
    [{ "repository" => "lgat/next/app", "status" => "missing", "url" => "git@github.com:lgat-io/app" },
     { "repository" => "lgat/next/spec", "status" => "clean", "url" => "https://example.com/spec.git" }]
  end
  let(:reads) { [] }
  let(:cli) do
    reads = self.reads
    answers = { %w[wsm show lgat/spikes] => shown, %w[wsm skill show lgat/spikes/teach] => skill,
                %w[wsm show lgat/next] => next_shown }
    Class.new do
      define_method(:read) do |*argv|
        reads << argv
        next Anfs::Result.new(rows: answers[argv], error: nil, exit_code: 0) if answers[argv]

        Anfs::Result.new(rows: nil, error: "wsm: nothing defined under #{argv.last}", exit_code: 1)
      end
    end.new
  end
  let(:store) { store_with("spaces" => rows, "repos" => repo_rows) }
  let(:jobs) { instance_double(Anfs::Jobs, latest: {}, all: [], start: nil) }
  let(:plugins) { Anfs::Plugins.new([]) }
  let(:app) do
    store = self.store
    jobs = self.jobs
    cli = self.cli
    plugins = self.plugins
    Class.new(App) { opts.merge!(store:, jobs:, cli:, plugins:) }.app
  end

  before { header "Host", "localhost" }

  def body = last_response.body

  def sidebar = body[%r{<aside id="space-filters".*?</aside>}m]

  def listed = body.scan(/data-space="([^"]+)"/).flatten

  describe "the list" do
    it "is the shared list page: the title, the count, the facets with their counts, a sort per column" do
      get "/spaces"

      expect(last_response).to be_ok
      expect(body).to include('<turbo-frame id="spaces-page" target="_top">', "<h1>Spaces</h1>", "4 spaces",
                              'class="filter-layout', 'class="filter-fold-line')
      expect(sidebar).to include("Status", "Source", "Note", "Coordinator", 'placeholder="Search spaces…"')
      expect(sidebar).to match(/name="source" value="lgat" .*?>2</m)
      expect(sidebar).to match(/name="status" value="not installed" .*?>2</m)
      expect(sidebar).to match(/name="note" value="missing" .*?>1</m)
      expect(sidebar).to match(/name="note" value="coordinator outdated" .*?>1</m)
      expect(sidebar).to match(/name="coordinator" value="listening" .*?>1</m)
      expect(sidebar).to match(/name="coordinator" value="none" .*?>3</m)
      expect(body).to include('data-sort-key="space"', 'data-sort-key="coordinator"', 'data-sort-key="status"',
                              'href="/spaces?sort=space&dir=asc"', "claude:5a52b1c0 (listening)")
    end

    it "puts what needs attention first, by id within a status; a header sorts the whole list" do
      get "/spaces"
      expect(listed).to eq(%w[lgat/next lgat/spikes cnfs/apps rjayroach/evals])

      get "/spaces", sort: "space", dir: "desc"
      expect(listed).to eq(%w[rjayroach/evals lgat/spikes lgat/next cnfs/apps])
    end

    it "filters by a facet (the count says so, Clear clears it) and by Home's q tokens" do
      get "/spaces", source: "lgat"
      expect(body).to include("2 of 4 spaces")
      expect(body).to match(%r{<a href="/spaces" [^>]*class="spaces-clear})
      expect(listed).to eq(%w[lgat/next lgat/spikes])

      get "/spaces", note: "no id"
      expect(listed).to eq(%w[rjayroach/evals])

      get "/spaces", q: "status:not-installed source:cnfs"
      expect(listed).to eq(%w[cnfs/apps])

      get "/spaces", q: "source:lgat"
      expect(body).to include("~/spaces/lgat/spikes")
      expect(body).not_to include(Dir.home)
    end

    it "explains Status and Note, each from the kind" do
      get "/spaces"

      expect(body).to include('popovertarget="help-spaces-note"', 'popovertarget="help-spaces-status"')
      note = body[%r{<div id="help-spaces-note".*?</div>}m]
      expect(note).to include("<strong>Spaces: Note</strong>", "<dt><code>N missing</code></dt>", "wsm id --new")
    end

    it "opens a space's page from its row, keeping the list's view for the way back" do
      get "/spaces", source: "lgat"
      expect(body).to include('href="/spaces/lgat/spikes?back=%2Fspaces%3Fsource%3Dlgat"')
    end

    it "keeps the kind's row actions (install, remove) and answers them with a refresh" do
      get "/spaces", {}, { "REMOTE_ADDR" => "127.0.0.1" }
      expect(body).to include('<form method="delete" action="/spaces/lgat/spikes"',
                              'action="/spaces/cnfs/apps/install"')

      token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      post "/spaces/cnfs/apps/install", { "_csrf" => token },
           { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("spaces"), "install", "cnfs/apps")
      expect(body).to eq(EventStream::REFRESH)
    end

    it "is refreshed whole by its event stream" do
      watch = App.allocate.send(:watch, "spaces")

      expect([watch.target, watch.keys]).to eq([nil, %w[spaces]])
    end
  end

  describe "a space's page" do
    def page = body[%r{<section id="space".*</section>}m]

    it "shows its properties, its space.yml rendered and as written, its skills and repositories" do
      get "/spaces/lgat/spikes"

      expect(last_response).to be_ok
      expect(reads).to eq([%w[wsm show lgat/spikes]])
      expect(body).to include("<title>lgat/spikes · anfs</title>")
      expect(page).to include("7angykwsww", "claude:5a52b1c0 (listening)", "web", "notes.md", ">missing<")
      config = page[%r{<dl class="space-config-keys.*?</dl>\s*<details}m]
      expect(config).to include(">repositories</dt>", "<th", ">url</th>", "git@github.com:lgat-io/spikes-anchor",
                                "teach, wayfinder", ">window</dt>", "5s")
      expect(config).not_to include("# the spikes")
      expect(page).to include("space.yml as written", "# the spikes")
      skills = page[%r{<section class="space-skills.*?</section>}m]
      expect(skills).to include('class="space-skills-scroll', 'href="/spaces/lgat/spikes/skills/teach"',
                                "mattpocock/skills", "every skill of the repository")
      expect(skills.scan("<a ").size).to eq(1)
      repos = page[%r{<section class="space-repos.*?</section>}m]
      expect(repos).to include('class="space-repos-scroll', "anchor", "↑2", ">unpushed<")
      expect(page).not_to include("filter-layout", "<aside")
    end

    it "has a breadcrumb back to the list as it was, and its action" do
      get "/spaces/lgat/spikes", { back: "/spaces?source=lgat" }, { "REMOTE_ADDR" => "127.0.0.1" }

      expect(body).to match(%r{href="/spaces\?source=lgat"[^>]*>Spaces</a>})
      expect(body).to include('href="/spaces/lgat/spikes/skills/teach?back=%2Fspaces%3Fsource%3Dlgat"',
                              '<form method="delete" action="/spaces/lgat/spikes"')
    end

    it "says its status in plain words: what changed since install, the command, and Reinstall, confirmed" do
      get "/spaces/lgat/next", {}, { "REMOTE_ADDR" => "127.0.0.1" }

      status = page[%r{<section class="space-status.*?</section>}m]
      expect(status).to include("2 link(s) or copies missing", "Coordinator settings changed since install",
                                "recorded at install <code>nothing</code>", "space.yml now <code>claude hooks</code>",
                                "[overflow-wrap:anywhere]\">wsm install lgat/next</code>")
      expect(status).not_to include(">anfs:<")
      # one Reinstall, on the first row it puts right, asking first
      expect(status.scan('action="/spaces/lgat/next/install"').size).to eq(1)
      expect(status).to include('data-turbo-confirm="Reinstall lgat/next?"', ">Reinstall<")
      # the old Policy row (the coordinator's state) is gone: the status says it
      expect(page[%r{<dl class="space-facts.*?</dl>}m]).not_to include("Policy", "outdated")

      token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      post "/spaces/lgat/next/install", { "_csrf" => token },
           { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("spaces"), "install", "lgat/next")
      expect(Anfs::KINDS.fetch("spaces").action_command("install", "lgat/next")).to eq(%w[wsm install -y lgat/next])
    end

    it "offers Reinstall only where wsm install puts the note right, and only to a viewer who may act" do
      kind = Anfs::KINDS.fetch("spaces")
      row = rows.find { it["space"] == "lgat/next" }
      expect(kind.fix[row]).to eq(["install", "lgat/next", "Reinstall"])
      expect(kind.fix[row.merge("note" => "1 in the way")]).to be_nil
      expect(kind.fix[row.merge("status" => "ok", "note" => nil)]).to be_nil
      expect(kind.offers?(row, "install", "lgat/next")).to be(true)
      expect(kind.offers?(row, "remove", "lgat/next")).to be(true)

      get "/spaces/lgat/next", {}, { "REMOTE_ADDR" => "10.0.0.5" }
      expect(page).to include("Coordinator settings changed since install")
      expect(page).not_to include(">Reinstall<")
    end

    it "shows its policy as it resolves, each value linked to the line it is written at" do
      get "/spaces/lgat/next"

      policy = page[%r{<section class="space-policy.*?</section>}m]
      expect(policy).to include(">Guard<", ">block</code>", 'href="/spaces/lgat#space-yml-L7" data-turbo="false"',
                                "lgat, line 7", ">Governs<", ">lgat/admin</code>",
                                'href="#space-yml-L5" data-turbo="false"', "this space, line 5",
                                "Approvals: merge", "default")
      expect(page).to include('id="space-yml-L5"', "governs: [lgat/admin]")
    end

    it "shows its roles from above, each repository's role, what governs it, its status and action as Repositories'" do
      get "/spaces/lgat/next", {}, { "REMOTE_ADDR" => "127.0.0.1" }

      repos = page[%r{<section class="space-repos.*?</section>}m]
      roles = repos[%r{<dl class="space-roles.*?</dl>}m]
      expect(roles).to include("Docs store", ">lgat/docs</code>", "inherited from", 'href="/spaces/lgat"',
                               "Register", "the top&#39;s docs store, by default")
      app = repos[%r{<li [^>]*data-repository="lgat/next/app".*?</li>}m]
      expect(app).to include("governed by lgat/docs", ">missing<", 'action="/repos/lgat/next/app/install"',
                             'name="refresh" value="1"', 'href="https://github.com/lgat-io/app"')
      spec = repos[%r{<li [^>]*data-repository="lgat/next/spec".*?</li>}m]
      expect(spec).to include("space-role", ">reference<", "read, never governed", 'href="https://example.com/spec"')
      expect(spec).not_to include("<form")

      token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      post "/repos/lgat/next/app/install", { "_csrf" => token, "refresh" => "1" },
           { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("repos"), "install", "lgat/next/app")
      expect(body).to eq(EventStream::REFRESH)
    end

    it "offers Push on an unpushed repository, as Repositories does: confirmed, answered with a refresh" do
      store.put("repos", Anfs::Result.new(rows: [{ "repository" => "lgat/spikes/anchor", "status" => "unpushed" }],
                                          error: nil, exit_code: 0))
      get "/spaces/lgat/spikes", {}, { "REMOTE_ADDR" => "127.0.0.1" }

      anchor = page[%r{<li [^>]*data-repository="lgat/spikes/anchor".*?</li>}m]
      expect(anchor).to include('action="/repos/lgat/spikes/anchor/push"', 'name="refresh" value="1"', ">Push<",
                                'data-turbo-confirm="Push lgat/spikes/anchor?"')

      token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      post "/repos/lgat/spikes/anchor/push", { "_csrf" => token, "refresh" => "1" },
           { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("repos"), "push", "lgat/spikes/anchor")
      expect(body).to eq(EventStream::REFRESH)
    end

    it "is refreshed whole when the spaces or the repositories change" do
      watch = App.allocate.send(:watch, "space")
      expect([watch.target, watch.keys]).to eq([nil, %w[spaces repos]])
    end

    it "has the sections the plugins add, the space given to each; one that fails says so" do
      plugin = Anfs::Plugin.new("notes", label: "Notes", dir: Dir.mktmpdir, cli: Anfs::CLI.new(bin_dir: Dir.mktmpdir))
      section = Class.new(Phlex::HTML) do
        define_method(:initialize) { |id| @id = id }
        define_method(:view_template) { p(class: "notes-section") { "Notes of #{@id}" } }
      end
      plugin.space_section("Notes") { |space| section.new(space["space"]) if space["space"] == "lgat/next" }
      plugin.space_section("Broken") { |_space| raise "no store" }
      plugins.instance_variable_get(:@plugins)["notes"] = plugin

      get "/spaces/lgat/next"
      expect(page).to include('data-plugin-section="notes"', "<h2", "Notes of lgat/next",
                              "Could not be shown: no store")
      get "/spaces/lgat/spikes"
      expect(page).not_to include("Notes of")
    end

    it "is a 404 for a space wsm does not define" do
      get "/spaces/lgat/nope"
      expect(last_response.status).to eq(404)
    end
  end

  describe "a space's skill" do
    it "is the skill page under the space: Spaces › space › skill, wsm skill show's SKILL.md and links" do
      get "/spaces/lgat/spikes/skills/teach", back: "/spaces?source=lgat"

      expect(last_response).to be_ok
      expect(reads).to eq([%w[wsm skill show lgat/spikes/teach]])
      expect(body).to include("<title>teach · anfs</title>", ">teach</h1>", "Teach the user.", "<strong>it</strong>",
                              "mattpocock/skills", "/home/u/spaces/lgat/spikes/.claude/skills/teach")
      crumbs = body[%r{<nav aria-label="breadcrumb".*?</nav>}m]
      expect(crumbs).to match(%r{href="/spaces\?source=lgat"[^>]*>Spaces</a>})
      expect(crumbs).to include('href="/spaces/lgat/spikes?back=%2Fspaces%3Fsource%3Dlgat"', "teach")
      facts = body[%r{<dl class="skill-facts.*?</dl>}m]
      expect(facts).to include("Space", "lgat/spikes", "Repository", "Installed by", "npx")
      expect(facts).not_to include(">Source<")
    end

    it "is a 404 for a skill the space does not declare, and for a space path's own skills segment" do
      get "/spaces/lgat/spikes/skills/nope"
      expect(last_response.status).to eq(404)
    end
  end

  describe Views::SpaceConfig do
    it "reads a space.yml of two documents as one, and says when it is not a mapping" do
      html = described_class.new("id: abcdefghij\n---\nrepositories:\n  - url: u\n    path: p\n").call
      expect(html).to include(">id</dt>", "abcdefghij", ">repositories</dt>", ">path</th>")
      mixed = described_class.new("skills:\n  - lib/hello\n  - repo: o/r\n    skills: [a, b]\n").call
      expect(mixed).to include('class="space-config-items', "lib/hello", ">repo</span>", "o/r", "a, b")
      expect(described_class.new("- a\n").call).to include("not a mapping")
      expect(described_class.new(": [").call).to include("not a mapping")
    end
  end

  describe Anfs::SpaceFilters do
    it "reads the note's troubles without their counts, and the coordinator's lease" do
      expect(described_class.troubles("note" => "2 missing, 3 leftovers, duplicate id (also a/b), no id"))
        .to eq(["missing", "leftover", "duplicate id", "no id"])
      expect(described_class.troubles("status" => "invalid", "note" => "links: refused")).to eq([])
      expect(described_class.lease("holder" => "claude:1 (working)")).to eq("working")
      expect(described_class.lease("holder" => nil)).to eq("none")
    end
  end

  it "matches a space's id of any depth, never one with a skills segment in it" do
    expect("lgat/tech/web").to match(/\A#{App::SPACE_ID}\z/)
    expect("lgat/skills/x").not_to match(/\A#{App::SPACE_ID}\z/)
    expect("lgat/skillset").to match(/\A#{App::SPACE_ID}\z/)
  end
end
