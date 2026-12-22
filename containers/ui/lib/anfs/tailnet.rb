# frozen_string_literal: true

module Anfs
  # Where this ui is on the person's tailnet, so a phone can open it (System's "Open on your
  # phone"): anfs/tsm's `tsm serve list`, a read (its cli_cmd --grant read) the toolkit API runs
  # (its package opens tsm: meta: {rpc: true}), is every URL `tailscale serve` serves from this
  # host and the local target it reaches. The ui's own are those whose target's port is the one
  # it is published on (ANFS_UI_PORT, pcm's; on the host PORT); the others (a VM's ui on :8443)
  # are listed as other things served.
  #
  # Read on the first page that asks, kept TTL seconds, then served while it is read again in the
  # background (the hub's "tailnet" key re-renders the pages when it changed). It never raises: no
  # tsm, a refusal or no tailscale is an Answer with its error, and nothing served is none.
  class Tailnet
    TTL = 60
    KEY = "tailnet"
    # anfs/tsm's method (core's: the SDK types its rows)
    METHOD = "tsm.serve.list"

    Served = Data.define(:url, :target, :port, :host, :funnel, :online)

    # mine: this ui's URLs; others: what else this machine serves; error: why it is not known (nil
    # when it is). port: the port mine are matched by.
    Answer = Data.define(:mine, :others, :error, :port) do
      def known? = error.nil?
      def served? = mine.any?
      def online? = mine.all?(&:online)
      def funnel? = mine.any?(&:funnel)
      def url = mine.first&.url
    end

    def self.port(env = ENV) = (env["ANFS_UI_PORT"].to_s[/\A\d+\z/] || env["PORT"].to_s[/\A\d+\z/] || "9292").to_i

    def self.answer(result, port)
      return Answer.new(mine: [], others: [], error: result.error, port:) unless result.ok?

      served = Array(result.rows).filter_map { served(it) }
      mine, others = served.partition { it.port == port }
      Answer.new(mine:, others:, error: nil, port:)
    end

    # A row of tsm serve list (the SDK's typed row: anfs/tsm is core's); nil for one that is not a web URL
    def self.served(row)
      return unless row.respond_to?(:url) && row.url.to_s.start_with?("https://", "http://")

      Served.new(url: row.url, target: row.target.to_s, port: row.port&.to_i, host: row.host.to_s,
                 funnel: row.funnel == true, online: row.online != false)
    end

    def initialize(cli: CLI.new, hub: nil, port: self.class.port, ttl: TTL, clock: Clock::REAL)
      @cli = cli
      @clock = clock
      @hub = hub
      @port = port
      @ttl = ttl
      @mutex = Mutex.new
      @answer = nil
      @read_at = nil
      @reading = false
    end

    # The answer: read now the first time, else the one kept (read again behind it when old)
    def current
      return refresh unless (answer = @mutex.synchronize { @answer })

      revalidate if now - @read_at >= @ttl
      answer
    end

    # A new answer, read now; the hub hears when it changed
    def refresh
      answer = self.class.answer(@cli.list(METHOD), @port)
      changed = @mutex.synchronize do
        old = @answer
        @answer = answer
        @read_at = now
        !old.nil? && old != answer
      end
      @hub&.publish(KEY) if changed
      answer
    end

    private

    def revalidate
      return if @mutex.synchronize { @reading.tap { @reading = true } }

      @clock.thread do
        refresh
      rescue StandardError
        nil
      ensure
        @mutex.synchronize { @reading = false }
      end
    end

    def now = @clock.now
  end
end
