# frozen_string_literal: true

# fleet's pages in anfs's ui (anfs-0ha10: the fleet ui's, anfs-k61py, moved into the one ui): the
# fleet's nodes (fleet node list), with this machine's fleet (fleet show) and how to open the ui on a
# phone (tsm serve list) above them, and one node's entry (fleet node show). Read through the
# toolkit API by name (fleet's package.yml opens its reads: meta.rpc; tsm's its own), kept as a
# plugin's reads are; it writes nothing. In the Fleet collection's section of the menu (its package's
# layer, fleet).
require_relative "lib/fleet_ui"

Anfs::Plugin.define("nodes", label: "Nodes") do
  nav "Nodes", "/nodes", section: :fleet, icon: :hosts

  # A node's page is the kinds register's path (node_path: the ui's one loop over the kinds,
  # anfs-54g1f)
  matcher :fleet_node, /(#{FleetUi::NAME})/

  routes do |r|
    r.get(true) do
      fleet, nodes, served = Anfs::Concurrent.all(-> { plugin.read("fleet.show") },
                                                  -> { plugin.read("fleet.node.list") },
                                                  -> { plugin.read(FleetUi::Tailnet::METHOD) })
      plugin_page("Nodes", Views::Fleet::NodesPage.new(fleet: FleetUi.shaped(fleet, FleetUi::OBJECT),
                                                       nodes: FleetUi.shaped(nodes, Array),
                                                       tailnet: FleetUi::Tailnet.snapshot(served),
                                                       hosts: Anfs::UIKit.hosts))
    end
    r.get(:fleet_node) do |node|
      result = FleetUi.shaped(plugin.read("fleet.node.show", "node" => node), FleetUi::OBJECT)
      plugin_page(node, Views::Fleet::Node.new(name: node, result:))
    end
  end
end
