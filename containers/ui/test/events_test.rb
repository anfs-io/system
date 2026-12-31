# frozen_string_literal: true

require "test_helper"

# Activity's event log (anfs-krb5q): every event with a severity, filtered, sorted and paged in the
# URL, a page per event.
class EventsTest < AppTest
  NOW = Time.utc(2026, 12, 18, 12)

  def setup = header("Host", "localhost")

  def event(type, time, id:, **attrs)
    { "specversion" => "1.0", "id" => id, "source" => "/anfs/machine", "type" => "io.anfs.#{type}",
      "time" => time, "datacontenttype" => "application/json", "actor" => "podman", "anfsv" => 1,
      "data" => {} }.merge(attrs.transform_keys(&:to_s))
  end

  def id(number) = format("01a287cd-0000-7000-8000-%012d", number)

  def events
    @events ||= Anfs::EventLog.new.tap do |log|
      log.add(event("container.started", "2026-12-10T10:00:00.000Z", id: id(1), subject: "ui_ui_1", host: "mbp2"))
      log.add(event("package.failed", "2026-12-18T11:00:00.000Z", id: id(2), subject: "anfs/pcm", host: "mbp2",
                                                                  actor: "shell:rob",
                                                                  data: { "package" => "pcm", "step" => "install" }))
      log.add(event("lease.expired", "2026-12-18T11:30:00.000Z", id: id(3), subject: "coordinator",
                                                                 severity: "warn", host: "sapphire",
                                                                 source: "/anfs/spaces/tkj76y3nfx",
                                                                 spacepath: "anfs"))
      log.add(event("run.failed", "2026-12-18T11:45:00.000Z", id: id(4), subject: "anfs-krb5q", actor: "anfsd",
                                                              data: { "item" => "anfs-krb5q" }))
      log.add(event("report.created", "2026-12-18T11:50:00.000Z", id: id(5), subject: "r-20261218-1",
                                                                  severity: "debug", host: "mbp2"))
    end
  end

  def app
    @app ||= begin
      events = self.events
      Class.new(App) do
        opts.merge!(store: store_with, events:, bus_status: Anfs::BusStatus.new(log: ->(_) {}),
                    jobs: FakeJobs.new, now: -> { NOW })
      end.app
    end
  end

  def rows = last_response.body.scan(/data-event="([^"]+)"/).flatten.map { it[-2..].to_i }
  def html = last_response.body
  def ids = events.all.map { it.id[-1].to_i }
end

class EventLogTest < EventsTest
  test "gives every event a severity: its own, else its verb's (failed, refused, denied: error)" do
    assert_equal({ "container.started" => "info", "package.failed" => "error", "lease.expired" => "warn",
                   "run.failed" => "error", "report.created" => "debug" },
                 events.all.to_h { [it.type, it.severity] })
    assert_equal "error", Anfs::EventLog.entry({ "type" => "io.anfs.approval.refused", "severity" => "loud" }).severity
    assert_equal "cnfs.partitia.report", Anfs::EventLog.entry({ "type" => "io.cnfs.partitia.report.filed" }).domain
  end

  test "reads the machine scope from /<layer>/machine and from a line written before as /<layer>/host" do
    assert_equal "machine", Anfs::EventLog.space({ "source" => "/anfs/machine" })
    assert_equal "machine", Anfs::EventLog.space({ "source" => "/anfs/host" })
    assert_equal "machine", Anfs::EventLog.space({ "source" => "/cnfs/machine/appwork" })
    assert_equal "m2vq7cfr4k", Anfs::EventLog.space({ "source" => "/cnfs/spaces/m2vq7cfr4k/partitia" })
  end

  test "keeps an id once, newest first, an older one where its time puts it" do
    events.add(event("package.failed", "2026-12-18T11:00:00.000Z", id: id(2)))
    events.add(event("pod.created", "2026-12-12T00:00:00.000Z", id: id(6)))

    assert_equal [5, 4, 3, 2, 6, 1], ids
  end

  test "reads the log's month files, the recorder's too, skips what is not JSON, and merges the bus's" do
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(["#{dir}/host", "#{dir}/tkj76y3nfx"])
      File.write("#{dir}/host/2026-11.jsonl", "#{JSON.generate(event("pod.created", "2026-11-01T00:00:00.000Z",
                                                                     id: id(7)))}\nnot json\n")
      File.write("#{dir}/tkj76y3nfx/2026-12.bus.jsonl",
                 "#{JSON.generate(event("report.closed", "2026-12-18T11:55:00.000Z", id: id(8)))}\n" \
                 "#{JSON.generate(event("package.failed", "2026-12-18T11:00:00.000Z", id: id(2)))}\n")
      File.write("#{dir}/host/notes.txt", "x")

      events.load(dir)

      assert_equal :loaded, events.state
      assert_equal [8, 5, 4, 3, 2, 1, 7], ids
    end
    assert_equal :unmounted, Anfs::EventLog.new.tap { it.load("/nonexistent") }.state
  end

  test "keeps at most KEEP, the newest" do
    log = Anfs::EventLog.new(keep: 2)
    3.times { log.add(event("pod.created", "2026-12-0#{it + 1}T00:00:00.000Z", id: id(it))) }

    assert_equal [id(2), id(1)], log.all.map(&:id)
    log.add(event("pod.created", "2026-12-01T00:00:00.000Z", id: id(0))) # dropped, so new again: still too old
    assert_equal 2, log.all.size
  end
