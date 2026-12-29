# frozen_string_literal: true

module Anfs
  # Who may change things through the tailnet (anfs-0ha10). A request the tailnet's serve passes on
  # says who sent it, its Tailscale-User-Login header; the guard (roda.rb's may_act?) lets it change
  # things only when that login is one of these: the app's setting ANFS_UI_WRITERS
  # (comma-separated); else none: no tailnet request may change anything (the safe default). Not
  # tsm's: tsm is this host's Tailscale client and keeps no policy (anfs-zob9x Q8); fleet's devices
  # will carry the grants later. A login is compared as Tailscale writes it, case aside.
  class Writers
    def initialize(env: ENV)
      @env = env
    end

    def include?(login)
      login = login.to_s.strip.downcase
      !login.empty? && logins.include?(login)
    end

    def logins = @env.fetch("ANFS_UI_WRITERS", "").split(",").map { it.strip.downcase }.reject(&:empty?)
  end
end
