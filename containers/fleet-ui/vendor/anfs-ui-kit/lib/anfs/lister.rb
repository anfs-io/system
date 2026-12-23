# frozen_string_literal: true

module Anfs
  # Keeps the store current without the bus (anfs-k61py: the fleet's ui talks to the tools through
  # RPC alone): every kind listed at start, then every `every` seconds (spread over the interval),
  # and again when a command run from here ends (nudge). anfs's ui has its own (Anfs::Poller), which
  # also follows the bus's events.
  class Lister
    COALESCE = 2

    def initialize(store:, hub:, rpc: RPC.new, kinds: KINDS.values, clock: Clock::REAL)
      @store = store
      @hub = hub
      @rpc = rpc
      @kinds = kinds
      @clock = clock
      @wake = kinds.to_h { [it.key, Queue.new] }
    end

    def start
      @kinds.each_with_index { |kind, i| @clock.thread { poll(kind, kind.every * (i + 1) / @kinds.size) } }
      self
    end

    # One kind listed now; the hub told when its rows changed
    def refresh(kind)
      @hub.changed(kind.key) if @store.put(kind.key, @rpc.list(kind.list_method))
    end

    # A command run from here has ended: the kinds its tool lists, again
    def nudge(tool) = @kinds.each { |kind| @wake[kind.key] << true if kind.tool == tool }

    private

    def poll(kind, first)
      timeout = first
      loop do
        last = @clock.now
        refresh(kind)
        wait(kind, last, timeout)
        timeout = kind.every
      rescue StandardError => e
        warn "#{UIKit.name}: #{kind.key}: #{e.class}: #{e.message}"
        @clock.sleep(kind.every)
      end
    end

    # A nudge within COALESCE of the last list waits out the rest of it; nudges meanwhile ride along
    def wait(kind, last, timeout)
      return unless @clock.pop(@wake[kind.key], timeout)

      rest = last + COALESCE - @clock.now
      @clock.sleep(rest) if rest.positive?
      @wake[kind.key].clear
    end
  end
end
