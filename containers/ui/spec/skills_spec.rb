# frozen_string_literal: true

require_relative "spec_helper"

# Skills (anfs-ewljy): psm's list on the shared list page, and a skill's page from psm show
RSpec.describe "Skills" do
  include Rack::Test::Methods

  # `psm list --json` and `psm show --json`'s shapes (core AGENTS.md's keys table)
  let(:rows) do
    [
      { "skill" => "core/pmm-images", "status" => "ok", "how" => "link", "by" => "stack:core/system,manual",
        "name" => "pmm-images", "path" => "/src/core/skills/pmm-images", "asked" => ["core/pmm-images"],
        "ref" => "4db0536" },
      { "skill" => "core/anfs-ui-page", "status" => "partial", "how" => "link", "by" => "stack:stack/chorus",
        "name" => "anfs-ui-page", "path" => "/src/core/skills/anfs-ui-page", "asked" => [], "ref" => nil },
      { "skill" => "stack/chorus", "status" => "missing src", "how" => "link", "by" => "manual", "name" => "chorus",
        "path" => "/src/stack/skills/chorus", "asked" => [], "ref" => nil },
      { "skill" => "owner/repo:find", "status" => "ok", "how" => "npx", "by" => "manual", "name" => "find",
        "path" => "owner/repo", "asked" => [], "ref" => nil }
    ]
  end
  let(:shown) do
    { "skill" => "core/pmm-images", "status" => "ok", "how" => "link", "by" => %w[stack:core/system manual],
      "name" => "pmm-images", "path" => "/src/core/skills/pmm-images", "asked" => %w[core/pmm-images core/old-name],
      "ref" => "4db0536",
      "links" => [{ "path" => "/home/u/.agents/skills/pmm-images", "state" => "ok" },
                  { "path" => "/home/u/.claude/skills/pmm-images", "state" => "missing" }],
      "skill_md" => "---\nname: pmm-images\ndescription: Create pmm VM images.\nlicense: MIT\n---\n\n" \
                    "# pmm images\n\nUse **pmm**. <script>x</script>\n" }
  end
  let(:reads) { [] }
  let(:cli) do
    reads = self.reads
    shown = self.shown
    Class.new do
      define_method(:read) do |*argv|
        reads << argv
        next Anfs::Result.new(rows: shown, error: nil, exit_code: 0) if argv.last == shown["skill"]

        Anfs::Result.new(rows: nil, error: "psm: not installed: #{argv.last} (psm ls)", exit_code: 1)
      end
    end.new
  end
  let(:store) { store_with("skills" => rows) }
  let(:jobs) { instance_double(Anfs::Jobs, latest: {}, all: [], start: nil) }
  let(:app) do
    store = self.store
    jobs = self.jobs
    cli = self.cli
    Class.new(App) { opts.merge!(store:, jobs:, cli:) }.app
  end

  before { header "Host", "localhost" }

  def body = last_response.body

  def sidebar = body[%r{<aside id="skill-filters".*?</aside>}m]

  describe "the list" do
    it "is the shared list page: the title, the count, the facets with their counts, a sort per column" do
      get "/skills"

      expect(last_response).to be_ok
      expect(body).to include('<turbo-frame id="skills-page" target="_top">', "<h1>Skills</h1>", "4 skills",
                              'class="filter-layout', 'aria-label="Filters"', 'class="filter-fold-line')
      expect(body).not_to include("skills-clear", 'data-controller="filter"') # not the kind's Panel
      expect(sidebar).to include("Status", "Source", "Installed by", "Asked for by", 'placeholder="Search skills…"')
      expect(sidebar).to match(/name="source" value="core" .*?>2</m)
      expect(sidebar).to match(/name="by" value="manual" .*?>3</m)
      expect(sidebar).to match(%r{name="by" value="stack:core/system" .*?>1<}m)
      expect(body).to include('data-sort-key="skill"', 'data-sort-key="source"', 'data-sort-key="status"',
                              'href="/skills?sort=skill&dir=asc"')
    end

    it "puts what needs attention first, by name within a status; a header sorts the whole list" do
      get "/skills"
      expect(body.scan(/data-skill="([^"]+)"/).flatten)
        .to eq(%w[stack/chorus core/anfs-ui-page owner/repo:find core/pmm-images])

      get "/skills", sort: "skill", dir: "desc"
      expect(body.scan(/data-skill="([^"]+)"/).flatten)
        .to eq(%w[core/pmm-images owner/repo:find stack/chorus core/anfs-ui-page])
    end

    it "filters by a facet (the count says so, Clear clears it, the order kept) and by Home's q tokens" do
      get "/skills", source: "core", sort: "skill", dir: "asc"
      expect(body).to include("2 of 4 skills")
      expect(body).to match(%r{<a href="/skills\?sort=skill&dir=asc" [^>]*class="skills-clear})
      expect(body.scan(/data-skill="([^"]+)"/).flatten).to eq(%w[core/anfs-ui-page core/pmm-images])

      get "/skills", q: "status:missing-src"
      expect(body.scan(/data-skill="([^"]+)"/).flatten).to eq(%w[stack/chorus])

      get "/skills", "how" => "npx"
      expect(body.scan(/data-skill="([^"]+)"/).flatten).to eq(%w[owner/repo:find])
      expect(sidebar).to match(%r{name="source" value="owner/repo" .*?>1<}m) # an npx skill's source is its repo
    end

    it "opens a skill's page from its row, keeping the list's view for the way back" do
      get "/skills", source: "core"

      expect(body).to include('href="/skills/core/pmm-images?back=%2Fskills%3Fsource%3Dcore"')
      get "/skills"
      expect(body).to include('href="/skills/core/pmm-images"')
    end

    it "keeps the kind's row action, the verb on the row, and answers it with a refresh" do
      store.put("skills", Anfs::Result.new(rows: rows + [{ "skill" => "stack/bye", "status" => "replaced",
                                                           "how" => "link", "by" => "manual", "name" => "bye" }],
                                           error: nil, exit_code: 0))
      get "/skills", {}, { "REMOTE_ADDR" => "127.0.0.1" }
      expect(body.scan(%r{action="/skills/([^"]+)/install"})).to eq([["stack/bye"], ["core/anfs-ui-page"]])

      token = body[/<meta name="csrf-token" content="([^"]+)"/, 1]
      post "/skills/stack/bye/install", { "_csrf" => token },
           { "REMOTE_ADDR" => "127.0.0.1", "HTTP_ORIGIN" => "http://localhost" }
      expect(jobs).to have_received(:start).with(Anfs::KINDS.fetch("skills"), "install", "stack/bye")
      expect(last_response.headers["content-type"]).to start_with("text/vnd.turbo-stream.html")
      expect(body).to eq(EventStream::REFRESH)
    end

    it "offers no action to a viewer who may not act" do
      get "/skills", {}, { "REMOTE_ADDR" => "192.168.1.20" }

      expect(body).not_to include('/install"')
    end

    it "is refreshed whole by its event stream when the list or a command of it changes" do
      watch = App.allocate.send(:watch, "skills")

      expect(watch.target).to be_nil
      expect(watch.keys).to eq(%w[skills])
    end

    it "says Loading before the list is read, and why when it failed" do
      store = Anfs::Store.new
      local = Class.new(App) { opts.merge!(store:) }.app
      env = Rack::MockRequest.env_for("/skills", "HTTP_HOST" => "localhost")
      expect(local.call(env)[2].join).to include("Loading")

      store.put("skills", Anfs::Result.new(rows: nil, error: "psm: <broken>", exit_code: 2))
      expect(local.call(env)[2].join).to include("psm list --json failed (exit 2)", "psm: &lt;broken&gt;")
    end
  end

  describe "a skill's page" do
    it "renders its SKILL.md (the front matter's description as the lead, raw HTML as text) and its properties" do
      get "/skills/core/pmm-images"

      expect(last_response).to be_ok
      expect(reads).to eq([%w[psm show core/pmm-images]])
      expect(body).to include("<title>pmm-images · anfs</title>",
                              '<h1 class="m-0 text-xl font-semibold">pmm-images</h1>',
                              "Create pmm VM images.", "<strong>pmm</strong>", 'class="markdown skill-md"')
      expect(body).not_to include("<script>x", "name: pmm-images")
      facts = body[%r{<dl class="skill-facts.*?</dl>}m]
      expect(facts).to include("Source", "core", "Installed by", "link", "stack:core/system, manual",
                               "Asked as", "core/old-name", "4db0536", "/src/core/skills/pmm-images",
                               "/home/u/.claude/skills/pmm-images", ">missing<", "license", "MIT")
      expect(body).to include('aria-label="breadcrumb"')
      expect(body).to match(%r{<a [^>]*href="/skills"[^>]*>Skills</a>})
    end

    it "goes back to the list as it was opened from, and only to the list" do
      get "/skills/core/pmm-images", back: "/skills?source=core&page=2"
      expect(body).to match(%r{href="/skills\?source=core&page=2"[^>]*>Skills</a>})

      get "/skills/core/pmm-images", back: "//evil.example/skills"
      expect(body).to match(%r{href="/skills"[^>]*>Skills</a>})
    end

    it "is a 404 for a skill psm has no record of, and says why another read failed" do
      get "/skills/core/nope"
      expect(last_response.status).to eq(404)

      failing = Class.new do
        def read(*) = Anfs::Result.new(rows: nil, error: "psm: no answer", exit_code: 124)
      end.new
      store = self.store
      broken = Class.new(App) { opts.merge!(store:, cli: failing) }.app
      response = broken.call(Rack::MockRequest.env_for("/skills/core/pmm-images", "HTTP_HOST" => "localhost"))
      expect(response[2].join).to include("psm show failed (exit 124)", "psm: no answer")
    end
  end

  describe Views::SkillPage do
    it "takes what a space's skill has of the same keys (anfs-iaonu), the rest left out" do
      trail = [["Spaces", "/spaces"], ["lgat/spikes", "/spaces/lgat/spikes"], ["teach", nil]]
      skill = { "skill" => "lgat/spikes/teach", "name" => "teach", "status" => "ok", "space" => "lgat/spikes",
                "skill_md" => "Plain text, no front matter." }
      html = described_class.new(trail:, skill:).call

      expect(html).to include(">teach</h1>", "Plain text, no front matter.", "lgat/spikes")
      expect(html).not_to include("Linked in", "Commit")
    end

    it "splits the front matter off, and keeps a document whose front matter is not YAML" do
      expect(described_class.split("---\nname: a\n---\nbody")).to eq([{ "name" => "a" }, "body"])
      expect(described_class.split("---\n: [\n---\nbody")).to eq([{}, "body"])
      expect(described_class.split("no front")).to eq([{}, "no front"])
    end
  end
end
