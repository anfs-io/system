# frozen_string_literal: true

require "test_helper"

# Every time is a <time datetime> in UTC; the browser shows it in its own zone (public/local_time.js,
# tested under node by sort_test's node --test test/js). The text is the fallback, in UTC.
class ClockViewTest < UiTest
  VIEW = Class.new(Phlex::HTML) do
    include Views::Clock

    def initialize(value)
      super()
      @value = value
    end

    def view_template = clock(@value)
  end

  def view = VIEW

  test "writes the UTC instant, the local-time controller, and UTC text with the date when not today" do
    at = Time.new(2025, 3, 1, 9, 5, 7.25r, "+02:00")
    assert_equal '<time datetime="2025-03-01T07:05:07.250Z" title="2025-03-01 07:05:07 UTC" ' \
                 'data-controller="local-time">Mar 1 07:05 UTC</time>', view.new(at).call
    assert_equal 7200, at.utc_offset # the caller's time is not changed
  end

  test "writes the time alone for today, and – for none" do
    now = Time.now
    utc = now.getutc
    assert_has view.new(now).call, %(datetime="#{utc.iso8601(3)}"), ">#{utc.strftime("%H:%M:%S")} UTC<"
    assert_equal '<span class="muted">–</span>', view.new(nil).call
  end

  test "says the day in words for the day style: today, yesterday, else the date (anfs-wcnh2)" do
    now = Time.utc(2026, 12, 18, 12)
    assert_equal "Today at 09:05 UTC", Views::Clock.text(Time.utc(2026, 12, 18, 9, 5), now, :day)
    assert_equal "Yesterday at 23:59 UTC", Views::Clock.text(Time.utc(2026, 12, 17, 23, 59), now, :day)
    assert_equal "Dec 1 at 07:00 UTC", Views::Clock.text(Time.utc(2026, 12, 1, 7, 0), now, :day)
    assert_equal "Dec 1 2025 at 07:00 UTC", Views::Clock.text(Time.utc(2025, 12, 1, 7, 0), now, :day)
  end

  test "is used for every time the pages show" do
    log = Anfs::EventLog.new
    log.add({ "type" => "io.anfs.run.started", "time" => "2026-10-23T21:22:07.804+02:00" })
    assert_has Views::Events.new(log:).call, '<time datetime="2026-10-23T19:22:07.804Z"'
    bus = Anfs::BusStatus::State.new(state: :connected, since: Time.utc(2026, 10, 23, 1), detail: "x", retry_at: nil)
    assert_has Views::BusLine.new(bus:).call, 'since <time datetime="2026-10-23T01:00:00.000Z"'

    snapshot = Anfs::Store::Snapshot.new(result: Anfs::Result.new(rows: [], error: nil, exit_code: 0),
                                         changed_at: Time.utc(2026, 10, 23, 2))
    panel = Views::Panel.new(kind: Anfs::KINDS.fetch("stacks"), snapshot:).call
    assert_has panel, '<dt>Last changed</dt><dd><time datetime="2026-10-23T02:00:00.000Z"'
  end
end
