# frozen_string_literal: true

module Anfs
  # The bus's state for the pages: connecting, connected, unreachable (the bus is down: why, and
  # when the next try is), or broken (the reader's credentials are missing: anfs/nats is broken or
  # half-installed), or off (a job's preview, which never joins the bus: BusStatus.preview). It
  # logs one line per change of state and tells the hub ("bus").
  class BusStatus
    State = Data.define(:state, :since, :detail, :retry_at) do
      def connected? = state == :connected
    end

    # The job a preview of the ui is (packages/ui/README.md, "A job's ui"): ANFS_UI_PREVIEW=<job>,
    # or a job's agm sandbox (ANFS_AGM_SANDBOX=<job>); nil, the live ui. A preview never joins the
    # bus: the live ui's durable consumer is not a preview's to share (config.ru).
    def self.preview(env = ENV) = [env["ANFS_UI_PREVIEW"], env["ANFS_AGM_SANDBOX"]].map(&:to_s).find { !it.empty? }

    def initialize(hub: nil, log: ->(line) { warn line })
      @hub = hub
      @log = log
      @mutex = Mutex.new
      @current = State.new(state: :connecting, since: Time.now, detail: nil, retry_at: nil)
    end

    def current = @mutex.synchronize { @current }

    # Only the first time: a retry while unreachable stays unreachable (no flicker, no log line).
    def connecting(url)
      change(:connecting, url, nil) if current.state == :connecting
    end

    def connected(url) = change(:connected, url, nil)

    def unreachable(detail, retry_in) = change(:unreachable, detail, Time.now + retry_in)

    def broken(detail, retry_in) = change(:broken, detail, Time.now + retry_in)

    # A job's preview: not on the bus, deliberately (detail: the job)
    def off(job) = change(:off, job, nil)

    private

    # Logged only when the state itself changes: a bus down for an hour is one line, not one per try.
    def change(state, detail, retry_at)
      previous = nil
      @mutex.synchronize do
        previous = @current
        same = previous.state == state
        @current = State.new(state:, since: same ? previous.since : Time.now, detail:, retry_at:)
      end
      @log.call("anfs-ui: bus #{state}: #{detail}") unless previous.state == state || state == :connecting
      @hub&.changed("bus")
    end
  end
end
