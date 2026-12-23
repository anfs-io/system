# frozen_string_literal: true

require "test_helper"

# The fleet ui's pages: Home (this node, its tools' kinds, its sources), the fleet's nodes, a
# node's entry, a kind's page (core's and a plugin's), Telemetry; no bus, no anfsd
class HomeTest < AppTest
  test "shows this node in its fleet: the fleet, the node, how many, its repository" do
    get "/"

    assert last_response.ok?, last_response.status.to_s
    fleet = last_response.body[%r{<section id="fleet".*?</section>}m]
    assert_has fleet, "rjayroach", 'href="/nodes/roberts-mbp"', 'href="/nodes"',
               "git@github.com:rjayroach/.anfs-private.git", "rjayroach/private"
    assert_has last_response.body, "<title>Home · fleet</title>", "This node"
  end

  test "says how to join a fleet when this machine is in none" do
    App.opts[:nodes] = Fleet::Nodes.new(rpc: FakeTools.new(socket: false) do
      FakeTools.failure("fleet: this machine is in no fleet: fleet join <organization>", exit: 1)
    end)
    get "/"

    assert_has last_response.body, "This machine is in no fleet", "fleet join &lt;organization&gt;"
  ensure
    App.opts[:nodes] = Fleet::Nodes.new(rpc: FLEET_TOOLS)
  end

  test "has a tile per kind, core's and the installed plugins' (pcm's Containers), and the sources matrix" do
    get "/"

    tiles = last_response.body[%r{<section class="tiles.*?</section>}m]
    assert_has tiles, 'href="/packages"', 'href="/sources"', 'href="/containers"', "1 installed"
    refute_has tiles, 'href="/machines"' # pmm is not installed here: no plugin, no kind
    assert_has last_response.body, '<table class="matrix"', 'data-sort-value="anfs"'
  end

  test "has the places and the rail: Home, Fleet's Nodes, Tools' kinds, Telemetry" do
    get "/"

    rail = last_response.body[%r{<nav aria-label="Places \(rail\)".*?</nav>}m]
    assert_equal [["/", "Home"], ["/nodes", "Nodes"], ["/packages", "Packages"], ["/containers", "Containers"],
                  ["/sources", "Sources"], ["/telemetry", "Telemetry"]],
                 rail.scan(/<a href="([^"]+)" class="rail-link"[^>]* title="([^"]+)"/)
    refute_has last_response.body, "/admin", "Events"
  end
end

class NodesTest < AppTest
  test "lists the fleet's nodes, this node marked, each a link to its entry" do
    get "/nodes"

    assert last_response.ok?
    assert_has last_response.body, 'href="/nodes/roberts-mbp"', 'href="/nodes/nuc1"', "this node", "linux", "amd64"
    refute_has last_response.body, "/updates?show=nodes" # read with the page: nothing follows it
  end

  test "shows a node's entry: its facts and its organisations" do
    get "/nodes/nuc1"

    assert last_response.ok?
    assert_has last_response.body, "<h1>nuc1</h1>", "linux", "anfs", "rjayroach", 'class="crumbs'
  end

  test "says a node the fleet does not have is not in it" do
    get "/nodes/nope"

    assert_has last_response.body, "is not in rjayroach&#39;s fleet"
  end
end

class KindPagesTest < AppTest
  test "lists core's kinds and a plugin's at the top, with their rows" do
    get "/packages"
    assert_has last_response.body, "anfs/pcm"

    get "/containers"
    assert_has last_response.body, "anfs/fleet-ui"
  end

  test "answers a kind no installed tool has with 404" do
    get "/machines"

    assert_equal 404, last_response.status
  end

  test "has Telemetry, saying it is the fleet ui's" do
    get "/telemetry"

    assert last_response.ok?
    assert_has last_response.body, "fleet-ui"
  end

  test "answers /up for the health check" do
    get "/up"

    assert last_response.ok?
  end
end
