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
#
# The reads: the list warm < 100 ms, an item's page < 100 ms, an organisation's root pages warm
# < 100 ms each. The writes: the first list after a save
# (the ui's own, a state change) < 1 s; an outside change (the item's title edited in its file)
# visible in the list < 1 s.
require "minitest/autorun"
require "net/http"
require "uri"

class BudgetTest < Minitest::Test
  RUNS = 3
  # [ms] each budget's
  LIST = 100
  ITEM = 100
  SAVE = 1000
  OUTSIDE = 1000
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
    skip "ANFS_UI_BUDGET_WRITES=1 runs the writes" unless writes?

    page = get("#{items}/#{item}")
    token = page.body[/<meta name="csrf-token" content="([^"]+)"/, 1] or flunk("no csrf token")
    cookie = page["set-cookie"].to_s[/\A[^;]+/]
    state = listed?("ready") ? "draft" : "ready"
    took = Array.new(RUNS) do
      save(item, state, token, cookie)
      took = ms { until_seen("#{items}?state=#{state}") { it.include?(%(data-id="#{item}")) } }
      state = state == "ready" ? "draft" : "ready"
      took
    end.min
    report("first list after a save", took, SAVE)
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

  # A state change from the item's page, as its select sends it (a PATCH, as a job)
  def save(id, state, token, cookie)
    headers = { "X-CSRF-Token" => token, "Cookie" => cookie, "Origin" => url,
                "Accept" => "text/vnd.turbo-stream.html" }
    request = Net::HTTP::Patch.new("#{items}/#{id}", headers)
    request.set_form_data("state" => state)
    response = http.request(request)
    assert_includes(%w[200 202 204 303], response.code, "PATCH #{id}: #{response.code}")
  end

  # Reads path until the block says its body has the change; flunks after WAIT seconds
  def until_seen(path)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + WAIT
    loop do
      return if yield(get(path).body)

      flunk("#{path}: the change not seen in #{WAIT} s") if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep POLL
    end
  end
end
