# frozen_string_literal: true

require "test_helper"

module PollerHelpers
  def result(rows) = rows_result("containers", rows)

  # A CloudEvent as anfsd ships it (02c's container events, 01's report events)
  def event(type, subject = nil, data = {}, **extra)
    { "specversion" => "1.0", "id" => SecureRandom.uuid, "source" => "/anfs/machine", "type" => "io.anfs.#{type}",
      "subject" => subject, "time" => "2026-10-23T19:22:07.804Z", "actor" => "podman", "anfsv" => 1,
      "data" => data, **extra.transform_keys(&:to_s) }.compact
  end

  def container(verb, name, service = name.split("_").first) = event("container.#{verb}", name, { "pcm" => service })

  def keys(queue) = Array.new(queue.size) { queue.pop }

  # Strict: a test that expects no command fails on any it was not given an answer for
  def tools(answers = {})
    FakeTools.new { |method, _| answers.fetch(method) { flunk "no read expected: #{method}" } }
  end

  def poller(cli) = Anfs::Poller.new(store: @store, hub: @hub, cli:, bus: nil)
end

class PollerTest < UiTest
  include PollerHelpers

  def setup
    @store = Anfs::Store.new
    @hub = Anfs::Hub.new
  end

  test "publishes a kind when its rows change, and not when they are the same" do
    answers = [[], [], [{ "name" => "a" }]]
    poller = poller(FakeTools.new { |method, _| method == "pmm.list" ? answers.shift : flunk(method) })
    queue = @hub.subscribe

    3.times { poller.refresh(Anfs::KINDS.fetch("machines")) }

    assert_equal 2, queue.size
    assert_equal %w[a], @store.rows("machines").map(&:name)
  end

  test "keeps everything the bus delivered for the events page: the type, subject, space and who, newest first" do
    poller = poller(tools)
    poller.apply(event("report.created", "r-20261023-1", { "to" => "file" },
                       source: "/anfs/spaces/tkj76y3nfx", spacepath: "anfs", actor: "claude:2e9431a0",
                       actorrole: "maintainer"))
    poller.apply(event("run.completed", "019a", {}, source: "/anfs/spaces/tkj76y3nfx", actor: "anfsd"))

    newest, oldest = poller.events.all.map(&:to_h)
    assert_attributes Struct.new(*newest.keys).new(*newest.values), type: "run.completed", subject: "019a",
                                                                    space: "tkj76y3nfx", by: "anfsd"
    assert_attributes Struct.new(*oldest.keys).new(*oldest.values),
                      type: "report.created", subject: "r-20261023-1", space: "anfs",
                      by: "claude:2e9431a0 as maintainer", time: Time.utc(2026, 10, 23, 19, 22, 7.804r).localtime
  end
end