end

class EventFiltersTest < EventsTest
  def filters(query) = Anfs::EventFilters.new(events.all, Rack::Utils.parse_query(query), now: NOW)
  def types(query) = filters(query).apply.map(&:type)

  test "takes warn+ as warn and above, a level as itself, and anything else not at all" do
    assert_equal %w[run.failed lease.expired package.failed], types("severity=warn%2B")
    assert_equal %w[run.failed package.failed], types("severity=error")
    assert_equal({}, filters("severity=loud").selected)
    assert_equal %w[report.created], types("severity=^info%2B")
  end

  test "filters by time, domain, host (none), not, and words; counts each choice with the others held" do
    assert_equal 4, filters("since=1d").apply.size
    assert_equal %w[run.failed], types("since=1h&domain=run")
    assert_equal %w[run.failed], types("host=none")
    assert_equal %w[run.failed lease.expired], types("host=mbp2&not=host")
    assert_equal %w[package.failed], types("q=anfs+pcm")

    f = filters("severity=error&domain=package")
    assert_equal({ "run" => 1, "package" => 1 }, f.counts(Anfs::EventFilters["domain"]))
    assert_equal({ "error" => 1 }, f.counts(Anfs::EventFilters["severity"]))
    assert_equal [["error", 1], ["warn", 0], ["info", 0], ["debug", 0]], f.choices(Anfs::EventFilters["severity"])
  end

  test "takes the presets, a custom range (a date, the whole day; a time) over since, and words in the data" do
    assert_equal 4, filters("since=3d").apply.size
    assert_equal 5, filters("since=30d").apply.size
    assert_equal %w[container.started], types("from=2026-12-10&to=2026-12-10")
    assert_equal %w[report.created run.failed], types("from=2026-12-18T11:40:00%2B00:00&since=7d")
    assert_nil filters("from=2026-12-18T11:40:00%2B00:00").since
    refute filters("from=yesterday").custom?
    assert_equal %w[package.failed], types("q=install")
  end

  test "folds by type and subject where the first of them is, counting them and their times" do
    events.add(event("package.failed", "2026-12-18T08:00:00.000Z", id: id(6), subject: "anfs/pcm"))
    events.add(event("package.failed", "2026-12-18T09:00:00.000Z", id: id(7), subject: "anfs/ppm"))
    f = filters("group=1")

    folds = f.rows.map { [it.entry.id[-1].to_i, it.count] }
    assert_equal [[5, 1], [4, 1], [3, 1], [2, 2], [7, 1], [1, 1]], folds
    fold = f.rows[3]
    assert_equal [Time.utc(2026, 12, 18, 8), Time.utc(2026, 12, 18, 11)], [fold.first, fold.last]
    assert_equal [1], filters("").rows.map(&:count).uniq
  end

  test "toggles a severity in its set, keeps the view (group, columns, range) in its links" do
    f = filters("severity=error&group=1&col=host&col=bogus&from=2026-12-01")

    assert_equal "/admin/events?severity=error&severity=warn&from=2026-12-01&group=1&col=host",
                 f.toggled_level("/admin/events", "warn")
    assert_equal "/admin/events?from=2026-12-01&group=1&col=host", f.toggled_level("/admin/events", "error")
    assert_equal "/admin/events?severity=error&since=1d&group=1&col=host", f.within("/admin/events", "1d")
    assert_equal "/admin/events?group=1&col=host", f.cleared("/admin/events")
    assert_equal "/admin/events",
                 filters("severity=error&severity=warn&severity=info").toggled_level("/admin/events", "debug")
  end

  test "keeps every filter in its links, a cell's link to only its value, page left out" do
    f = filters("severity=error&since=1d&page=2&sort=type&dir=asc")

    assert_equal "/admin/events?severity=error&domain=run&since=1d&sort=type&dir=asc",
                 f.only("/admin/events", "domain", "run")
    assert_equal "/admin/events?since=1d&sort=type&dir=asc", f.without("/admin/events", "severity")
    assert_equal "/admin/events?severity=error&not=severity&since=1d&sort=type&dir=asc",
                 f.toggled("/admin/events", "severity")
    assert_equal "/admin/events?sort=type&dir=asc", f.cleared("/admin/events")
  end
