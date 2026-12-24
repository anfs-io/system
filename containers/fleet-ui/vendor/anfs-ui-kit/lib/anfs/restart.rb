# frozen_string_literal: true

module Anfs
  # The stale banner's Restart (anfs-zpilh): `pcm down ui`, then `pcm up ui` (natively, anfs-0ha10:
  # `anfs ui restart`, Anfs::UIKit's restart_calls), run on the host as one
  # detached call of the toolkit API (`anfs.detach`, core AGENTS.md "Detached calls"; the SDK's anfs.detach), each call
  # a method (pcm.container.down, pcm.container.up). The request
  # that starts it is responded to at once, and the calls go on outside it: the down stops this very
  # process, and with it the connection that asked. pcm has no restart verb, so it is down then up,
  # never anything but ui.
  #
  # Its state is the host's (`anfs.detached`, {"name":"ui-restart"}), so a process started by the restart sees how
  # it ended too: read on the first page, then again while it runs, at most every `every` seconds.
  # A failure that ended after this process started is what a page says (the banner stays, with
  # pcm's last error line); an older one is a restart this process came after. Offered only through
  # the toolkit API: on the host (bundle exec puma) the container is not this process.
  class Restart
    # The app's container (Anfs::UIKit.service: ui, fleet-ui), down then up
    def self.name_for(service = UIKit.service) = "#{service}-restart"

    # The calls (Anfs::UIKit's restart_calls: the container's pcm down and up, or the native app's
    # anfs.ui.restart, anfs-0ha10)
    def self.calls = UIKit.config.restart_calls
    # A failure this long before the process started is still its own: pcm up's last step ends
    # after the container it started is up
    SLACK = 5

    # What a page shows: running, failed (error: pcm's last line), or neither
    State = Data.define(:status, :error, :ended) do
      def running? = status == "running"
      def failed? = status == "failed"
    end

    # boot: this process (Anfs::UIKit.boot), for the page's poll (a new one is the restart done)
    attr_reader :boot

    def initialize(rpc: RPC.new, every: 3, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) },
                   started_at: Time.now.to_i)
      @rpc = rpc
      @every = every
      @clock = clock
      @started_at = started_at
      @boot = UIKit.boot
      @mutex = Mutex.new
      @state = nil
      @checked_at = nil
    end

    # The container's through the socket pcm gives it (on the host the container is not this
    # process); the native app's through either (the pipe's detached call outlives this process)
    def available? = UIKit.native? || @rpc.socket?

    # Starts it: the state is running, or failed with why it could not start (the API's error)
    def start
      name = self.class.name_for
      result = @rpc.read { it.anfs.detach(calls: self.class.calls, name:, yes: true) }
      return settle("running", nil) if detached?(result, name)

      settle("failed", result.ok? ? "the toolkit API did not start it" : result.error)
    end

    def detached?(result, name) = result.ok? && result.rows.respond_to?(:detached) && result.rows.detached == name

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
      result = @rpc.read { it.anfs.detached(name: self.class.name_for) }
      # The API not reached (no response, no code): what was known stands
      return @mutex.synchronize { @checked_at = @clock.call } if !result.ok? && result.code.nil?

      found = found(result)
      @mutex.synchronize do
        @state = found
        @checked_at = @clock.call
      end
    end

    # anfs.detached's result as a State, nil when there is none on record
    def found(result)
      detached = result.rows if result.ok?
      return unless detached.respond_to?(:status) && detached.status

      State.new(status: detached.status, error: detached.error, ended: detached.ended)
    end
  end
end
