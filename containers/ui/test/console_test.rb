# frozen_string_literal: true

# The console's helpers (bin/console, `anfs ui shell`; banner, rdhmn0j5j2): a space and a store's
# models over the client the console builds (Anfs::Console.client: its guard over the SDK's fake
# transport, FakeTools' own), read only unless --write. The fixtures are rsm's plugin's recorded
# --json (anfs/technical's store), the items cut to eight; the store's schemas the core's
# ModelSchemas (the kernel's, recorded from dsm schema show).
require_relative "test_helper"
require_relative "../lib/anfs/console"

# The console over the fake: its session, what was asked
module ConsoleFake
  STORE = "vl3fvukzbv"
  DIR = File.expand_path("fixtures/console", __dir__)

  def fixture(name) = JSON.parse(File.read(File.join(DIR, name)))

  def answers
    @answers ||= {
      ["wsm.space.show", { "space" => "anfs/technical" }] => { "space" => "anfs/technical", "status" => "ok" },
      ["wsm.space.list", { "spec" => "anfs/technical/" }] => [{ "space" => "anfs/technical/web", "status" => "ok" }],
      ["dsm.store.show", { "store" => "anfs/technical" }] => fixture("store-show.json"),
      ["dsm.store.show", { "store" => STORE }] => fixture("store-show.json"),
      ["wim.item.update", { "id" => "anfs-0ha10", "state" => "done" }] => { "id" => "anfs-0ha10", "state" => "done" }
    }
  end

  # The store engine's rows (dsm.record.list, wim's view; another view's none), those the where's
  # KEY=V[,V...] match
  def records(params)
    return [] unless params["view"] == "wim"

    Array(params["where"]).reduce(fixture("item-list.json")) do |kept, where|
      key, values = where.split("=", 2)
      kept.select { Array(it[key]).map(&:to_s).intersect?(values.split(",")) }
    end
  end

  def fake
    @fake ||= Anfs::SDK::Transport::Fake.new do |method, params|
      next records(params) if method == "dsm.record.list"
      next ModelSchemas.answer(method, params) if ModelSchemas.handles?(method)
      next [] if method == "dsm.document.list" # the store's documents: none here
      if method == "x.thing.poke"
        next Anfs::SDK::Transport::Fake.error("refused: a write under the read grant", code: Anfs::REFUSED)
      end

      answers.fetch([method, params]) { Anfs::SDK::Transport::Fake.failed("no fixture for #{method} #{params}", exit: 1) }
    end
  end

  def session(write: false)
    client = Anfs::Console.client({}, write:, transport: fake)
    Anfs::Console::Session.new(rpc: Anfs::RPC.new(client:), default: "anfs/technical", write:)
  end

  def asked = fake.asked.map(&:method)

  def teardown = Anfs::Model.client = nil
end

