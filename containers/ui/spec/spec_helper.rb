# frozen_string_literal: true

ENV["RACK_ENV"] = "test"
# Host mode unless a spec hands out a client: never the real toolkit API.
ENV.delete("ANFS_RPC_URL")
ENV.delete("ANFS_RPC_TOKEN")

require "rack/test"
require "tmpdir"
require_relative "../app"
require_relative "fake_api"

# Rows shaped like the tools' real output.
ROWS = {
  "sources" => [
    { "source" => "stack", "url" => "git@example.com:anfs/stack", "list" => "system", "status" => "dirty",
      "provides" => %w[packages containers] },
    { "source" => "user", "url" => "git@example.com:me/anfs", "list" => "user", "status" => "clean",
      "provides" => %w[spaces] }
  ],
  "packages" => [
    { "package" => "stack/ruby", "status" => "installed", "version" => "0.1.1",
      "description" => "Ruby with its build deps, and gem, pry, RuboCop and LSP config", "categories" => %w[pde pdt] },
    { "package" => "stack/node", "status" => nil, "version" => "0.1.0", "description" => nil, "categories" => [] },
    { "package" => "core/ppm", "status" => "outdated", "version" => "0.2.9", "description" => nil,
      "categories" => [] }
  ],
  "containers" => [
    { "container" => "stack/postgres", "status" => "running", "version" => "0.1.0", "description" => "PostgreSQL" },
    { "container" => "stack/redis", "status" => nil, "version" => "0.1.0", "description" => "Redis" }
  ],
  "machines" => [
    { "machine" => "local/debian-13", "status" => "running", "image" => "anfs/debian-13",
      "address" => "127.0.0.1:2222" },
    { "machine" => "web1", "status" => "stopped", "image" => "core/debian-13", "address" => nil }
  ],
  "spaces" => [
    { "space" => "user/dev/gems", "status" => "ok", "dir" => "#{Dir.home}/spaces/user/dev/gems", "note" => nil,
      "id" => "tkj76y3nfx", "holder" => "claude:5a52b1c0 (listening)" },
    { "space" => "user/dev/old", "status" => nil, "dir" => nil, "note" => nil, "id" => nil, "holder" => nil }
  ]
}.freeze

# What `tsm serve list --json` answers on a host whose ui (9292) and a VM's (19292, on :8443) are
# served (stack/tailscale's real output, the host renamed)
SERVE_LIST = JSON.parse(File.read(File.join(__dir__, "fixtures/tsm/serve-list.json"))).freeze

# A Tailnet whose `tsm serve list` is the toolkit API's answer the block gives (a FakeAPI: never
# the real tool), read at once
def tailnet_answering(port: 9292, &answer)
  api = FakeAPI.new { |request, reply| reply.call(answer.call(FakeAPI.rpc_argv(request))) }
  (@fake_apis ||= []) << api
  Anfs::Tailnet.new(cli: Anfs::CLI.new(rpc: Anfs::RPC.new(api.url, timeout: 2)), port:).tap(&:refresh)
end

def store_with(rows = ROWS)
  Anfs::Store.new.tap do |store|
    rows.each { |key, list| store.put(key, Anfs::Result.new(rows: list, error: nil, exit_code: 0)) }
  end
end

# The specs' default: tsm is not there (never the host's own)
App.opts[:tailnet] = Anfs::Tailnet.new(cli: Anfs::CLI.new(bin_dir: File.join(__dir__, "no-tools"), rpc: nil))

RSpec.configure do |config|
  config.include RPCAnswers
  config.after { @fake_apis&.each(&:close) }
  config.example_status_persistence_file_path = ".rspec_status"
  config.disable_monkey_patching!
  config.expect_with(:rspec) { it.syntax = :expect }
end
