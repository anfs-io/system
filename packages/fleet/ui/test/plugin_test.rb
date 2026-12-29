# frozen_string_literal: true

require "plugin_helper"

# fleet's ui plugin (anfs-0ha10: the fleet ui's pages, moved into anfs's ui): Nodes (this machine's
# fleet, its nodes, Open on your phone) and a node's entry. Run with a ui's bundle:
# containers/ui/bin/plugin-test packages/fleet/ui.
class FleetPluginCase < PluginTest
  FLEET = { "fleet" => "acme", "node" => "box", "nodes" => 2, "source" => "acme/operations/ops",
            "origin" => "git@github.com:acme/operations", "path" => "/spaces/acme/operations/ops" }.freeze
  NODES = [{ "node" => "box", "os" => "macos", "arch" => "arm64", "host" => "box", "joined" => "2026-12-01",
             "source" => "acme/operations/ops", "this" => true },
           { "node" => "zz-node", "os" => "linux", "arch" => "arm64", "host" => "zz-node", "joined" => "2026-12-02",
             "source" => "acme/operations/ops", "this" => false }].freeze
  NOT_JOINED = { "exit" => 1, "error" => "next: fleet join <organization>" }.freeze

  def answers(joined: true)
    lambda do |method, params|
      case method
      when "fleet.show" then joined ? FLEET : NOT_JOINED
      when "fleet.node.list" then joined ? NODES : NOT_JOINED
      when "fleet.node.show" then NODES.find { it["node"] == params["node"] }.merge("organizations" => ["acme"])
      when "tsm.serve.list" then fixture("serve-list.json")
      else { "exit" => 1, "error" => "no #{method}" }
      end
    end
  end
end

# A machine in its fleet, served on the tailnet
class FleetPluginTest < FleetPluginCase
  def setup = plugin_app(File.expand_path("..", __dir__), &answers)

  test "Nodes: this machine's fleet, its nodes (this one marked, each a link), the ui on the phone" do
    get "/admin/nodes"

    assert last_response.ok?, last_response.status.to_s
    body = last_response.body
    assert_has body, ">Nodes</h1>", "This machine&#39;s fleet", ">acme<", 'href="/admin/nodes/box"',
               'href="/admin/nodes/zz-node"', "this node", "Open on your phone"
    assert_has body, '<a href="https://box.tail.ts.net/"', "Also served from this machine (1)"
  end

  test "a node's entry: its facts, its organisations, the way back to Nodes" do
    get "/admin/nodes/zz-node"

    assert last_response.ok?
    assert_has last_response.body, ">zz-node</h1>", ">linux<", ">acme<", 'href="/admin/nodes"'
    assert_includes plugin_reads, ["fleet.node.show", { "node" => "zz-node" }]
  end

  test "its rail entry: Nodes, with the hosts icon" do
    get "/admin/nodes"

    assert_has last_response.body, 'href="/admin/nodes" class="rail-link" aria-current="page"'
  end
end

# The same plugin on a machine in no fleet
class FleetPluginNotJoinedTest < FleetPluginCase
  def setup = plugin_app(File.expand_path("..", __dir__), &answers(joined: false))

  test "Nodes when this machine is in no fleet: fleet's message and how to join" do
    get "/admin/nodes"

    assert last_response.ok?
    assert_has last_response.body, "This machine is in no fleet", "next: fleet join",
               "None while this machine is in no fleet"
  end
end
