# frozen_string_literal: true

# The ui's time budgets (keel, anfs-klmu0: Plan step 6), against a running ui: wim's items list and
# an item's page on the models, through the ui's one connection (anfsd's socket when it serves the
# API). Each is the best of RUNS, and a budget missed is a failure. Skipped unless ANFS_UI_BUDGET_URL
# names a ui (a job's own, in the foreground on its own port: packages/ui/README.md, "A job's ui,
# in the foreground"); never the live ui's service. Each budget prints a BUDGET line.
#
#   ANFS_UI_BUDGET_URL=http://127.0.0.1:9301 bundle exec ruby -Itest test/budget_test.rb
#
#   ANFS_UI_BUDGET_PLACE   the pages' place (default /admin: Admin's, every store's)
#   ANFS_UI_BUDGET_ITEM    the item whose page is timed (default: the list's first row)
#   ANFS_UI_BUDGET_ROOT    an organisation's root (/anfs): its items, docs and questions pages,
#                          warm, read from the store below it (anfs-q78qb)
#   ANFS_UI_BUDGET_WRITES  1: the write budgets too, which change the item; give it a store of a
#                          sandbox's (never one the person works in)
#   ANFS_UI_BUDGET_FILE    with the writes: the item's file, edited by hand for the outside change
#                          (its store, the directory above its own, read for the saves' commits)
#   ANFS_UI_BUDGET_SAVE_TOOL  with the writes: main's tool path, ms (`wim update <item> state=...`
#                          run on the same store, best of 3): a save is held within 25% of it
#
# The reads: the list warm < 100 ms, an item's page < 100 ms, an organisation's root pages warm
# < 100 ms each. The writes: the first list after a save (the ui's own, a state change: from its
# commit) < 1 s; the save itself (the PATCH until its commit is the store's HEAD) within 25% of the
# tool's; an outside change (the item's title edited in its file) visible in the list < 1 s.
require "minitest/autorun"
require "net/http"
require "uri"

# The writes' steps: a save as the item's page sends it, its job waited for, a page read until it
# shows a change
module BudgetWrites
  # RUNS saves of the item, its state flipped each time: each [the save until its commit is the
  # store's (store: its directory), the list after it until it shows the item in its new state];
  # each save's job ended before the next
  def saves(store)
    token, cookie = session_of(get("#{items}/#{item}"))
    state = listed?("ready") ? "draft" : "ready"
    Array.new(self.class::RUNS) do
      head = head_of(store)
      command = nil
      saved = ms { command = save(item, state, token, cookie).tap { until_committed(store, head) } }
      took = ms { until_seen("#{items}?state=#{state}") { it.include?(%(data-id="#{item}")) } }
      until_ended(command)
      state = state == "ready" ? "draft" : "ready"
      [saved, took]
    end
  end

  def head_of(store) = IO.popen(["git", "-C", store, "rev-parse", "HEAD"], &:read).strip

  # Waits until the store's HEAD is no longer head (the save's commit); flunks after WAIT seconds
  def until_committed(store, head)
    deadline = now + self.class::WAIT
    sleep self.class::POLL while head_of(store) == head && now < deadline
    refute_equal(head, head_of(store), "#{store}: no commit in #{self.class::WAIT} s")
  end

  # A page's CSRF token and its cookies (the session's among them)
  def session_of(page)
    token = page.body[/<meta name="csrf-token" content="([^"]+)"/, 1] or flunk("no csrf token")
    [token, page.get_fields("set-cookie").to_a.map { it[/\A[^;]+/] }.join("; ")]
  end

  # A state change from the item's page, as its select sends it (a PATCH, as a job): the job's page
  def save(id, state, token, cookie)
    headers = { "X-CSRF-Token" => token, "Cookie" => cookie, "Origin" => url,
                "Accept" => "text/vnd.turbo-stream.html" }
    request = Net::HTTP::Patch.new("#{items}/#{id}", headers)
    request.set_form_data("state" => state)
    response = http.request(request)
    assert_includes(%w[200 202 204 303], response.code, "PATCH #{id}: #{response.code}")
    response.body[%r{/commands/[a-z0-9]+}] || flunk("PATCH #{id}: no job's page in #{response.body[0, 200]}")
  end

  # Reads a job's page until its status, beside its heading, is no longer running (the save's
  # commit made); flunks unless it ended ok
  def until_ended(command)
    status = nil
    until_seen(command) { (status = it[%r{</h1><span [^>]*>([^<]+)</span>}, 1]) && status != "running" }
    assert_equal("ok", status, "#{command}: the save #{status}")
  end

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  # Reads path until the block says its body has the change; flunks after WAIT seconds
  def until_seen(path)
    deadline = now + self.class::WAIT
    loop do
      return if yield(get(path).body)

      flunk("#{path}: the change not seen in #{self.class::WAIT} s") if now > deadline

      sleep self.class::POLL
    end
  end
