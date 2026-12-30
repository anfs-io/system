# frozen_string_literal: true

# Anfs::KeptByVersion (keel, anfs-klmu0): the ui's read cache keeps every read but those anfsd keeps
# by store version (rpc.discover's "x-anfs-cache": "store"), which it asks every time; through a
# pipe (no anfsd) it keeps them all. The API is FakeTools' in-process transport.
require "test_helper"

class KeptByVersionTest < UiTest
  # rpc.discover as anfsd answers it: two methods kept by store version, one not
  DISCOVER = { "methods" => [{ "name" => "wim.count", "x-anfs-cache" => "store" },
                             { "name" => "dsm.record.list", "x-anfs-cache" => "store" },
                             { "name" => "wsm.space.list" }] }.freeze

  def tools(socket: true, &block)
    block ||= ->(method, _) { method == "rpc.discover" ? DISCOVER : [{ "id" => "x" }] }
    FakeTools.new(socket:, &block)
  end

  def asked(rpc, name) = rpc.reads.count { |method, _| method == name }

  test "asks a method anfsd keeps every time, and keeps any other as the ui's read does" do
    rpc = Anfs::KeptByVersion.install(tools)
    2.times do
      rpc.cached("wim.count", store: ["a/docs"])
      rpc.cached("wsm.space.list")
    end

    assert_equal(2, asked(rpc, "wim.count"))
    assert_equal(1, asked(rpc, "wsm.space.list"))
    assert_equal(1, asked(rpc, "rpc.discover")) # read once
  end

  test "keeps the models' reads of them neither (the client's cached calls: anfs-model's gateway)" do
    rpc = Anfs::KeptByVersion.install(tools)
    2.times { rpc.models.call("dsm.record.list", { "store" => "s", "view" => "wim" }) }

    assert_equal(2, asked(rpc, "dsm.record.list"))
  end

  test "keeps every read through a pipe (no anfsd), and never asks rpc.discover there" do
    rpc = Anfs::KeptByVersion.install(tools(socket: false))
    2.times { rpc.cached("wim.count", store: ["a/docs"]) }

    assert_equal(1, asked(rpc, "wim.count"))
    assert_equal(0, asked(rpc, "rpc.discover"))
  end

  test "takes the methods it is given, and asks no rpc.discover" do
    rpc = Anfs::KeptByVersion.install(tools, methods: %w[wsm.space.list])
    2.times { rpc.cached("wsm.space.list") }
    2.times { rpc.cached("wim.count", store: ["a/docs"]) }

    assert_equal(2, asked(rpc, "wsm.space.list"))
    assert_equal(1, asked(rpc, "wim.count"))
    assert_equal(0, asked(rpc, "rpc.discover"))
  end

  test "keeps every read while rpc.discover fails, and asks it again a while after" do
    clock = Struct.new(:now) { def thread(&) = Thread.new(&) }.new(0.0)
    failing = true
    rpc = FakeTools.new do |method, _|
      next [] unless method == "rpc.discover"
      next Anfs::SDK::Transport::Fake.error("no such method", code: -32_601) if failing

      DISCOVER
    end
    Anfs::KeptByVersion.install(rpc, clock:)
    2.times { rpc.cached("wim.count", store: ["a/docs"]) }
    assert_equal(1, asked(rpc, "wim.count"))

    failing = false
    clock.now += Anfs::KeptByVersion::RETRY + 1
    rpc.cached("wim.count", store: ["a/docs"])
    rpc.cached("wim.count", store: ["a/docs"])
    assert_equal(3, asked(rpc, "wim.count"))
    assert_equal(2, asked(rpc, "rpc.discover"))
  end

  test "serves what it read for as long as the ui runs, as the ui-kit's ReadCache does (dill anfs-l3ntf)" do
    cache = Anfs::KeptByVersion.new(methods: [])
    assert_kind_of(Anfs::ReadCache, cache)
    assert_equal(Anfs::ReadCache::STALE_TTL, cache.stale_ttl)
  end
end
