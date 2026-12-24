# frozen_string_literal: true

module Fleet
  # This machine's fleet and its nodes, from the fleet tool's reads in the toolkit API (anfs-k61py:
  # fleet's package.yml meta.rpc; `anfs rpc` serves them, anfsd's server too): fleet.show (the fleet,
  # its origin, its clone, this node, how many), fleet.node.list (a row per node: node, os, arch,
  # host, joined, this, path) and fleet.node.show (one node's entry, with its organisations).
  # Read by name, typed by the SDK (Anfs::SDK::Result: an object's fields, a list's rows).
  #
  # Each read is the RPC's cached read (Anfs::ReadCache: kept a while, then served while read again);
  # a failure is a Result with its error (not joined: fleet says to run fleet join), never raised.
  class Nodes
    # A node's name in an address: what fleet node list's folders are (letters, digits, . _ -)
    NAME = /[a-z0-9][a-z0-9._-]*/i

    def initialize(rpc: Anfs::RPC.new) = @rpc = rpc

    # A typed object (the SDK's Result); a list is an Array of them
    OBJECT = Anfs::SDK::Result::Instance

    def fleet = read("fleet.show", {}, OBJECT)
    def list = read("fleet.node.list", {}, Array)
    def show(node = nil) = read("fleet.node.show", node ? { "node" => node } : {}, OBJECT)

    # Read again on the next page (a command run from here changed the fleet's clone)
    def changed! = @rpc.changed!

    private

    def read(method, params, shape)
      result = @rpc.cached(method, params)
      return result if !result.ok? || result.rows.is_a?(shape)

      Anfs::Result.new(rows: nil, error: "#{method}: expected a JSON #{shape == Array ? "list" : "object"}",
                       exit_code: 0)
    end
  end
end
