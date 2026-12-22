# frozen_string_literal: true

require_relative "../test_helper"

# A page's reads at once (anfs-z1jkv): each on a thread, at most LIMIT at a time, the values in order
class ConcurrentTest < UiTest
  test "runs the blocks at the same time and gives their values in order" do
    latch = Latch.new(3)
    met = Anfs::Concurrent.all(-> { [:a, latch.meet] }, -> { [:b, latch.meet] }, -> { [:c, latch.meet] })

    assert_equal [[:a, true], [:b, true], [:c, true]], met
  end

  test "runs no more than its limit at a time" do
    running = 0
    most = 0
    lock = Mutex.new
    values = Anfs::Concurrent.map(1..6, limit: 2) do |n|
      lock.synchronize { most = [most, running += 1].max }
      sleep 0.02
      lock.synchronize { running -= 1 }
      n * 10
    end

    assert_equal [10, 20, 30, 40, 50, 60], values
    assert_equal 2, most
  end

  test "a block that raises ends no other: it is raised once every block has ended" do
    ran = Queue.new
    error = assert_raises(RuntimeError) do
      Anfs::Concurrent.all(-> { raise "dsm: gone" }, -> { sleep(0.05).then { ran << :slow } }, -> { ran << :fast })
    end

    assert_equal "dsm: gone", error.message
    assert_equal %i[fast slow], [ran.pop, ran.pop]
  end

  test "one block, or none, runs in the caller's thread" do
    assert_equal [Thread.current], Anfs::Concurrent.all(-> { Thread.current })
    assert_empty Anfs::Concurrent.all
  end
end

# The one cache of what the ui read (a plugin's reads, the ui's own: Anfs::RPC#cached)
class ReadCacheTest < UiTest
  def setup = @clock = ManualClock.new
  def teardown = @clock.stop

  test "reads a key once while others ask for it meanwhile, each given its value" do
    cache = Anfs::ReadCache.new(clock: @clock)
    reads = Queue.new
    gate = Queue.new
    block = lambda do
      reads << :read
      gate.pop
    end
    askers = Array.new(3) { Thread.new { cache.cached(:k, 15, &block) } }
    sleep 0.05
    gate << :value

    assert_equal %i[value value value], askers.map(&:value)
    assert_equal 1, reads.size
  end

  test "what a failed first read raised is raised to those that waited on it, and nothing is kept" do
    cache = Anfs::ReadCache.new(clock: @clock)
    gate = Queue.new
    first = Thread.new { cache.cached(:k, 15) { gate.pop.then { raise "wsm: down" } } }
    first.report_on_exception = false
    sleep 0.05
    waiter = Thread.new { cache.cached(:k, 15) { :other } }
    waiter.report_on_exception = false
    sleep 0.05
    gate << :go

    assert_raises(RuntimeError) { first.value }
    assert_raises(RuntimeError) { waiter.value }
    assert_equal :fresh, cache.cached(:k, 15) { :fresh }
  end

  test "a read begun before clear is not kept" do
    cache = Anfs::ReadCache.new(clock: @clock)
    reading = Thread.new { cache.cached(:k, 15) { sleep(0.05).then { :old } } }
    sleep 0.01
    cache.clear
    reading.join

    assert_equal :new, cache.cached(:k, 15) { :new }
  end

  test "keeps a read's result only when it succeeded" do
    answers = [FakeTools.failure("wsm: busy"), { "space" => "anfs" }]
    rpc = FakeTools.new { answers.shift }

    refute rpc.cached { it.wsm.show(space: "anfs") }.ok?
    assert rpc.cached { it.wsm.show(space: "anfs") }.ok?
    assert rpc.cached { it.wsm.show(space: "anfs") }.ok?
    assert_equal 2, rpc.calls.size
    rpc.changed!
    rpc.cached { it.wsm.show(space: "anfs") }
    assert_equal 3, rpc.calls.size
  end
end
