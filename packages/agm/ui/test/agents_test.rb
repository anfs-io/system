# frozen_string_literal: true

# The Agents plugin (anfs-1msga): a space's long-running agents (agm status, a list page of the
# shared parts), one of them (its state, session, spend, runs; up and down as jobs; agm attach as a
# command to run), the definitions (agm list, agm show), a space's section, the rail's count, an
# organisation's pages. The reads are agm's real --json (test/fixtures/*.json, recorded from a temp
# HOME as agm's own bats tests set one up: an organisation mine, spaces mine and mine/marketing,
# stub harnesses h1 and h2, a stub session host sh1; anfsd's records written by hand: coordinator
# running, writer crashed, editor not started). No agm runs here.
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

class AgmAgentsBase < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  # Another organisation's agent beside mine's, for an organisation's pages to leave out
  def status
    @status ||= fixture("status.json") + [fixture("status.json").first.merge("agent" => "other/coordinator",
                                                                             "space" => "other")]
  end

  def fixtures
    @fixtures ||= {
      "agm.status" => status,
      "agm.run.list" => fixture("run-list.json"),
      "agm.list" => fixture("list.json"),
      ["agm.show", { "agent" => "mine/coordinator" }] => fixture("show-coordinator.json"),
      # the space mine/marketing, for the ui's organisation pages to know it (/mine/marketing/agents)
      ["wsm.show", { "space" => "mine/marketing" }] => fixture("wsm-show-mine-marketing.json")
    }
  end

  def body = last_response.body

  def rows(name) = body.scan(/<tr class="#{name}-row[^"]*" data-id="([^"]+)"/).flatten

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end
end

class AgmAgentsListTest < AgmAgentsBase
  test "lists every space's long-running agents, their state, session and spend, with the facets' counts" do
    get "/admin/agents"

    assert_predicate last_response, :ok?
    assert_equal %w[mine/coordinator mine/marketing/editor mine/marketing/writer other/coordinator], rows("agents")
    assert_has body, "4 agents", "0.73 of 2.00", ">headless<", "crashed (five ends in ten minutes)",
               'href="/admin/agents/mine/marketing/writer"', 'href="/admin/agents/definitions"'
    assert_match(%r{name="space" value="mine/marketing"[^>]*>.*?>2<}m, body)
    assert_match(/name="state" value="crashed"/, body)
  end

  test "filters by space (?space=, one space's agents) and state, with Clear; sorts by spend" do
    get "/admin/agents", space: "mine/marketing"

    assert_equal %w[mine/marketing/editor mine/marketing/writer], rows("agents")
    assert_has body, "2 of 4 agents", "Clear the filters"
    get "/admin/agents?state=crashed"

    assert_equal %w[mine/marketing/writer], rows("agents")
    get "/admin/agents?sort=spent&dir=desc"

    assert_equal "mine/coordinator", rows("agents").first
    assert_has body, 'aria-sort="descending"'
  end

  test "says what failed when agm does not answer" do
    fixtures["agm.status"] = { "exit" => 69, "error" => "agm: anfsd's state is not readable" }
    get "/admin/agents"

    assert_has body, "agm did not answer", "anfsd&#39;s state is not readable"
  end

  test "the rail: Agents in Work, its count the agents that need someone; Harnesses in Toolkit" do
    get "/admin/agents"

    assert_has body, 'href="/admin/agents"', 'href="/admin/harnesses"', 'href="/admin/harnesses/hosts"',
               'href="/admin/harnesses/drift"'
    assert_equal 1, ui.opts[:plugins].first.count(ui.opts[:plugins].first.navs.first)
  end
end

class AgmAgentShowTest < AgmAgentsBase
  test "an interactive agent: its state, session, spend, definition, runs, up and down, agm attach to run" do
    get "/admin/agents/mine/coordinator"

    assert_predicate last_response, :ok?
    assert_has body, "<h1", "coordinator", "in mine", "interactive", "0.73 of 2.00", "4242",
               'href="/admin/agents/definitions/mine/coordinator"', "agm attach mine/coordinator",
               "agm run logs mine/coordinator -f", 'class="agents-up"', 'class="agents-down"',
               'name="state" value="up"', 'action="/admin/agents/mine/coordinator"'
    assert_equal %w[01a16a00-0000-7000-8000-00000000aaa1],
                 body.scan(/class="agents-run[^"]*" data-id="([^"]+)"/).flatten
  end

  test "a headless agent has no session to join; its runs are its space's and role's" do
    get "/admin/agents/mine/marketing/writer"

    assert_has body, "Headless", "agm run logs mine/marketing/writer -f", "failed (timeout)"
    refute_has body, "agm attach"
  end

  test "an agent no space runs is 404; read only (not this machine): no up or down" do
    get "/admin/agents/mine/nobody"

    assert_equal 404, last_response.status
    ui.opts[:local_only] = false
    get "/admin/agents/mine/coordinator", {}, "REMOTE_ADDR" => "100.64.0.9"

    assert_has body, "Read only here"
    refute_has body, 'class="agents-up"'
  end
end

# Up and down: PATCH /admin/agents/<space>/<role> with state=, a job running agm up or agm down
class AgmAgentWritesTest < AgmAgentsBase
  test "up and down are agm up and agm down for its space and role, as jobs" do
    write "/admin/agents/mine/marketing/writer", { state: "up" }

    assert_predicate last_response, :ok?
    write "/admin/agents/mine/coordinator", { state: "down" }

    assert_equal [{ request: Anfs::Request.of("agm.up", space: "mine/marketing", agent: "writer"),
                    subject: "mine/marketing/writer", verb: "up" },
                  { request: Anfs::Request.of("agm.down", space: "mine", agent: "coordinator"),
                    subject: "mine/coordinator", verb: "down" }], plugin_jobs.started
  end

  test "refuses anything else: another state, none, an agent no space runs" do
    [["/admin/agents/mine/coordinator", { state: "restart" }], ["/admin/agents/mine/coordinator", {}],
     ["/admin/agents/mine/nobody", { state: "up" }]].each do |path, params|
      write path, params

      assert_includes [404, 422], last_response.status, [path, params].inspect
    end
    assert_empty plugin_jobs.started
  end

  test "refuses a write without the session's token" do
    write "/admin/agents/mine/coordinator", { state: "up" }, token: "nope"

    assert_equal 403, last_response.status
    assert_empty plugin_jobs.started
  end
end

class AgmDefinitionsTest < AgmAgentsBase
  test "lists the definitions: valid or not, how each runs, a broken one's error" do
    get "/admin/agents/definitions"

    assert_predicate last_response, :ok?
    assert_equal %w[mine/broken mine/coordinator mine/writer], rows("definitions")
    assert_has body, "3 definitions", "has no key colour", 'href="/admin/agents/definitions/mine/coordinator"', "$5"
    get "/admin/agents/definitions?status=invalid"

    assert_equal %w[mine/broken], rows("definitions")
  end

  test "one definition: what it gets, the spaces that run it (a long-running one linked)" do
    get "/admin/agents/definitions/mine/coordinator"

    assert_predicate last_response, :ok?
    assert_has body, "The coordinator", "mine/dsm", "grafana", "report.created, run.*", "$5",
               '<a href="/admin/agents/mine/coordinator">mine/coordinator</a>'
  end
end

# A space's page (anfs/ui's space_section): its long-running agents, none for one that runs none
class AgmSpaceSectionTest < AgmAgentsBase
  def section = body[%r{<section [^>]*data-plugin-section="agents".*?</section>}m]

  test "a space's page lists its agents with links; a space with none has no section" do
    fixtures[["wsm.show", { "space" => "mine/marketing" }]] = fixture("wsm-show-mine-marketing.json")
    fixtures[["wsm.show", { "space" => "lone" }]] = fixture("wsm-show-mine-marketing.json").merge("space" => "lone")
    get "/admin/spaces/mine/marketing"

    assert_predicate last_response, :ok?
    assert_has section, 'href="/admin/agents/mine/marketing/writer"', "crashed", "headless",
               'href="/admin/agents?space=mine%2Fmarketing"'
    get "/admin/spaces/lone"

    assert_nil section
  end
end

# In an organisation (anfs/ui's organisation pages, anfs-r569a): a space's agents are its resource,
# /<org>/<space path>/agents (the root space's at /<org>/agents), an agent at .../agents/<role>;
# Admin's list links each to its space's page
class AgmOrganizationTest < AgmAgentsBase
  def setup
    super
    orgs = [{ "organization" => "mine", "origin" => nil, "resolve" => "auto", "priority" => 1, "layer" => "machine",
              "ui" => true, "sources" => [] }]
    ui.opts[:organizations] = Anfs::Organizations.new(rpc: FakeTools.new({ "anfs.organization.list" => orgs }),
                                                      reserved: [])
  end

  test "the root space's agents at /<org>/agents, a sub-space's at its path, each agent by its role" do
    get "/mine/agents"

    assert_predicate last_response, :ok?
    assert_equal %w[mine/coordinator], rows("agents")
    assert_has body, 'href="/mine/agents/coordinator"', 'href="/mine/agents/definitions"'
    get "/mine/marketing/agents"

    assert_predicate last_response, :ok?
    assert_equal %w[mine/marketing/editor mine/marketing/writer], rows("agents")
    assert_has body, 'href="/mine/marketing/agents/writer"'
  end

  test "an agent's page in its space: up and down there; another space's role is 404" do
    get "/mine/agents/coordinator"

    assert_predicate last_response, :ok?
    assert_has body, "agm attach mine/coordinator", 'action="/mine/agents/coordinator"'
    get "/mine/agents/writer"

    assert_equal 404, last_response.status
    write "/mine/marketing/agents/writer", { state: "up" }

    assert_predicate last_response, :ok?
    assert_equal [{ request: Anfs::Request.of("agm.up", space: "mine/marketing", agent: "writer"),
                    subject: "mine/marketing/writer", verb: "up" }], plugin_jobs.started
  end

  test "Admin's list links each agent to its space's page, one in no organisation to Admin's; its old path redirects" do
    get "/admin/agents"

    assert_has body, 'href="/mine/marketing/agents/writer"', 'href="/mine/agents/coordinator"',
               'href="/admin/agents/other/coordinator"'
    get "/admin/agents/mine/marketing/writer"

    assert_equal 302, last_response.status
    assert_equal "/mine/marketing/agents/writer", last_response.location
    get "/admin/agents/other/coordinator"

    assert_predicate last_response, :ok?
  end

  test "a space's page in its organisation: its section links to its agents' pages there" do
    get "/mine/marketing"

    assert_predicate last_response, :ok?
    section = body[%r{<section [^>]*data-plugin-section="agents".*?</section>}m]

    assert_has section, 'href="/mine/marketing/agents/writer"', 'href="/mine/marketing/agents"'
  end

  test "the definitions in an organisation are its own" do
    get "/mine/agents/definitions"

    assert_predicate last_response, :ok?
    assert_equal %w[mine/broken mine/coordinator mine/writer], rows("definitions")
  end
end

# A space's page: its lifecycle hooks (agm hook list) and its guard (agm guard show), recorded
# from a temp HOME (mine: start reads CONTEXT.md, before-edit's guard block; mine/marketing
# inherits them, idle off, waiting notifies the person)
class AgmHooksSectionTest < AgmAgentsBase
  def section = body[%r{<section [^>]*data-plugin-section="hooks".*?</section>}m]

  def setup
    super
    fixtures["agm.hook.list"] = fixture("hook-list.json")
    fixtures[["agm.guard.show", { "space" => "mine/marketing" }]] = fixture("guard-show-mine-marketing.json")
  end

  test "a space's page: each event, its actions and layer; the guard's level, repos, the skip command" do
    get "/admin/spaces/mine/marketing"

    assert_predicate last_response, :ok?
    assert_equal %w[start idle waiting before-edit], section.scan(/data-event="([^"]+)"/).flatten
    assert_has section, "notify", "from mine/marketing", "from mine", 'data-level="block"', "mine/marketing/site",
               "agm skip --space mine/marketing"
  end

  test "a skip that is live is said, and how to end it" do
    live = fixture("guard-show-mine-marketing.json").merge(
      "skip" => { "until" => "2026-12-23T12:00:00Z", "reason" => "a release", "by" => "me", "space" => "mine" }
    )
    fixtures[["agm.guard.show", { "space" => "mine/marketing" }]] = live
    get "/admin/spaces/mine/marketing"

    assert_has section, "Skipped until 2026-12-23T12:00:00Z by me: a release", "agm skip end --space mine/marketing"
  end

  test "agm failing is said in the section, the page stands" do
    fixtures[["agm.guard.show", { "space" => "mine/marketing" }]] = { "exit" => 1, "error" => "agm: boom" }
    get "/admin/spaces/mine/marketing"

    assert_predicate last_response, :ok?
    assert_has section, "agm guard show did not answer", "agm: boom"
  end
end
