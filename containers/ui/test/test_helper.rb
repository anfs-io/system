# frozen_string_literal: true

# The ui's tests (Minitest, as Ruby ships it): `bundle exec rake` runs them, then RuboCop (README:
# Test). Every test reaches the tools through FakeTools, the ui's one seam to them (Anfs::RPC) over
# a fake of the toolkit API: never the real API, never the host's tools (live_test.rb's checks
# alone, when one is given).
ENV["RACK_ENV"] = "test"
ENV.delete("ANFS_RPC_URL")
ENV.delete("ANFS_RPC_TOKEN")

require "minitest/autorun"
require "rack/test"
require "tmpdir"
require_relative "../app"
require_relative "support/fake_tools"
require_relative "support/manual_clock"
require_relative "support/fake_jobs"
require_relative "support/latch"

# A space's resources, read once as the ui reads them (the kinds register's, FakeTools::CATALOG_KINDS,
# and reserved-names' lines), and the hello fixture plugin's organisation page (/<org>/hello), a
# space's resource as a real plugin's is a kind its package declares (Anfs::Plugins refuses one that
# is not)
Anfs::ReservedNames.instance_variable_set(
  :@resources,
  Anfs::ReservedNames.space_resources(FakeTools.new({ "anfs.catalog.kinds" => FakeTools::CATALOG_KINDS }))
                     .merge("hello" => "hello").freeze
)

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
      "id" => "tkj76y3nfx", "holder" => "claude:5a52b1c0 (listening)" },
    { "space" => "user/dev/old", "status" => nil, "dir" => nil, "note" => nil, "id" => nil, "holder" => nil }
  ]
}.freeze

# What `tsm serve list --json` answers on a host whose ui (9292) and a VM's (19292, on :8443) are
# served (tsm's real output, the host renamed)
SERVE_LIST = JSON.parse(File.read(File.join(__dir__, "fixtures/tsm/serve-list.json"))).freeze

# core's checkout: beside the ui (containers/ui), or where the test command mounts it (/core, the
# docs at ANFS_UI_DOCS_DIR=/core/docs); nil when neither has it
docs = ENV.fetch("ANFS_UI_DOCS_DIR", nil)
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
App.opts[:tailnet] = Anfs::Tailnet.new(rpc: NO_TOOLS)
App.opts[:restart] = Anfs::Restart.new(rpc: NO_TOOLS)
App.opts[:about] = Anfs::About.new(rpc: NO_TOOLS, help: App.opts[:help])
App.opts[:organizations] = Anfs::Organizations.new(rpc: NO_TOOLS)
App.opts[:catalog] = Anfs::Catalog.new(rpc: NO_TOOLS)

# A Tailnet whose `tsm serve list` is the answer the block gives (FakeTools: never the real tool),
# read at once
module TailnetAnswering
  def tailnet_answering(port: 9292, &answer)
    tools = FakeTools.new { |method, _| method == "tsm.serve.list" ? answer.call : FakeTools.failure("not tsm") }
    Anfs::Tailnet.new(rpc: tools, port:).tap(&:refresh)
  end
end

# The base of every test: `test "what it does" do ... end` names a test as the behaviour it holds,
# and a few assertions read as the pages are checked (every part of a body, none of them).
class UiTest < Minitest::Test
  make_my_diffs_pretty!

  def self.test(name, &)
    method = "test_#{name.gsub(/\s+/, "_")}"
    raise ArgumentError, "#{self}: a second test named #{name.inspect}" if method_defined?(method)

    define_method(method, &)
  end

  # Every part is in text
  def assert_has(text, *parts)
    refute_nil text, "expected text, got nil"
    parts.each { assert_includes text, it }
  end

  # None of the parts is in text
  def refute_has(text, *parts)
    parts.each { refute_includes text.to_s, it }
  end

  # The object's attributes are these (RSpec's have_attributes)
  def assert_attributes(object, **attributes)
    attributes.each do |name, value|
      actual = object.public_send(name)
      value.nil? ? assert_nil(actual, name.to_s) : assert_equal(value, actual, name.to_s)
    end
  end

  # ENV with these values while the block runs (nil: unset)
  def with_env(values)
    saved = values.keys.to_h { [it, ENV.fetch(it, nil)] }
    values.each { |key, value| value.nil? ? ENV.delete(key) : ENV.store(key, value) }
    yield
  ensure
    saved.each { |key, value| value.nil? ? ENV.delete(key) : ENV.store(key, value) }
  end

  # object's method name answers with the block while the block given last runs, then is itself again
  def replacing(object, name, implementation)
    original = object.method(name)
    object.define_singleton_method(name, &implementation)
    yield
  ensure
    object.singleton_class.send(:remove_method, name)
    object.define_singleton_method(name, original) unless object.respond_to?(name)
  end
end

# A test of the app through rack-test: app is App's, or the one a test builds
class AppTest < UiTest
  include Rack::Test::Methods

  def app = App.app
end
