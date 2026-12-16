# frozen_string_literal: true

# Every time is a <time datetime> in UTC; the browser shows it in its own zone (public/local_time.js,
# tested under node by sort_spec's node --test spec/js). The text is the fallback, in UTC.
RSpec.describe Views::Clock do
  let(:view) do
    Class.new(Phlex::HTML) do
      include Views::Clock

      def initialize(value)
        super()
        @value = value
      end

      def view_template = clock(@value)
    end
  end

  it "writes the UTC instant, the local-time controller, and UTC text with the date when not today" do
    at = Time.new(2025, 3, 1, 9, 5, 7.25r, "+02:00")
    expect(view.new(at).call).to eq(
      '<time datetime="2025-03-01T07:05:07.250Z" title="2025-03-01 07:05:07 UTC" data-controller="local-time">' \
      "Mar 1 07:05 UTC</time>"
    )
    expect(at.utc_offset).to eq(7200) # the caller's time is not changed
  end

  it "writes the time alone for today, and – for none" do
    now = Time.now
    utc = now.getutc
    expect(view.new(now).call).to include(%(datetime="#{utc.iso8601(3)}"), ">#{utc.strftime("%H:%M:%S")} UTC<")
    expect(view.new(nil).call).to eq('<span class="muted">–</span>')
  end

  it "is used for every time the pages show, sort values untouched" do
    job = Anfs::Jobs::Job.new("ab12", "packages", "stack/node", "install", %w[ppm install -y stack/node], "ok", 0, [],
                              Time.utc(2026, 10, 24, 8, 1, 2))
    jobs = Views::Stream.new(target: "jobs", content: Views::JobList.new(jobs: [job])).call
    expect(jobs).to include('<td data-sort-value="2026-10-24T08:01:02.000Z"><a href="/jobs/ab12">' \
                            '<time datetime="2026-10-24T08:01:02.000Z"')

    log = Anfs::EventLog.new
    log.add({ "type" => "io.anfs.run.started", "time" => "2026-10-23T21:22:07.804+02:00" })
    bus = Anfs::BusStatus::State.new(state: :connected, since: Time.utc(2026, 10, 23, 1), detail: "x", retry_at: nil)
    events = Views::Events.new(events: log.all, bus:).call
    expect(events).to include('<td data-sort-value="2026-10-23T19:22:07.804Z">' \
                              '<time datetime="2026-10-23T19:22:07.804Z"',
                              'since <time datetime="2026-10-23T01:00:00.000Z"')

    snapshot = Anfs::Store::Snapshot.new(result: Anfs::Result.new(rows: [], error: nil, exit_code: 0),
                                         changed_at: Time.utc(2026, 10, 23, 2))
    panel = Views::Panel.new(kind: Anfs::KINDS.fetch("stacks"), snapshot:).call
    expect(panel).to include('<dt>Last changed</dt><dd><time datetime="2026-10-23T02:00:00.000Z"')
  end
end
