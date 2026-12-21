# frozen_string_literal: true

require "securerandom"

module Anfs
  # The stale banner's Restart (anfs-zpilh): `pcm down ui`, then `pcm up ui`, run on the host as one
  # detached run of the toolkit API (`anfs.detach`, core AGENTS.md "Detached runs"; the SDK's anfs.detach), each run a
  # method (pcm.down, pcm.up). The request
  # that starts it is answered at once, and the run goes on outside it: the down stops this very
  # process, and with it the connection that asked. pcm has no restart verb, so it is down then up,
  # never anything but ui.
  #
  # Its state is the host's (`anfs.detached`, {"name":"ui-restart"}), so a process started by the restart sees how
  # it ended too: read on the first page, then again while it runs, at most every `every` seconds.
  # A failure that ended after this process started is what a page says (the banner stays, with
  # pcm's last error line); an older one is a restart this process came after. Offered only through
  # the toolkit API: on the host (bundle exec puma) the container is not this process.
  class Restart
    NAME = "ui-restart"
    COMMANDS = [{ method: "pcm.down", params: { service: "ui" } },
                { method: "pcm.up", params: { service: "ui" } }].freeze
    # A failure this long before the process started is still its own: pcm up's last step ends
    # after the container it started is up
    SLACK = 5

    # What a page shows: running, failed (error: pcm's last line), or neither
    State = Data.define(:status, :error, :ended) do
      def running? = status == "running"
      def failed? = status == "failed"
    end

    # boot: this process, for the page's poll (a new one is the restart done)
    attr_reader :boot

    def initialize(cli: CLI.new, every: 3, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) },
                   started_at: Time.now.to_i)
      @cli = cli
      @every = every
      @clock = clock
      @started_at = started_at
      @boot = SecureRandom.hex(6)
      @mutex = Mutex.new
      @state = nil
      @checked_at = nil
    end

    def available? = @cli.listener?

    # Starts it: the state is running, or failed with why it could not start (the API's error)
    def start
      result = @cli.read { it.anfs.detach(runs: COMMANDS, name: NAME, yes: true) }
      started = result.ok? && result.rows.respond_to?(:detached) && result.rows.detached == NAME
      settle("running", nil) if started
      settle("failed", result.ok? ? "the toolkit API did not start it" : result.error) unless started
    end

    # The restart as a page shows it: running, failed (this process's concern), else nil
    def state
      return unless available?

      refresh if due?
      current = @mutex.synchronize { @state }
      current if current&.running? || (current&.failed? && current.ended.to_i >= @started_at - SLACK)
    end

    def running? = state&.running? || false

    # What GET /restart answers: the page's poll
    def to_h = { boot:, status: state&.status }

    private

    def settle(status, error)
      @mutex.synchronize do
        @state = State.new(status:, error:, ended: (Time.now.to_i unless status == "running"))
        @checked_at = @clock.call
      end
    end

    def due?
      @mutex.synchronize { @checked_at.nil? || (@state&.running? && @clock.call - @checked_at >= @every) }
    end

    def refresh
      result = @cli.read { it.anfs.detached(name: NAME) }
      # The API not reached (no answer, no code): what was known stands
      return @mutex.synchronize { @checked_at = @clock.call } if !result.ok? && result.code.nil?

      found = found(result)
      @mutex.synchronize do
        @state = found
        @checked_at = @clock.call
      end
    end

    # anfs.detached's answer as a State, nil when there is none on record
    def found(result)
      answer = result.rows if result.ok?
      return unless answer.respond_to?(:status) && answer.status

      State.new(status: answer.status, error: answer.error, ended: answer.ended)
    end
  end
end
