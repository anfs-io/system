# frozen_string_literal: true

# The fleet ui's tests (Minitest): `bundle exec rake` runs them, then RuboCop, in the dev image
# (README: Test). Every test reaches the tools through FakeTools, the toolkit's seam (Anfs::RPC over
# the SDK's fake of the toolkit API): never the real API, never the host's tools.
ENV["RACK_ENV"] = "test"
ENV.delete("ANFS_RPC_URL")
ENV.delete("ANFS_RPC_TOKEN")
ENV.delete("ANFS_FLEET_PLUGINS")

require_relative "../app"
require "anfs/ui_kit/testing"

# What the fleet tool answers (its --json: fleet show, fleet node list, fleet node show)
FLEET = { "fleet" => "rjayroach", "source" => "rjayroach/private",
          "origin" => "git@github.com:rjayroach/.anfs-private.git",
          "path" => "/home/me/.local/share/anfs/sources/rjayroach/private",
          "node" => "roberts-mbp", "nodes" => 2 }.freeze
NODES = [
  { "node" => "roberts-mbp", "os" => "macos", "arch" => "arm64", "host" => "roberts-mbp", "joined" => "2026-12-20",
    "source" => "rjayroach/private", "this" => true,
    "path" => "/home/me/.local/share/anfs/sources/rjayroach/private/nodes/roberts-mbp" },
  { "node" => "nuc1", "os" => "linux", "arch" => "amd64", "host" => "nuc1", "joined" => "2026-12-21",
    "source" => "rjayroach/private", "this" => false,
    "path" => "/home/me/.local/share/anfs/sources/rjayroach/private/nodes/nuc1" }
].freeze
NODE = NODES.first.merge("organizations" => %w[anfs rjayroach]).freeze

# Rows shaped like the tools' real output
ROWS = {
  "sources" => [
    { "source" => "anfs/kernel", "url" => "git@example.com:anfs/kernel", "layer" => "default", "priority" => nil,
      "resolve" => "auto", "organization" => "anfs", "ui" => false, "status" => "clean",
      "provides" => %w[packages containers] }
  ],
  "packages" => [
    { "package" => "anfs/pcm", "status" => "installed", "version" => "0.51.0", "description" => "Containers",
      "categories" => [] },
    { "package" => "anfs/tsm", "status" => nil, "version" => "0.3.0", "description" => nil, "categories" => [] }
  ],
  "containers" => [
    { "container" => "anfs/fleet-ui", "status" => "running", "version" => "0.1.0", "description" => "The fleet ui" }
  ]
}.freeze

# core's checkout: two up from here (containers/fleet-ui), or where the test command mounts it (/core)
CORE = ["/core", File.expand_path("../../..", __dir__)].find { File.file?(File.join(it, "AGENTS.md")) }

def typed_rows(key, rows) = Anfs::SDK::RESULTS.fetch(Anfs::KINDS.fetch(key).list_method).first.many(rows)
def rows_result(key, rows) = Anfs::Result.new(rows: typed_rows(key, rows), error: nil, exit_code: 0)

def store_with(rows = ROWS)
  Anfs::Store.new.tap { |store| rows.each { |key, list| store.put(key, rows_result(key, list)) if Anfs::KINDS[key] } }
end

# The fleet tool's reads answered, anything else none
FLEET_TOOLS = FakeTools.new(socket: false) do |method, params|
  case method
  when "fleet.show" then FLEET
  when "fleet.node.list" then NODES
  when "fleet.node.show"
    NODES.find { it["node"] == (params["node"] || FLEET["node"]) }&.merge("organizations" => NODE["organizations"]) ||
      FakeTools.failure("fleet: node '#{params["node"]}' is not in rjayroach's fleet", exit: 1)
  else FakeTools.failure("no tools in the tests")
  end
end
NO_TOOLS = FakeTools.new(socket: false) { FakeTools.failure("no tools in the tests") }
App.opts[:rpc] = FLEET_TOOLS
App.opts[:nodes] = Fleet::Nodes.new(rpc: FLEET_TOOLS)
App.opts[:jobs] = Anfs::Jobs.new(hub: App.opts[:hub], rpc: NO_TOOLS)
App.opts[:restart] = Anfs::Restart.new(rpc: NO_TOOLS)
App.opts[:tailnet] = Anfs::Tailnet.new(rpc: NO_TOOLS)

# pcm's plugin (its kind, Containers), as pcm mounts it when installed (fleet.plugin); pmm's absent
COMMON_PLUGINS = (CORE ? %w[pcm] : []).map { File.join(CORE, "packages", it, "ui") }
App.opts[:plugins] = Anfs::Plugins.new(COMMON_PLUGINS, rpc: NO_TOOLS).mount(App)
raise App.opts[:plugins].failures.map(&:error).join("; ") unless App.opts[:plugins].failures.empty?

App.opts[:store] = store_with

# What `tsm serve list --json` answers on a host whose ui (9292) and a VM's (19292, on :8443) are
# served (tsm's real output, the host renamed)
SERVE_LIST = JSON.parse(File.read(File.join(__dir__, "fixtures/tsm/serve-list.json"))).freeze

# A Tailnet whose `tsm serve list` is the answer the block gives (FakeTools: never the real tool),
# read at once
module TailnetAnswering
  def tailnet_answering(port: 9292, &answer)
    tools = FakeTools.new { |method, _| method == "tsm.serve.list" ? answer.call : FakeTools.failure("not tsm") }
    Anfs::Tailnet.new(rpc: tools, port:).tap(&:refresh)
  end
end

# A test of the app through rack-test
class AppTest < UiTest
  include Rack::Test::Methods

  def app = App.app
  def setup = header("Host", "localhost")
end
