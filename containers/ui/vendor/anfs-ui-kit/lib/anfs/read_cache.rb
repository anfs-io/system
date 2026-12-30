# frozen_string_literal: true

require "anfs/sdk"

module Anfs
  # What the ui keeps so a page does not wait on a tool every time it is asked for (anfs-z1jkv).
  # The mechanism is the SDK's now (Anfs::SDK::Cache, anfs-sbfx0: kept READ_TTL seconds, served
  # stale up to STALE_TTL, its own a day, while one thread reads it again, one read for concurrent
  # askers, clear), and a client's reads go through the client's own (Anfs::RPC#cached, a plugin's
  # read: one cache, one policy, every write through the client clears it). This is the same cache for what is no
  # read through the client: a plugin's counts (cached(key, ttl)), and a page's own Results (read:
  # an Anfs::Result kept when ok; read again, the tool's error forgets it, an unreachable API keeps
  # it served).
  #
  #   cache = Anfs::ReadCache.new
  #   cache.read(rpc, rpc.request { it.wsm.space.show(space: "anfs") })   # an Anfs::Result, ok ones kept
  #   cache.cached([:count, path], 30) { ... }                       # any value
  #
  # A ui serves what it last read for as long as it runs (STALE_TTL, not the SDK's ten minutes),
  # read again behind the page: a page opened after a quiet spell shows at once rather than waiting
  # on each of its tools again (the list's 10 s after an hour away, dill anfs-l3ntf). Its writes,
  # a command's end and the bus's events still clear what they change.
  class ReadCache < SDK::Cache
    READ_TTL = TTL
    STALE_TTL = 24 * 3600

    def initialize(clock: Clock::REAL, ttl: TTL, stale_ttl: STALE_TTL) = super
    # An error raised while reading again keeps the old value (the block's own: never a Result's)
    KEEP_STALE = ->(value) { !value.respond_to?(:unreachable?) || value.unreachable? }

    # A read's Anfs::Result (rpc's: an Anfs::RPC), kept READ_TTL seconds when it succeeded; read
    # again, the tool's error forgets it (only an unreachable API's keeps it served)
    def read(rpc, request)
      cached([:read, request], READ_TTL, keep: :ok?.to_proc, stale_if: KEEP_STALE) do
        rpc.read(request.method, request.params)
      end
    end
  end
end
