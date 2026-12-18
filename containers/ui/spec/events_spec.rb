# frozen_string_literal: true

# Activity's event log (anfs-krb5q): every event with a severity, filtered, sorted and paged in the
# URL, a page per event.
RSpec.describe "Activity's event log" do
  include Rack::Test::Methods

  def event(type, time, id:, **attrs)
    { "specversion" => "1.0", "id" => id, "source" => "/anfs/host", "type" => "io.anfs.#{type}",
      "time" => time, "datacontenttype" => "application/json", "actor" => "podman", "anfsv" => 1,
      "data" => {} }.merge(attrs.transform_keys(&:to_s))
  end

  def id(number) = format("01a287cd-0000-7000-8000-%012d", number)

  let(:now) { Time.utc(2026, 12, 18, 12) }

  let(:events) do
    Anfs::EventLog.new.tap do |log|
      log.add(event("container.started", "2026-12-10T10:00:00.000Z", id: id(1), subject: "ui_ui_1", host: "mbp2"))
      log.add(event("package.failed", "2026-12-18T11:00:00.000Z", id: id(2), subject: "core/pcm", host: "mbp2",
                                                                  actor: "shell:rob",
                                                                  data: { "package" => "pcm", "step" => "install" }))
      log.add(event("lease.expired", "2026-12-18T11:30:00.000Z", id: id(3), subject: "coordinator",
                                                                 severity: "warn", host: "sapphire",
                                                                 source: "/anfs/spaces/tkj76y3nfx",
                                                                 spacepath: "anfs-dev"))
      log.add(event("run.failed", "2026-12-18T11:45:00.000Z", id: id(4), subject: "anfs-krb5q", actor: "anfsd",
                                                              data: { "item" => "anfs-krb5q" }))
      log.add(event("report.filed", "2026-12-18T11:50:00.000Z", id: id(5), subject: "r-20261218-1",
                                                                severity: "debug", host: "mbp2"))
    end
  end
  let(:app) do
    events = self.events
    now = self.now
    Class.new(App) do
      opts.merge!(store: store_with, events:, bus_status: Anfs::BusStatus.new(log: ->(_) {}),
                  jobs: Anfs::Jobs.new(hub: Anfs::Hub.new), now: -> { now })
    end.app
  end

  before { header "Host", "localhost" }

  def rows = last_response.body.scan(/data-event="([^"]+)"/).flatten.map { it[-2..].to_i }

  describe Anfs::EventLog do
    it "gives every event a severity: its own, else its verb's (failed, refused, denied: error)" do
      expect(events.all.to_h { [it.type, it.severity] })
        .to eq("container.started" => "info", "package.failed" => "error", "lease.expired" => "warn",
               "run.failed" => "error", "report.filed" => "debug")
      expect(Anfs::EventLog.entry({ "type" => "io.anfs.approval.refused",
                                    "severity" => "loud" }).severity).to eq("error")
      expect(Anfs::EventLog.entry({ "type" => "io.cnfs.partitia.report.filed" }).domain).to eq("cnfs.partitia.report")
    end

    it "keeps an id once, newest first, an older one where its time puts it" do
      events.add(event("package.failed", "2026-12-18T11:00:00.000Z", id: id(2)))
      events.add(event("pod.created", "2026-12-12T00:00:00.000Z", id: id(6)))

      expect(events.all.map { it.id[-1].to_i }).to eq([5, 4, 3, 2, 6, 1])
    end

    it "reads the log's month files, the recorder's too, skips what is not JSON, and merges the bus's" do
      Dir.mktmpdir do |dir|
        FileUtils.mkdir_p(["#{dir}/host", "#{dir}/tkj76y3nfx"])
        File.write("#{dir}/host/2026-11.jsonl", "#{JSON.generate(event("pod.created", "2026-11-01T00:00:00.000Z",
                                                                       id: id(7)))}\nnot json\n")
        File.write("#{dir}/tkj76y3nfx/2026-12.bus.jsonl",
                   "#{JSON.generate(event("report.closed", "2026-12-18T11:55:00.000Z", id: id(8)))}\n" \
                   "#{JSON.generate(event("package.failed", "2026-12-18T11:00:00.000Z", id: id(2)))}\n")
        File.write("#{dir}/host/notes.txt", "x")

        events.load(dir)

        expect(events.state).to eq(:loaded)
        expect(events.all.map { it.id[-1].to_i }).to eq([8, 5, 4, 3, 2, 1, 7])
      end
      expect(Anfs::EventLog.new.tap { it.load("/nonexistent") }.state).to eq(:unmounted)
    end

    it "keeps at most KEEP, the newest" do
      log = Anfs::EventLog.new(keep: 2)
      3.times { log.add(event("pod.created", "2026-12-0#{it + 1}T00:00:00.000Z", id: id(it))) }

      expect(log.all.map(&:id)).to eq([id(2), id(1)])
      log.add(event("pod.created", "2026-12-01T00:00:00.000Z", id: id(0))) # dropped, so new again: still too old
      expect(log.all.size).to eq(2)
    end
  end

  describe Anfs::EventFilters do
    def filters(query) = Anfs::EventFilters.new(events.all, Rack::Utils.parse_query(query), now: now)

    it "takes warn+ as warn and above, a level as itself, and anything else not at all" do
      expect(filters("severity=warn%2B").apply.map(&:type)).to eq(%w[run.failed lease.expired package.failed])
      expect(filters("severity=error").apply.map(&:type)).to eq(%w[run.failed package.failed])
      expect(filters("severity=loud").selected).to eq({})
      expect(filters("severity=^info%2B").apply.map(&:type)).to eq(%w[report.filed])
    end

    it "filters by time, domain, host (none), not, and words; counts each choice with the others held" do
      expect(filters("since=1d").apply.size).to eq(4)
      expect(filters("since=1h&domain=run").apply.map(&:type)).to eq(%w[run.failed])
      expect(filters("host=none").apply.map(&:type)).to eq(%w[run.failed])
      expect(filters("host=mbp2&not=host").apply.map(&:type)).to eq(%w[run.failed lease.expired])
      expect(filters("q=core+pcm").apply.map(&:type)).to eq(%w[package.failed])

      f = filters("severity=error&domain=package")
      expect(f.counts(Anfs::EventFilters::BY_KEY["domain"])).to eq("run" => 1, "package" => 1)
      expect(f.counts(Anfs::EventFilters::BY_KEY["severity"])).to eq("error" => 1)
      expect(f.choices(Anfs::EventFilters::BY_KEY["severity"])).to eq([["error", 1], ["warn", 0], ["info", 0],
                                                                       ["debug", 0]])
    end

    it "keeps every filter in its links, a cell's link to only its value, page left out" do
      f = filters("severity=error&since=1d&page=2&sort=type&dir=asc")

      expect(f.only("/events", "domain", "run")).to eq("/events?severity=error&domain=run&since=1d&sort=type&dir=asc")
      expect(f.without("/events", "severity")).to eq("/events?since=1d&sort=type&dir=asc")
      expect(f.toggled("/events", "severity")).to eq("/events?severity=error&not=severity&since=1d&sort=type&dir=asc")
      expect(f.cleared("/events")).to eq("/events?sort=type&dir=asc")
    end
  end

  it "is where Activity opens: every event, nothing hidden, Events the first tab, Commands the second" do
    get "/events"

    expect(last_response).to be_ok
    body = last_response.body
    expect(rows).to eq([5, 4, 3, 2, 1])
    expect(body.scan(%r{<nav aria-label="Activity".*?</nav>}m).first.scan(/href="([^"]+)"/).flatten)
      .to eq(%w[/events /jobs])
    expect(body).to include('href="/events" class=', ">Activity<", "5 events")
    expect(body).to include('<turbo-frame id="events-page" target="_top">', 'data-controller="facets"')
  end

  it "filters by severity in the URL, with each facet's counts, and says so" do
    get "/events", severity: "error"

    expect(rows).to eq([4, 2])
    expect(last_response.body).to include("2 of 5 events", 'aria-label="Severity: Errors"')
    expect(last_response.body).to match(/name="domain" value="run".*?>1</m)
    expect(last_response.body).to include('aria-current="true" aria-label="Severity: Errors"')

    get "/events", severity: "warn+", domain: "lease"
    expect(rows).to eq([3])

    get "/events", severity: "error", since: "1h", sort: "type", dir: "asc"
    expect(rows).to eq([2, 4])
  end

  it "sums up the last day's errors and warnings, each a link to that list" do
    get "/events"

    body = last_response.body
    expect(body).to include('href="/events?severity=error&since=1d"', "2 errors",
                            'href="/events?severity=warn%2B&since=1d"', "3 warnings and errors",
                            'href="/events?severity=warn%2B&domain=package&since=1d"')
  end

  it "makes a row's every value a filter, its type the link to the event's page, two lines on a phone" do
    get "/events", severity: "error"

    body = last_response.body
    expect(body).to include('href="/events?severity=error&domain=package"',
                            "href=\"/events/#{id(2)}?back=%2Fevents%3Fseverity%3Derror\"",
                            'data-turbo-frame="_top"', "after:absolute after:inset-0", "max-sm:basis-full",
                            "events-sort mb-2 block sm:hidden")
  end

  it "shows an event: every attribute, its data, the pages of what it names, the way back" do
    get "/events/#{id(2)}", back: "/events?severity=error"

    expect(last_response).to be_ok
    body = last_response.body
    expect(body).to include("<h1", "package.failed", 'href="/events?severity=error"', "Attributes",
                            'href="/events?host=mbp2"', 'href="/events?actor=shell%3Arob"',
                            "error (from the verb)", "Data", "install", 'href="/packages?q=core%2Fpcm"',
                            "As stored", "&quot;step&quot;: &quot;install&quot;")

    get "/events/#{id(3)}", back: "https://evil.example/"
    expect(last_response.body).to include('href="/spaces?q=anfs-dev"', 'href="/events"')
    expect(last_response.body).not_to include('href="https://evil.example/"', "from the verb")

    get "/events/#{id(9)}"
    expect(last_response.status).to eq(404)
  end

  it "says the log is not mounted when it is not, and still shows the bus's" do
    events.load(nil)
    get "/events"

    expect(last_response.body).to include("the event log is not mounted (ANFS_UI_EVENTS_DIR)")
    expect(rows.size).to eq(5)
  end
end
