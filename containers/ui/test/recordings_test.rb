# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "cgi"

# Recordings (stencil, anfs-60csf): a consenting browser's sessions, kept in the ui's state. rrweb's
# events here are shaped as its record() emits them (a Meta, a full snapshot, the pointer's moves,
# clicks and the document's scroll); nothing is recorded by a browser.
module RecordingEvents
  T = 1_767_225_600_000

  def visit(href, at:, width: 1440, height: 900)
    [{ "type" => 4, "timestamp" => at, "data" => { "href" => href, "width" => width, "height" => height } },
     { "type" => 2, "timestamp" => at + 10,
       "data" => { "node" => { "id" => 1, "type" => 0, "childNodes" => [] },
                   "initialOffset" => { "left" => 0, "top" => 0 } } }]
  end

  def incremental(at, data) = { "type" => 3, "timestamp" => at, "data" => data }

  # positions: [x, y, its time before the event's]
  def moves(at, *positions)
    incremental(at, { "source" => 1, "positions" => positions.map do |(left, top, off)|
      { "x" => left, "y" => top, "timeOffset" => off }
    end })
  end

  def click(at, left, top) = incremental(at, { "source" => 2, "type" => 2, "id" => 5, "x" => left, "y" => top })

  def scroll(at, top, id: 1) = incremental(at, { "source" => 3, "id" => id, "x" => 0, "y" => top })

  # Events on /admin/events at 1440 (a rest, a click, a scroll of the document, a click below it),
  # then /anfs/items on a phone
  def session
    [*visit("http://localhost/admin/events?type=agm", at: T),
     moves(T + 1000, [100, 200, -400], [110, 200, 0]),
     click(T + 1500, 110, 200),
     scroll(T + 2000, 300),
     scroll(T + 2100, 50, id: 9),
     click(T + 2500, 40, 100),
     *visit("http://localhost/anfs/items", at: T + 5000, width: 390, height: 844),
     click(T + 6000, 20, 30)]
  end
end

class RecordingsModelTest < UiTest
  include RecordingEvents

  def setup
    @dir = Dir.mktmpdir
    @recordings = Anfs::Recordings.new(dir: File.join(@dir, "recordings"), enabled: true)
  end

  def teardown = FileUtils.rm_rf(@dir)

  ID = "0123456789abcdef"

  test "appends a batch as a line of the recording's file, private to its owner" do
    assert @recordings.append(ID, session.first(3))
    assert @recordings.append(ID, session.drop(3))

    file = @recordings.file(ID)
    assert_equal 2, File.readlines(file).size
    assert_equal "600", format("%o", File.stat(file).mode & 0o777)
    assert_equal "700", format("%o", File.stat(File.dirname(file)).mode & 0o777)
  end

  test "refuses what is not a batch of events, and an id that is not one" do
    refute @recordings.append(ID, [])
    refute @recordings.append(ID, [{ "type" => "x", "timestamp" => 1 }])
    refute @recordings.append(ID, { "type" => 4 })
    refute @recordings.append("../../etc/passwd", session)
    refute @recordings.append("0123", session)
    refute File.exist?(@recordings.dir) && !Dir.empty?(@recordings.dir)
  end

  test "reads a recording into its visits: each page, its viewport, how long" do
    @recordings.append(ID, session)

    summary = @recordings.summary(ID)
    assert_equal ["/admin/events", "/anfs/items"], summary.pages
    assert_equal 6000, summary.duration
    first, second = summary.visits
    assert_attributes first, path: "/admin/events", width: 1440, height: 900, start: T, finish: T + 5000, index: 0
    assert_equal "desktop", first.bucket.key
    assert_attributes second, path: "/anfs/items", width: 390, index: 7
    assert_equal "phone", second.bucket.key
  end

  test "a page's heat map: its clicks at the page's coordinates (the document's scroll added), the rests as dwell" do
    @recordings.append(ID, session)

    map = @recordings.heatmap("/admin/events", Anfs::Recordings.bucket("desktop"))
    cells = map[:cells].to_h { |x, y, clicks, dwell| [[x, y], [clicks, dwell]] }
    assert_equal [0, 400], cells[[96, 200]], "the first rest (400 ms until the next), no click"
    assert_equal 1, cells[[104, 200]].first, "the click where the pointer rested"
    assert_equal 3000, cells[[104, 200]].last, "the last rest, capped at DWELL_CAP"
    assert_equal [1, 0], cells[[40, 400]], "the click below the scroll: 100 + 300"
    assert_equal ID, map[:backdrop][:id]
    assert_equal 0, map[:backdrop][:visit].index
    assert_empty @recordings.heatmap("/admin/events", Anfs::Recordings.bucket("phone"))[:cells]
  end

  test "a visit's events, for a heat map's backdrop: from its Meta to the next visit's" do
    @recordings.append(ID, session)

    assert_equal 7, @recordings.events(ID, visit: 0).size
    assert_equal 3, @recordings.events(ID, visit: 7).size
    assert_empty @recordings.events(ID, visit: 3)
    assert_equal 10, @recordings.events(ID).size
  end

  test "the pages, the most visited first, with the widths they were seen at" do
    @recordings.append(ID, session)
    @recordings.append("fedcba9876543210", visit("http://localhost/anfs/items", at: T + 9000))

    pages = @recordings.pages
    assert_equal(["/anfs/items", "/admin/events"], pages.map { it[:path] })
    assert_equal %w[desktop phone], pages.first[:buckets]
  end

  test "deletes a recording; a line that is not JSON is skipped" do
    @recordings.append(ID, session)
    File.write(@recordings.file(ID), "not json\n", mode: "a")

    assert_equal 2, @recordings.summary(ID).visits.size
    assert @recordings.delete(ID)
    refute @recordings.exist?(ID)
    assert_empty @recordings.list
  end

  test "is in the ui's state, and on unless ANFS_UI_RECORDING=0" do
    assert_equal "/s/anfs/tools/anfs-ui/recordings", Anfs::Recordings.default_dir({ "ANFS_STATE_HOME" => "/s/anfs" })
    assert_equal "/x/anfs/tools/anfs-ui/recordings", Anfs::Recordings.default_dir({ "XDG_STATE_HOME" => "/x" })
    assert_equal "/r", Anfs::Recordings.default_dir({ "_ANFS_UI_RECORDINGS_DIR" => "/r" })
    assert Anfs::Recordings.enabled?({})
    refute Anfs::Recordings.enabled?({ "ANFS_UI_RECORDING" => "0" })
  end