# #apply: containers from the event's data
class PollerContainersTest < UiTest
  include PollerHelpers

  ROWS = [{ "container" => "local/valkey", "status" => "shadowed", "version" => "0.1.0" },
          { "container" => "anfs/valkey", "status" => "running", "version" => "0.1.0" },
          { "container" => "anfs/authentik", "status" => "running", "version" => "0.2.0" },
          { "container" => "anfs/postgres", "status" => nil, "version" => "0.1.0" }].freeze

  def setup
    @store = Anfs::Store.new
    @hub = Anfs::Hub.new
    @store.put("containers", result(ROWS))
    @poller = poller(tools)
  end

  def status(id) = @store.rows("containers").find { it.container == id }.status

  test "gives the winning resource's row pcm's status, and runs no command" do
    @poller.apply(container("died", "valkey_valkey_1"))
    assert_equal "stopped", status("anfs/valkey")

    @poller.apply(container("removed", "valkey_valkey_1"))
    assert_nil status("anfs/valkey")

    @poller.apply(container("created", "valkey_valkey_1"))
    assert_equal "stopped", status("anfs/valkey")

    @poller.apply(container("started", "valkey_valkey_1"))
    assert_equal "running", status("anfs/valkey")
    assert_equal "shadowed", status("local/valkey")
    assert_equal "0.1.0", @store.rows("containers").find { it.container == "anfs/valkey" }.version
  end

  test "keeps a service running while one of its containers does" do
    @poller.apply(container("started", "authentik_server_1"))
    @poller.apply(container("started", "authentik_worker_1"))
    @poller.apply(container("died", "authentik_worker_1"))
    assert_equal "running", status("anfs/authentik")

    @poller.apply(container("died", "authentik_server_1"))
    assert_equal "stopped", status("anfs/authentik")

    %w[server worker].each { @poller.apply(container("removed", "authentik_#{it}_1")) }
    assert_nil status("anfs/authentik")
  end

  test "changes no row for health, pods, a container pcm did not start or a service it does not list" do
    before = @store.rows("containers")

    @poller.apply(event("container.health", "valkey_valkey_1", { "pcm" => "valkey", "health" => "healthy" }))
    @poller.apply(event("pod.removed", "pod_valkey", { "id" => "fe7ee28799d9" }))
    @poller.apply(event("container.died", "busybox", { "image" => "busybox" }))
    @poller.apply(container("started", "nope_nope_1"))

    assert_equal before, @store.rows("containers")
  end

  test "applies again what came while a list ran, over the list" do
    poller = nil
    poller = poller(FakeTools.new do |method, _|
      flunk method unless method == "pcm.list"
      poller.apply(container("died", "valkey_valkey_1")) # podman says so mid-list
      ROWS
    end)

    poller.refresh(Anfs::KINDS.fetch("containers"))

    assert_equal "stopped", status("anfs/valkey")
  end
end

# Each space's coordinator: wsm lease list with Spaces, lease.* events in between
class PollerCoordinatorsTest < UiTest
  include PollerHelpers

  SPACES = [{ "space" => "anfs", "status" => "ok", "id" => "tkj76y3nfx" },
            { "space" => "lgat", "status" => "ok", "id" => "m2vq7cfr4k" },
            { "space" => "old", "status" => nil, "id" => nil }].freeze
  LEASES = [{ "space" => "anfs", "id" => "tkj76y3nfx", "role" => "coordinator", "holder" => "claude:5a52b1c0",
              "status" => "listening" },
            { "space" => "anfs", "id" => "tkj76y3nfx", "role" => "reviewer", "holder" => "shell:rob",
              "status" => "working" },
            { "space" => "lgat", "id" => "m2vq7cfr4k", "role" => "coordinator", "holder" => "claude:77aa01bc",
              "status" => "free" }].freeze

  def setup
    @store = Anfs::Store.new
    @hub = Anfs::Hub.new
    @spaces = Anfs::KINDS.fetch("spaces")
    # what wsm lease list answers next (a lambda: run it, mid-list)
    @leases = -> { LEASES }
    @tools = FakeTools.new do |method, _|
      case method
      when "wsm.list" then SPACES
      when "wsm.lease.list" then @leases.call
      else flunk method
      end
    end
    @poller = poller(@tools)
    @poller.refresh(@spaces)
  end

  def lease(verb, id, actor = "claude:9f3e2d1c", role: "coordinator")
    event("lease.#{verb}", role, {}, source: "/anfs/spaces/#{id}", actor:, actorrole: role)
  end

  def holder(space) = @store.rows("spaces").find { it.space == space }.holder

  def lease_lists = @tools.reads.count(["wsm.lease.list", {}])

  test "lists the leases with the spaces: the coordinator's holder and status, none when free" do
    assert_equal "claude:5a52b1c0 (listening)", holder("anfs")
    assert_nil holder("lgat")
    assert_nil holder("old")
    assert_equal 1, lease_lists
  end

  test "follows lease.* events with no command: claimed is its actor, working; released is free" do
    queue = @hub.subscribe
    @poller.apply(lease("expired", "tkj76y3nfx", "claude:9f3e2d1c"))
    @poller.apply(lease("claimed", "tkj76y3nfx"))
    assert_equal "claude:9f3e2d1c (working)", holder("anfs")

    @poller.apply(lease("claimed", "m2vq7cfr4k", "shell:rob"))
    @poller.apply(lease("released", "tkj76y3nfx"))
    assert_nil holder("anfs")
    assert_equal "shell:rob (working)", holder("lgat")
    assert_equal 1, lease_lists
    assert_includes keys(queue), "spaces"
  end

  test "changes nothing for another role, a space it does not list, or another event" do
    before = @store.rows("spaces")

    @poller.apply(lease("claimed", "tkj76y3nfx", role: "reviewer"))
    @poller.apply(lease("claimed", "zzzzzzzzzz"))
    @poller.apply(event("report.created", "coordinator", {}, source: "/anfs/spaces/tkj76y3nfx"))

    assert_equal before, @store.rows("spaces")
  end

  test "the reconcile's list wins over older events; one that came while it ran is applied again" do
    @poller.apply(lease("claimed", "tkj76y3nfx"))
    @poller.refresh(@spaces)
    assert_equal "claude:5a52b1c0 (listening)", holder("anfs")

    @leases = lambda do
      @poller.apply(lease("released", "tkj76y3nfx")) # the session ended mid-list
      LEASES
    end
    @poller.refresh(@spaces)
    assert_nil holder("anfs")
  end

  test "keeps the last leases when wsm lease list fails, and publishes nothing when nothing changed" do
    @leases = -> { FakeTools.failure("wsm: no lease", exit: 64) }
    queue = @hub.subscribe
    @poller.refresh(@spaces)

    assert_equal "claude:5a52b1c0 (listening)", holder("anfs")
    assert_equal 0, queue.size
  end
