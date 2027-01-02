# frozen_string_literal: true

# The ui's tests (Minitest, as Ruby ships it): `bundle exec rake` runs them, then RuboCop (README:
# Test). Every test reaches the tools through FakeTools, the ui's one seam to them (Anfs::RPC) over
# a fake of the toolkit API: never the real API, never the host's tools (live_test.rb's checks
# alone, when one is given).
ENV["RACK_ENV"] = "test"
# Recordings off (their ask is on every page until answered): recordings_test.rb gives its app its own
ENV["ANFS_UI_RECORDING"] = "0"
ENV.delete("ANFS_RPC_URL")
ENV.delete("ANFS_RPC_TOKEN")
# The sessions' secret in a directory of the run's own, never the machine's state (anfs-iwhln)
require "tmpdir"
ENV["_ANFS_UI_SESSION_SECRET_FILE"] = File.join(Dir.mktmpdir("anfs-ui-test-"), "session.secret")

require_relative "../app"
require_relative "model_schemas"
# FakeTools, ManualClock, FakeJobs, Latch and UiTest: the toolkit's (vendor/anfs-ui-kit)
require "anfs/ui_kit/testing"

# A space's resources, read once as the ui reads them (the kinds register's, FakeTools::CATALOG_KINDS,
# and reserved-names' lines), and the hello fixture plugin's organisation page (/<org>/hello), a
# space's resource as a real plugin's is a kind its package declares (Anfs::Plugins refuses one that
# is not)
Anfs::ReservedNames.instance_variable_set(
  :@resources,
  Anfs::ReservedNames.space_resources(FakeTools.new({ "anfs.kind.list" => FakeTools::CATALOG_KINDS }))
                     .merge("hello" => "hello").freeze
)
# Every kind's path (App.record_paths!, which config.ru runs at boot over the real register), over
# the fake register's kinds; a plugin's test app inherits them
App.record_paths!(Anfs::Register.read(FakeTools.new({ "anfs.kind.list" => FakeTools::CATALOG_KINDS })).first)

# Rows shaped like the tools' real output.
ROWS = {
  "sources" => [
    { "source" => "anfs/extensions", "url" => "git@example.com:anfs/extensions", "layer" => "default",
      "priority" => nil, "resolve" => "auto", "organization" => "anfs", "ui" => false, "status" => "dirty",
      "provides" => %w[packages containers] },
    { "source" => "rjayroach/anfs", "url" => "git@example.com:rjayroach/.anfs", "layer" => "machine",
      "priority" => 1, "resolve" => "auto", "organization" => "rjayroach", "ui" => true, "status" => "clean",
      "provides" => %w[spaces] }
  ],
  "packages" => [
    { "package" => "anfs/ruby", "status" => "installed", "version" => "0.1.1",
      "description" => "Ruby with its build deps, and gem, pry, RuboCop and LSP config", "categories" => %w[pde pdt] },
    { "package" => "anfs/node", "status" => nil, "version" => "0.1.0", "description" => nil, "categories" => [] },
    { "package" => "acme/ppm", "status" => "outdated", "version" => "0.2.9", "description" => nil,
      "categories" => [] }
  ],
  "containers" => [
    { "container" => "anfs/postgres", "status" => "running", "version" => "0.1.0", "description" => "PostgreSQL" },
    { "container" => "anfs/redis", "status" => nil, "version" => "0.1.0", "description" => "Redis" }
  ],
  "machines" => [
    { "machine" => "local/debian-13", "status" => "running", "image" => "anfs/debian-13",
      "address" => "127.0.0.1:2222" },
    { "machine" => "web1", "status" => "stopped", "image" => "anfs/debian-13", "address" => nil }
  ],
  "spaces" => [
    { "space" => "user/dev/gems", "status" => "ok", "dir" => "#{Dir.home}/spaces/user/dev/gems", "note" => nil,
      "id" => "tkj76y3nfx", "holder" => "acme-agent (live)" },
    { "space" => "user/dev/old", "status" => nil, "dir" => nil, "note" => nil, "id" => nil, "holder" => nil }
  ]
}.freeze

# core's checkout: beside the ui (containers/ui), or where the test command mounts it (/core, the
# docs at _ANFS_UI_DOCS_DIR=/core/docs); nil when neither has it
docs = ENV.fetch("_ANFS_UI_DOCS_DIR", nil)
CORE = [docs && File.dirname(docs), File.expand_path("../../..", __dir__)].compact.find do |dir|
  File.file?(File.join(dir, "AGENTS.md"))
end

# One row of a kind, as typed as the poller stores it
def row_of(key, fields) = typed_rows(key, [fields]).first

# A kind's rows as the poller stores them: the SDK's typed rows of its list (Spaces' with the holder)
def typed_rows(key, rows)
  klass = key == "spaces" ? Anfs::Coordinators::Row : Anfs::SDK::RESULTS.fetch(Anfs::KINDS.fetch(key).list_method).first
  klass.many(rows)
end

# A kind's list answered, as the poller puts it in the store
def rows_result(key, rows) = Anfs::Result.new(rows: typed_rows(key, rows), error: nil, exit_code: 0)

def store_with(rows = ROWS)
  Anfs::Store.new.tap { |store| rows.each { |key, list| store.put(key, rows_result(key, list)) } }
end

# The app's own defaults, with no tools at all: a test that wants an answer gives its own FakeTools
NO_TOOLS = FakeTools.new(socket: false) { FakeTools.failure("no tools in the tests") }
App.opts[:rpc] = NO_TOOLS
App.opts[:jobs] = Anfs::Jobs.new(hub: App.opts[:hub], rpc: NO_TOOLS)
App.opts[:restart] = Anfs::Restart.new(rpc: NO_TOOLS)
App.opts[:about] = Anfs::About.new(rpc: NO_TOOLS, help: App.opts[:help])
App.opts[:organizations] = Anfs::Organizations.new(rpc: NO_TOOLS)
App.opts[:stores] = Anfs::Stores.new(rpc: NO_TOOLS)
App.opts[:catalog] = Anfs::Catalog.new(rpc: NO_TOOLS)

# pcm's and pmm's kinds (containers, images, machines) are their packages' ui plugins' (anfs-k61py):
# the ui's own tests load them from core's checkout, as pcm mounts them when they are installed
COMMON_PLUGINS = (CORE ? %w[pcm pmm] : []).map { File.join(CORE, "packages", it, "ui") }
failed = Anfs::Plugins.new(COMMON_PLUGINS, rpc: NO_TOOLS).failures
raise failed.map { "#{it.dir}: #{it.error}" }.join("; ") unless failed.empty?

# A test of the app through rack-test: app is App's, or the one a test builds
class AppTest < UiTest
  include Rack::Test::Methods

  def app = App.app
end
