# frozen_string_literal: true

module Anfs
  # Who may change things through the tailnet (anfs-0ha10; anfs-qu9s8: writes only from the logins
  # tsm's policy lists). A request the tailnet's serve passes on says who sent it, its
  # Tailscale-User-Login header; the guard (roda.rb's may_act?) lets it change things only when
  # that login is one of these. Read from tsm's policy through the toolkit API (`tsm policy show`,
  # its writers: a list of logins) when tsm has one, kept TTL seconds; else the app's setting
  # ANFS_UI_WRITERS (comma-separated); else none: no tailnet request may change anything (the safe
  # default). A login is compared as Tailscale writes it, case aside.
  class Writers
    TTL = 60
    POLICY = "tsm.policy.show"

    def initialize(rpc: nil, env: ENV, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @rpc = rpc
      @env = env
      @clock = clock
      @mutex = Mutex.new
      @read_at = nil
      @policy = nil
    end

    def include?(login)
      login = login.to_s.strip.downcase
      !login.empty? && logins.include?(login)
    end

    # The logins, tsm's policy's when it has one, else the setting's
    def logins = policy || setting

    def setting = @env.fetch("ANFS_UI_WRITERS", "").split(",").map { it.strip.downcase }.reject(&:empty?)

    private

    # tsm's policy's writers, read at most every TTL seconds; nil when there is no policy to read
    # (no tsm, a tsm without one, the API not reached)
    def policy
      return unless @rpc

      @mutex.synchronize do
        now = @clock.call
        if @read_at.nil? || now - @read_at >= TTL
          @read_at = now
          @policy = read_policy
        end
        @policy
      end
    end

    def read_policy
      result = @rpc.read(POLICY)
      return unless result.ok?

      writers = result.rows.respond_to?(:to_h) ? result.rows.to_h.transform_keys(&:to_s)["writers"] : nil
      Array(writers).map { it.to_s.strip.downcase }.reject(&:empty?) if writers
    rescue StandardError
      nil
    end
  end
end