end

# The app over a recordings' directory of its own
module RecordingApp
  include RecordingEvents

  ORIGIN = { "HTTP_ORIGIN" => "http://localhost" }.freeze
  ID = "0123456789abcdef"
  COOKIE = Views::Recordings::COOKIE

  def setup
    @dir = Dir.mktmpdir
    @recordings = Anfs::Recordings.new(dir: @dir, enabled: true)
    header "Host", "localhost"
  end

  def teardown = FileUtils.rm_rf(@dir)

  def app
    recordings = @recordings
    @app ||= Class.new(App) do
      opts[:jobs] = FakeJobs.new
      opts[:local_only] = false
      opts[:remote_actions] = false
      opts[:recordings] = recordings
    end.app
  end

  def token
    get Views::Recordings::PATH, {}, ORIGIN
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
  end

  def post_events(id, events, csrf: token, env: ORIGIN)
    post "/admin/recordings/#{id}/events", JSON.generate(events),
         env.merge("CONTENT_TYPE" => "application/json", "HTTP_X_CSRF_TOKEN" => csrf)
  end
end

# The ask, the consent and the recorder's writes
class RecordingConsentTest < AppTest
  include RecordingApp

  test "asks on every page until this browser answers, and loads nothing of rrweb" do
    get "/admin/events"

    body = last_response.body
    assert_has body, Views::Recordings::ASK, 'id="recording-ask"', 'action="/admin/recordings/consent"',
               'name="consent" value="on"', 'name="consent" value="off"', 'name="back" value="/admin/events"',
               '<meta name="anfs-recording" content="off" data-turbo-track="reload"'
    refute_has body, '<script src="/vendor/rrweb/', '<script type="module" src="/recording/recorder.js',
               "recording-indicator"
  end

  test "Record: a session cookie, back to the page; then the indicator and the recorder, no banner" do
    csrf = token
    post Views::Recordings::CONSENT, { "_csrf" => csrf, "consent" => "on", "back" => "/admin/events?type=agm" }, ORIGIN

    assert_equal 303, last_response.status
    assert_equal "/admin/events?type=agm", last_response.headers["location"]
    cookie = last_response.headers["set-cookie"].downcase
    assert_has cookie, "#{COOKIE}=on", "path=/", "samesite=strict", "httponly"
    refute_match(/expires=/i, cookie)

    get "/admin/events"
    body = last_response.body
    assert_has body, '<meta name="anfs-recording" content="on"', "recording-indicator", "Stop recording",
               "/vendor/rrweb/rrweb.min.js?v=", "/recording/recorder.js?v="
    refute_has body, 'id="recording-ask"'
  end

  test "Not now lasts a year, and nothing is loaded nor asked again" do
    csrf = token
    post Views::Recordings::CONSENT, { "_csrf" => csrf, "consent" => "off", "back" => "//evil.example/" }, ORIGIN

    assert_equal "/admin/recordings", last_response.headers["location"], "only a page's own path goes back"
    assert_match(/expires=/i, last_response.headers["set-cookie"])
    get "/admin/events"
    refute_has last_response.body, 'id="recording-ask"', '<script src="/vendor/rrweb/', "recording-indicator"
  end

  test "consent is a guarded write: the token and this origin" do
    token
    post Views::Recordings::CONSENT, { "consent" => "on" }, ORIGIN
    assert_equal 403, last_response.status

    post Views::Recordings::CONSENT, { "_csrf" => token, "consent" => "on" }, { "HTTP_ORIGIN" => "null" }
    assert_equal 403, last_response.status
  end

  test "a batch is written only while this browser's consent is on" do
    post_events(ID, session)
    assert_equal 403, last_response.status
    refute @recordings.exist?(ID)

    set_cookie "#{COOKIE}=on"
    post_events(ID, session)
    assert_equal 204, last_response.status
    assert_equal 10, @recordings.events(ID).size

    post_events(ID, [{ "nope" => 1 }])
    assert_equal 422, last_response.status
    post "/admin/recordings/#{ID}/events", "{", ORIGIN.merge("CONTENT_TYPE" => "application/json",
                                                             "HTTP_X_CSRF_TOKEN" => token)
    assert_equal 400, last_response.status
    post_events(ID, session, csrf: "wrong")
    assert_equal 403, last_response.status
  end