end

class BudgetTest < Minitest::Test
  include BudgetWrites

  RUNS = 3
  # [ms] each budget's
  LIST = 100
  ITEM = 100
  SAVE = 1000
  OUTSIDE = 1000
  # a save, its commit included, at most this times main's tool path (ANFS_UI_BUDGET_SAVE_TOOL, ms:
  # wim update's own time on the same store, measured by the caller; padlock's 25%)
  SAVE_OVER = 1.25
  # How long a write's change is waited for, at most, and how often it is looked for
  WAIT = 10
  POLL = 0.02

  def setup
    skip "ANFS_UI_BUDGET_URL names no ui" if url.empty?
  end

  def url = ENV.fetch("ANFS_UI_BUDGET_URL", "").chomp("/")

  def place = ENV.fetch("ANFS_UI_BUDGET_PLACE", "/admin").chomp("/")

  def writes? = ENV["ANFS_UI_BUDGET_WRITES"] == "1"

  def http
    @http ||= Net::HTTP.start(URI(url).host, URI(url).port, read_timeout: 30)
  end

  def get(path, headers = {})
    response = http.get(path, headers)
    assert_equal("200", response.code, "GET #{path}: #{response.code}")
    response
  end

  # [ms] of a block's run
  def ms
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000
  end

  # The best of RUNS, after one read to warm it (the store's models built, anfsd's cache filled); a
  # page that moved (Admin's item of a store an organisation has: its space's page) where it went
  def best(path)
    path = moved(path)
    get(path)
    Array.new(RUNS) { ms { get(path) } }.min
  end

  def moved(path)
    response = http.get(path)
    response.code == "302" ? URI(url).merge(response["location"]).request_uri : path
  end

  def report(name, took, budget)
    puts format("BUDGET %<name>-28s %<took>8.1f ms (budget %<budget>d ms, best of %<runs>d)",
                name:, took:, budget:, runs: RUNS)
    assert_operator(took, :<, budget, "#{name}: #{took.round(1)} ms, over its #{budget} ms")
  end

  def items = "#{place}/items"

  def item
    @item ||= ENV["ANFS_UI_BUDGET_ITEM"].to_s.then do |id|
      id.empty? ? get(items).body[/data-id="([a-z][a-z0-9]*-[a-z0-9]{4,})"/, 1] || flunk("no row in #{items}") : id
    end
  end

  def test_the_list_warm
    report("list warm", best(items), LIST)
  end

  def test_an_items_page
    report("item #{item}", best("#{items}/#{item}"), ITEM)
  end

  # An organisation's root pages, whose root space keeps no store (anfs-q78qb: each asked dsm store
  # show of it, a failure of seconds, on every request)
  def test_an_organisations_root_pages_warm
    root = ENV.fetch("ANFS_UI_BUDGET_ROOT", "").chomp("/")
    skip "ANFS_UI_BUDGET_ROOT names no organisation" if root.empty?

    %w[items docs questions].each { |page| report("root #{root}/#{page}", best("#{root}/#{page}"), LIST) }
  end

  def test_the_first_list_after_a_save
    skip "ANFS_UI_BUDGET_WRITES=1 and ANFS_UI_BUDGET_FILE run it" unless writes? && ENV["ANFS_UI_BUDGET_FILE"]

    runs = saves(File.dirname(ENV.fetch("ANFS_UI_BUDGET_FILE"), 2))
    report("first list after a save", runs.map(&:last).min, SAVE)
    tool = ENV["ANFS_UI_BUDGET_SAVE_TOOL"].to_f
    report("a save", runs.map(&:first).min, (tool * SAVE_OVER).round) if tool.positive?
  end

  def listed?(state) = get("#{items}?state=#{state}").body.include?(%(data-id="#{item}"))

  def test_an_outside_change_visible
    skip "ANFS_UI_BUDGET_WRITES=1 and ANFS_UI_BUDGET_FILE run it" unless writes? && ENV["ANFS_UI_BUDGET_FILE"]

    file = ENV.fetch("ANFS_UI_BUDGET_FILE")
    took = Array.new(RUNS) do |run|
      title = "Budget run #{Process.pid}-#{run}"
      File.write(file, File.read(file).sub(/^title: .*$/, "title: #{title}"))
      ms { until_seen(items) { it.include?(title) } }
    end.min
    report("outside change visible", took, OUTSIDE)
  end
end