end

class EventsPageTest < EventsTest
  test "is Events, a place of its own: every event, nothing hidden, no tabs, no bus line (anfs-kygen)" do
    get "/admin/events"

    assert last_response.ok?
    assert_equal [5, 4, 3, 2, 1], rows
    refute_has html, '<nav aria-label="Activity"', ">Activity<"
    refute_has html[%r{<main.*</main>}m], 'class="bus '
    assert_has html, "<h1>Events</h1>", 'href="/admin/events" class=', "5 events",
               '<turbo-frame id="events-page" target="_top">', 'data-controller="facets"'
  end

  test "filters by severity in the URL, with each facet's counts, and says so" do
    get "/admin/events", severity: "error"

    assert_equal [4, 2], rows
    assert_has html, "2 of 5 events", 'aria-label="Error (2), shown"'
    assert_match(/name="domain" value="run".*?>1</m, html)
    assert_has html, 'aria-current="true" title="Error: 2"'

    get "/admin/events", severity: "warn+", domain: "lease"
    assert_equal [3], rows

    get "/admin/events?domain=lease&domain=run" # checkboxes: a key repeated, any of them
    assert_equal [4, 3], rows

    get "/admin/events", severity: "error", since: "1h", sort: "type", dir: "asc"
    assert_equal [2, 4], rows
  end

  test "sums up the last day's errors and warnings, each a link to that list" do
    get "/admin/events"

    assert_has html, 'href="/admin/events?severity=error&since=1d"', "2 errors",
               'href="/admin/events?severity=warn%2B&since=1d"', "3 warnings and errors",
               'href="/admin/events?severity=warn%2B&domain=package&since=1d"'
  end

  test "makes a row's every value a filter, its type the link to the event's page, two lines on a phone" do
    get "/admin/events", severity: "error"

    assert_has html, 'href="/admin/events?severity=error&domain=package"',
               "href=\"/admin/events/#{id(2)}?back=%2Fadmin%2Fevents%3Fseverity%3Derror\"",
               'data-turbo-frame="_top"', "after:absolute after:inset-0", "max-sm:basis-full",
               "events-sort mb-2 block sm:hidden"
  end

  test "shows an event: every attribute, its data, the pages of what it names, the way back" do
    get "/admin/events/#{id(2)}", back: "/admin/events?severity=error"

    assert last_response.ok?
    assert_has html, "<h1", "package.failed", 'href="/admin/events?severity=error"', "Attributes",
               'href="/admin/events?host=mbp2"', 'href="/admin/events?actor=shell%3Arob"',
               "error (from the verb)", "Data", "install", 'href="/admin/packages?q=anfs%2Fpcm"',
               "As stored", "&quot;step&quot;: &quot;install&quot;"

    get "/admin/events/#{id(3)}", back: "https://evil.example/"
    assert_has html, 'href="/admin/spaces/anfs"', 'href="/admin/events"' # the space's page: its path (anfs-ucuop)
    refute_has html, 'href="https://evil.example/"', "from the verb", "spaces?q="

    get "/admin/events/#{id(9)}"
    assert_equal 404, last_response.status
  end

  test "says the log is not mounted when it is not, and still shows the bus's" do
    events.load(nil)
    get "/admin/events"

    assert_has html, "the event log is not mounted (_ANFS_UI_EVENTS_DIR)"
    assert_equal 5, rows.size
  end