end

# The list, a replay, a page's heat map, Delete
class RecordingPagesTest < AppTest
  include RecordingApp

  test "lists the recordings and the pages recorded, each to its heat map" do
    @recordings.append(ID, session)
    get Views::Recordings::PATH

    body = last_response.body
    assert last_response.ok?
    assert_has body, "<title>Recordings · anfs</title>", 'id="recording-0123456789abcdef"',
               'href="/admin/recordings/0123456789abcdef"', "6 s", "/admin/events, /anfs/items",
               'href="/admin/recordings/pages/admin/events?width=desktop"',
               'href="/admin/recordings/pages/anfs/items?width=phone"',
               '<form method="delete" action="/admin/recordings/0123456789abcdef"', "Record this browser",
               '<meta name="turbo-visit-control" content="reload">'
    refute_has body, 'id="recording-ask"', '<script type="module" src="/recording/recorder.js'
  end

  test "a recording's replay: the player over its events, its pages in order; inline styles let in for it" do
    @recordings.append(ID, session)
    get "/admin/recordings/#{ID}"

    assert last_response.ok?
    assert_has last_response.body, 'data-controller="recording-replay"',
               'data-recording-replay-url-value="/admin/recordings/0123456789abcdef/events"',
               "/vendor/rrweb/rrweb.min.js?v=", "/vendor/rrweb/rrweb.css?v=", "/recording/player.js?v=",
               'data-recording-replay-offset-param="5000"', "0:05"
    csp = last_response.headers["content-security-policy"]
    assert_match(/style-src 'self' 'unsafe-inline'/, csp)
    assert_match(/img-src 'self' data:/, csp)
    assert_match(/script-src 'self' 'nonce-/, csp)

    get "/admin/events"
    refute_match(/unsafe-inline/, last_response.headers["content-security-policy"])
  end

  test "its events as JSON, one visit's for a heat map's backdrop" do
    @recordings.append(ID, session)
    get "/admin/recordings/#{ID}/events"
    assert_equal 10, JSON.parse(last_response.body).size
    assert_equal "no-store", last_response.headers["cache-control"]

    get "/admin/recordings/#{ID}/events", { "visit" => "7" }
    assert_equal 3, JSON.parse(last_response.body).size

    get "/admin/recordings/fedcba9876543210/events"
    assert_equal 404, last_response.status
  end

  test "a page's heat map at a width, its cells for the map; a 404 for a page no recording has" do
    @recordings.append(ID, session)
    get "/admin/recordings/pages/admin/events", { "width" => "desktop", "show" => "dwell" }

    body = last_response.body
    assert last_response.ok?
    assert_has body, 'data-controller="recording-heatmap"',
               'data-recording-heatmap-url-value="/admin/recordings/0123456789abcdef/events?visit=0"',
               'data-recording-heatmap-show-value="dwell"', "2 clicks", "1440 × 900",
               'href="/admin/recordings/pages/admin/events?width=phone&show=dwell"'
    cells = JSON.parse(CGI.unescapeHTML(body[/data-recording-heatmap-cells-value="([^"]+)"/, 1]))
    assert_includes cells, [40, 400, 1, 0]

    get "/admin/recordings/pages/admin/events", { "width" => "phone" }
    assert_has last_response.body, "No visit of this page was recorded at this width."

    get "/admin/recordings/pages/nowhere"
    assert_equal 404, last_response.status
  end

  test "Delete removes the recording, guarded" do
    @recordings.append(ID, session)
    csrf = token
    delete "/admin/recordings/#{ID}", { "_csrf" => csrf }, { "HTTP_ORIGIN" => "null" }
    assert_equal 403, last_response.status
    assert @recordings.exist?(ID)

    delete "/admin/recordings/#{ID}", { "_csrf" => csrf }, ORIGIN
    assert_equal 303, last_response.status
    refute @recordings.exist?(ID)
    get "/admin/recordings/#{ID}"
    assert_equal 404, last_response.status
  end

  test "is in the rail's Observe" do
    get "/admin/events"
    assert_has last_response.body, 'href="/admin/recordings"', ">Recordings<"
  end

  test "ANFS_UI_RECORDING=0: no ask, no state, no page" do
    @recordings.instance_variable_set(:@enabled, false)
    get "/admin/events"
    refute_has last_response.body, 'id="recording-ask"', "anfs-recording"

    get Views::Recordings::PATH
    assert_equal 404, last_response.status
    set_cookie "#{COOKIE}=on"
    post_events(ID, session, csrf: "x")
    assert_equal 404, last_response.status
  end
end
