# frozen_string_literal: true

# The Harnesses plugin's Admin pages (anfs-1msga): this host's harnesses (agm harness list, one: agm
# harness show) and the drift rows (agm installation validate). agm's real --json (test/fixtures: stub
# harnesses h1, with an adapter, and h2, without).
# Run: core/containers/ui/bin/plugin-test <this ui/>
require "plugin_helper"

class AgmHarnessesTest < PluginTest
  def dir = (@dir ||= File.expand_path("..", __dir__))

  def fixtures
    @fixtures ||= {
      "agm.harness.list" => fixture("harness-list.json"),
      ["agm.harness.show", { "harness" => "h1" }] => fixture("harness-show-h1.json"),
      "agm.installation.validate" => fixture("validate-installed.json")
    }
  end

  def body = last_response.body

  def rows(name) = body.scan(/<tr class="#{name}-row[^"]*" data-(?:id|harness)="([^"]+)"/).flatten

  def setup
    super
    plugin_app(dir) do |method, params|
      fixtures.fetch(params.empty? ? method : [method, params]) do
        { "exit" => 1, "error" => "no fixture for #{method} #{params}" }
      end
    end
  end

  test "the harnesses: whether agm can run each, as tabs with the drift" do
    get "/admin/harnesses"

    assert_predicate last_response, :ok?
    assert_equal %w[h1 h2], rows("harnesses")
    assert_has body, "2 harnesses", "Harness One", "no-adapter", 'href="/admin/harnesses/h1"',
               'href="/admin/harnesses/drift"', 'aria-current="page"'
    get "/admin/harnesses?status=no-adapter"

    assert_equal %w[h2], rows("harnesses")
  end

  test "one harness: its package, adapter, where it reads each part" do
    get "/admin/harnesses/h1"

    assert_predicate last_response, :ok?
    assert_has body, "Harness One", "mine/h1", "/home/me/.local/lib/agm.d/h1/adapter", "~/.h1/AGENTS.md", ".h1.json"
  end

  test "the rail: Harnesses in Toolkit, Drift under it; no Agents, Definitions or Session hosts" do
    get "/admin/harnesses"

    assert_has body, 'href="/admin/harnesses"', 'href="/admin/harnesses/drift"'
    refute_has body, 'href="/admin/agents"', 'href="/admin/agents/definitions"', 'href="/admin/harnesses/hosts"'
  end

  test "drift: agm installation validate's rows, what agm apply puts there counted, agm apply said" do
    get "/admin/harnesses/drift"

    assert_predicate last_response, :ok?
    assert_has body, "5 rows", "1 missing or partial", "agm apply", "not in ~/.h1/settings"
    get "/admin/harnesses/drift?status=fail"

    assert_equal %w[h1], rows("drift")
  end

  test "drift: a failure of agm installation validate is said, with its message" do
    fixtures["agm.installation.validate"] = { "exit" => 69, "error" => "agm: no harness package list" }
    get "/admin/harnesses/drift"

    assert_predicate last_response, :ok?
    assert_has body, "agm did not answer", "no harness package list"
  end

  test "Admin's only: an organisation has no harnesses page" do
    get "/mine/harnesses"

    assert_equal 404, last_response.status
  end

  test "the retired pages are gone: the long-running agents, the definitions" do
    %w[/admin/agents /admin/agents/definitions].each do |path|
      get path

      assert_equal 404, last_response.status, path
    end
  end
end