end

# The sidebar, the description, folding (anfs-wcnh2)
class EventsSidebarTest < EventsTest
  test "puts the filters in a sidebar: search, time presets and a custom range, severity toggles, domains and " \
       "event types with counts, group similar, the columns" do
    get "/admin/events", severity: "error"

    sidebar = html[%r{<aside id="event-filters".*?</aside>}m]
    assert_has sidebar, 'name="q"', 'aria-label="The last 1D"', 'href="/admin/events?severity=error&since=3d"',
               'aria-label="The last 1M"', 'name="from"', 'name="to"', "Custom range",
               'id="event-filters-type"', 'data-action="input->facets#narrow"', 'name="group" value="1"',
               'name="col" value="host"', "md:filters-closed:hidden", "max-md:sheet-shut:hidden"
    assert_equal %w[error warn info debug], sidebar.scan(/data-level="(\w+)"/).flatten
    # a toggle adds its level to those chosen, or takes it away
    assert_has sidebar, 'href="/admin/events?severity=error&severity=warn"', 'href="/admin/events"'
    assert_match(/name="type" value="run.failed".*?Run failed · run.*?>1</m, sidebar)
    assert_has sidebar, '<input type="hidden" name="severity" value="error">'
    # the phone's Filters button; on a desktop the arrow at the table's top-left corner (anfs-oyg9s)
    assert_has html, 'href="#event-filters"', 'data-action="filter-sidebar#open"', "md:hidden",
               'data-controller="filter-sidebar"', 'data-filter-sidebar-target="sidebar"'
    fold = html[/<button[^>]*class="filter-fold[^>]*>/]
    assert_has fold, 'aria-controls="event-filters"', 'data-action="filter-sidebar#toggle"',
               'data-filter-sidebar-target="fold"'
    assert_operator html.index("filter-fold"), :<, html.index("<thead")
  end

  test "puts the sidebar and the list in panes that scroll each on its own on a desktop, the page fixed " \
       "(anfs-kygen)" do
    get "/admin/events"

    sidebar = html[/<aside id="event-filters"[^>]*>/]
    main = html[/<div class="filter-main[^"]*"/]
    assert_has sidebar, "md:overflow-y-auto", "md:overscroll-contain"
    refute_has sidebar, "md:sticky"
    assert_has main, "md:min-h-0", "md:overflow-y-auto", "md:pl-6", "md:filters-closed:-ml-6"
    # the arrow stays beside the header row as the list scrolls: a sticky line of no height
    assert_match(/<div class="filter-fold-line[^"]*md:sticky md:top-0"><button[^>]*class="filter-fold /, html)
    # the page's height goes to the panes, the table's header stays at the list's top (CSS, no script)
    css = File.read(File.expand_path("../vendor/anfs-ui-kit/assets/app.tailwind.css", __dir__))
    assert_has css, "body:has(.filter-layout) { display: flex;", "main :has(.filter-layout) {",
               ".filter-main thead th { position: sticky; top: 0;"
  end

  test "puts the count, Clear and the last day's summary in the page's header, above the panes" do
    get "/admin/events", severity: "error"

    head = html[%r{<div class="filter-head[^"]*"><header class="page-head events-head">.*?</header></div>}m]
    assert_has head, "<h1>Events</h1>", 'class="events-count', 'class="events-clear',
               'class="events-summary', 'data-action="filter-sidebar#open"'
    assert_operator html.index("filter-head"), :>, html.index('data-controller="filter-sidebar"')
    assert_operator html.index("filter-head"), :<, html.index('<div class="filter-panes')
    assert_operator html.index("filter-panes"), :<, html.index("<aside")
    refute_has html[/<div class="filter-main.*/m], "events-count", "events-summary"
  end

  test "keeps the arrow when nothing matches, so a folded sidebar comes back" do
    get "/admin/events", q: "nothing-has-this"

    assert_has html, "No event matches", "filter-fold"
  end

  test "puts no inline style in its HTML, which the page's CSP would block: a time's day style is a data attribute" do
    get "/admin/events"

    assert_has html, 'data-style="day"'
    refute_match(/<[^>]+\sstyle=/, html)
  end

  test "writes each event's line and its time in words, the type in words, the severity as a bar" do
    get "/admin/events"

    assert_has html, "ppm failed on anfs/pcm at install", "Package failed", "Today at 11:50 UTC",
               "Dec 10 at 10:00 UTC", 'data-style="day"', "h-1.5 w-5"
    assert_equal %w[Domain Event Description Severity Time],
                 html[%r{<thead.*?</thead>}m].scan(/>(Domain|Event|Description|Severity|Time|Host)</).flatten
    get "/admin/events", col: "host"
    assert_has html[%r{<thead.*?</thead>}m], ">Host<"
    assert_has html, 'name="col" value="host" checked'
  end

  test "folds the events of one type and subject into a row with how many and their times, group=1 in the URL" do
    events.add(event("package.failed", "2026-12-18T08:00:00.000Z", id: id(6), subject: "anfs/pcm"))
    events.add(event("package.failed", "2026-12-17T08:00:00.000Z", id: id(7), subject: "anfs/pcm"))
    get "/admin/events", group: "1"

    assert_equal [5, 4, 3, 2, 1], rows
    assert_has html, 'data-count="3"', ">×3<", "Yesterday at 08:00 UTC", "7 events, 5 rows",
               'href="/admin/events?type=package.failed&subject=anfs%2Fpcm"',
               'href="/admin/events?sort=domain&dir=asc&group=1"'

    get "/admin/events", group: "1", q: "pcm", page: "1"
    assert_equal [2], rows
  end
end

# An event's item ids, linked by a store's rules (dsm's declarations through the SDK's Store,
# anfs-89xei Q5 d): the app with Items (an item's path, as wim's plugin gives it) and the stores
# given_stores gives
class EventItemLinksBase < EventsTest
  def app
    @app ||= begin
      events = self.events
      stores = given_stores
      Class.new(App) do
        opts.merge!(store: store_with, events:, bus_status: Anfs::BusStatus.new(log: ->(_) {}), jobs: FakeJobs.new,
                    now: -> { NOW }, stores:)
        define_method(:item_path) { |item| "/admin/items/#{item}" }
      end.app
    end
  end
end

# A store gives its rules: its ids are linked
class EventItemLinksTest < EventItemLinksBase
  def given_stores
    rules = JSON.parse(File.read(File.expand_path("fixtures/store-rules.json", __dir__)))
    row = { "store" => "anfs", "id" => "tkj76y3abc", "source" => "/s/docs", "rules" => rules, "spaces" => {} }
    Anfs::Stores.new(rpc: FakeTools.new({ "dsm.store.list" => [row] }))
  end

  test "links an event's item ids by the store's rules, and a value they say is no id not at all" do
    get "/admin/events/#{id(4)}"
    assert_has html, "Item anfs-krb5q", 'href="/admin/items/anfs-krb5q"'

    get "/admin/events/#{id(1)}"
    assert last_response.ok?
    refute_has html, "Item ui_ui_1", 'href="/admin/items/ui_ui_1"'
  end
end

# No store gives its rules: no item is linked, the ui holds no id grammar of its own
class EventItemLinksNoRulesTest < EventItemLinksBase
  def given_stores = Anfs::Stores.new(rpc: NO_TOOLS)

  test "links no item when no store gives its rules" do
    get "/admin/events/#{id(4)}"
    assert last_response.ok?
    refute_has html, "Item anfs-krb5q", 'href="/admin/items/anfs-krb5q"'
  end
end