end

# Events and reads, over time: the poller's threads as they run, on a clock the test moves (no real
# sleeps); the window is the real one (COALESCE, 2 s)
class PollerTimingTest < UiTest
  include PollerHelpers

  # The bus: quiet while the first lists run, then the events (a number is a pause), then quiet
  class Bus
    def initialize(clock, list)
      @clock = clock
      @list = list
    end

    def run(&)
      @clock.sleep(1)
      @list.each { it.is_a?(Numeric) ? @clock.sleep(it) : yield(it) }
      @clock.sleep
    end
  end

  VALKEY = [{ "container" => "anfs/valkey", "status" => nil }].freeze
  WINDOW = Anfs::Poller::COALESCE

  def setup
    @store = Anfs::Store.new
    @hub = Anfs::Hub.new
    @clock = ManualClock.new
    @calls = Hash.new(0)
    @times = Hash.new { |hash, key| hash[key] = [] }
    @kinds = Anfs::KINDS.values_at("sources", "containers", "packages", "machines").map { it.with(every: 600) }
    @tools = FakeTools.new do |method, _|
      @calls[method] += 1
      @times[method] << @clock.now
      method == "pcm.list" ? VALKEY : []
    end
  end

  def teardown = @clock.stop

  # Starts the poller (the first lists at once), lets the bus's first second, its events and `wait`
  # pass, then the block
  def run_with(list, wait: 3)
    poller = Anfs::Poller.new(store: @store, hub: @hub, cli: @tools, kinds: @kinds, bus: Bus.new(@clock, list),
                              clock: @clock).start
    @clock.advance(1 + wait)
    yield poller if block_given?
  end

  test "re-reads only the kind an event names, and only for the events that name one" do
    run_with([event("source.updated", "anfs/kernel", { "from" => "a", "to" => "b" }),
              event("podman.connected"),
              event("report.created", "r-1"), event("run.completed", "019a"), event("pod.created", "pod_x"),
              container("started", "valkey_valkey_1")])

    assert_equal({ "anfs.source.list" => 2, "pcm.list" => 2, "ppm.list" => 1, "pmm.list" => 1 }, @calls)
  end

  test "re-reads Sources on an organisation's or a source's change" do
    changed = { "changed" => "priority", "priority" => "2", "priority_was" => "1" }
    run_with([event("organization.changed", "lgat", changed), WINDOW + 1, event("source.added", "acme/tools")])

    assert_equal 3, @calls["anfs.source.list"], "the first list, then one read for each"
  end

  test "reads once for a burst, however many events" do
    run_with(Array.new(200) { event("source.updated", "anfs/kernel") } + Array.new(200) do
      event("podman.disconnected")
    end)

    assert_equal({ "anfs.source.list" => 2, "pcm.list" => 2, "ppm.list" => 1, "pmm.list" => 1 }, @calls)
  end

  test "reads at most once per window while events keep coming" do
    run_with(Array.new(20) { [event("source.updated", "anfs/kernel"), 0.5] }.flatten, wait: 10)

    gaps = @times["anfs.source.list"].each_cons(2).map { |earlier, later| later - earlier }
    assert_operator gaps.size, :>=, 4
    gaps.each { assert_operator it, :>=, WINDOW }
  end

  test "reads at once on the first event after a quiet spell" do
    run_with([3, event("source.updated", "anfs/kernel")], wait: 4)

    first, second = @times["anfs.source.list"]
    assert_in_delta 4.0, second - first
  end

  test "coalesces the re-renders a burst of events causes" do
    @store.put("containers", result(VALKEY))
    queue = @hub.subscribe
    verbs = %w[created started died removed]

    run_with(Array.new(200) { |i| container(verbs[i % 4], "valkey_valkey_1") } +
             Array.new(200) { event("report.created", "r-1") })

    tally = keys(queue).tally
    assert_equal 2, tally["containers"]
    assert_equal 2, tally["events"]
  end

  test "re-reads every kind on its own interval, with or without the bus" do
    @kinds.map! { it.with(every: 10) }

    run_with([], wait: 29) # 30 s: each kind's first list, the first reconcile after its share, then every 10 s

    assert_equal [4, 4, 4, 4], @calls.values
  end

  test "spreads the kinds' reconciles over the interval" do
    @kinds.map! { it.with(every: 8) }

    run_with([], wait: 3.5) # 4.5 s: the first lists, then the reconciles due by then (2 and 4)

    assert_equal({ "anfs.source.list" => 2, "pcm.list" => 2, "ppm.list" => 1, "pmm.list" => 1 }, @calls)
  end

  test "re-reads a tool's kinds when a command run from here ends, and no other" do
    run_with([], wait: 1) do |poller|
      poller.nudge("pmm")
      @clock.advance(WINDOW)
    end

    assert_equal({ "anfs.source.list" => 1, "pcm.list" => 1, "ppm.list" => 1, "pmm.list" => 2 }, @calls)
  end

  test "does nothing while nothing happens: no read, no spin, until a kind's reconcile is due" do
    run_with([], wait: 140) # the first reconcile is due after a kind's share of 600 s: 150 s

    assert_equal({ "anfs.source.list" => 1, "pcm.list" => 1, "ppm.list" => 1, "pmm.list" => 1 }, @calls)
  end
end

class CoalescerTest < UiTest
  def setup = @clock = ManualClock.new
  def teardown = @clock.stop

  test "runs the first call at once, then one for all the calls within the window, at its end" do
    runs = Queue.new
    coalescer = Anfs::Coalescer.new(window: 0.3, clock: @clock)

    coalescer.call(:k) { runs << :now }
    50.times { coalescer.call(:k) { runs << :later } }
    coalescer.call(:other) { runs << :other }

    assert_equal %i[now other], Array.new(runs.size) { runs.pop }
    @clock.advance(0.4)
    assert_equal [:later], Array.new(runs.size) { runs.pop }
    @clock.advance(0.35)
    coalescer.call(:k) { runs << :quiet }
    assert_equal :quiet, runs.pop(timeout: 0.05)
  end
end