# The helpers: a space, a store's models, the registry, reload!, help
class ConsoleTest < Minitest::Test
  include ConsoleFake

  def test_store_is_the_default_spaces_models
    store = session.store
    assert_equal STORE, store.id
    assert_equal 8, store.items.to_a.size
    assert_equal %w[anfs-0ha10 anfs-0ozz0], store.items.where(state: "ready").map(&:id).sort
    assert_equal "ready", store.items.find("anfs-0ha10").state
  end

  # A record as IRB echoes it (pretty_inspect), as a Rails console does: its fields named, one a
  # line when they do not fit
  def test_a_record_shows_its_fields_by_name
    item = session.store.items.find("anfs-0ha10")
    assert_match(/\A#<Anfs::Item type: "item", .*\bid: "anfs-0ha10", .*\bstate: "ready", /, item.inspect)
    lines = item.pretty_inspect.lines
    assert_equal "#<Anfs::Item\n", lines.first
    assert_equal " type: \"item\",\n", lines[1]
    assert_equal Anfs::Item.field_names.size + 1, lines.size
  end

  # Rails' query interface (sdk@11d57db): where.not, none; a relation echoed as its records
  def test_where_not_and_a_relation_shows_its_records
    items = session.store.items
    drafts = items.where(state: "draft").count
    assert_equal 8 - drafts, items.where.not(state: "draft").count
    assert_equal 6, items.where.not(state: %w[ready]).count
    assert_equal [], items.none.to_a
    shown = items.where(state: "ready").order(:id)
    assert_match(/\A#<Anfs::Item::Relation \[#<Anfs::Item type: "item", .*\bid: "anfs-0ha10", .*>, #<Anfs::Item /,
                 shown.inspect)
    lines = shown.pretty_inspect.lines
    assert_equal "#<Anfs::Item::Relation [#<Anfs::Item\n", lines.first
    assert_equal " #<Anfs::Item\n", lines[Anfs::Item.field_names.size + 1]
  end

  def test_store_by_name_and_the_registry_built_once
    console = session
    console.store(STORE).items.to_a
    console.store(STORE).items.to_a
    # the store's schemas, once (each schema shown once, its types' values once)
    assert_equal 1, asked.count("dsm.schema.list")
    assert_kind_of Anfs::Model::Registry, console.registry(STORE)
  end

  # 5vye2sapoc: Anfs::Item was undefined until store was called; the console loads the default
  # space's store at start (bin/console)
  def test_load_default_builds_the_default_stores_classes_once
    console = session
    assert_kind_of Anfs::Model::Registry, console.load_default
    assert_equal 1, asked.count("dsm.schema.list")
    assert_equal "Anfs::Item", console.registry.model(:item).name
    assert_equal Anfs::Item, console.registry.model(:item)
    console.store.items.to_a
    assert_equal 1, asked.count("dsm.schema.list"), "the store's registry is the one loaded at start"
  end

  def test_load_default_without_a_default_or_a_reachable_store
    none = Anfs::Console::Session.new(rpc: Anfs::RPC.new(client: Anfs::Console.client({}, transport: fake)))
    assert_nil none.load_default
    assert_empty asked

    gone = Anfs::Console::Session.new(rpc: Anfs::RPC.new(client: Anfs::Console.client({}, transport: fake)),
                                      default: "nope/none")
    _, err = capture_io { assert_nil gone.load_default }
    assert_match(%r{console: nope/none's store not loaded .*store "<name>" loads one}, err)
  end

  def test_space_is_the_sdks_space
    space = session.space
    assert_kind_of Anfs::Space, space
    assert_equal "anfs/technical", space.space
    assert_equal "anfs", space.organization
  end

  def test_no_default_names_the_way
    console = Anfs::Console::Session.new(rpc: Anfs::RPC.new(client: Anfs::Console.client({}, transport: fake)))
    error = assert_raises(ArgumentError) { console.store }
    assert_match(/anfs ui shell <space>/, error.message)
  end

  def test_reload_builds_again
    console = session
    console.store.items.to_a
    before = asked.count("dsm.schema.list")
    console.reload!
    console.store.items.to_a
    assert_equal before * 2, asked.count("dsm.schema.list"), "its schemas' list read again"
  end

  def test_help_names_the_helpers_and_the_mode
    text = session.help
    %w[space store registry rpc app reload!].each { assert_match(/^  #{Regexp.escape(it)} /, text) }
    assert_match(/read only: --write/, text)
    assert_match(/writes allowed/, session(write: true).help)
  end

  def test_the_helps_examples_run
    Anfs::Console::Helpers.session = session
    main = Object.new.extend(Anfs::Console::Helpers)
    examples = Anfs::Console::Helpers.session.help.split("Examples:\n").last.lines.map(&:strip)
    assert_equal 5, examples.size
    ready, blocked_by, recordable, report, children = examples.map { main.instance_eval(it) }
    assert_equal 2, ready.size
    assert_kind_of Array, blocked_by
    assert_instance_of Anfs::Item, recordable, "a record is its item"
    assert_equal "anfs-0ha10", recordable.id
    assert_nil report, "no report in the fixtures"
    assert_equal ["anfs/technical/web"], children
  ensure
    Anfs::Console::Helpers.session = nil
  end
end

# Read only unless --write: refused here, before it is sent, naming --write
class ConsoleWriteTest < Minitest::Test
  include ConsoleFake

  def test_a_write_is_refused_before_it_is_sent
    error = assert_raises(Anfs::SDK::Refused) do
      session.rpc.models.call("wim.item.update", "id" => "anfs-0ha10", "state" => "done")
    end
    assert_match(/--write/, error.message)
    refute_includes asked, "wim.item.update"
  end

  def test_a_save_through_the_models_is_refused
    item = session.store.items.find("anfs-0ha10")
    item.state = "done"
    error = assert_raises(Anfs::SDK::Refused) { item.save }
    assert_match(/anfs ui shell --write/, error.message)
    refute_includes asked, "wim.item.update"
  end

  def test_the_apis_own_refusal_names_write_too
    error = assert_raises(Anfs::SDK::Refused) { session.rpc.models.call("x.thing.poke", {}) }
    assert_match(/refused: a write under the read grant \(start the console with --write/, error.message)
  end

  def test_write_lets_a_write_through
    result = session(write: true).rpc.models.call("wim.item.update", "id" => "anfs-0ha10", "state" => "done")
    assert_includes asked, "wim.item.update"
    assert_equal "done", result.to_h.transform_keys(&:to_s)["state"]
  end

  def test_the_client_grant_follows_write
    assert_equal "read", Anfs::Console.client({}, write: false, transport: fake).grant
    assert_equal "write", Anfs::Console.client({}, write: true, transport: fake).grant
  end
end
