# frozen_string_literal: true

require_relative "clock"

module Anfs
  # What the ui read through the toolkit API, kept so a page does not wait on a tool every time it
  # is asked for (anfs-z1jkv): a plugin's reads (Anfs::Plugin#read) and the ui's own (Anfs::RPC#cached:
  # Home's wsm show), one mechanism. A value is kept ttl seconds; older, up to STALE_TTL, it is served
  # at once while one thread reads it again (stale while revalidate), so a page waits for a tool only
  # on its first read. On a miss one thread reads and the others asking for the same key meanwhile
  # wait for its value (one read, not one per caller: a page's concurrent reads often share one,
  # dsm's store list). clear forgets everything: a command run from the ui changed something; a read
  # that began before it is not kept. A read again whose answer is the tool's error (fleet show's
  # "in no fleet" after a `fleet leave` in a terminal) forgets the value it would have replaced: the
  # next ask reads afresh. Only an unreachable API keeps the old value served.
  #
  #   cache = Anfs::ReadCache.new
  #   cache.read(rpc, rpc.request { it.wsm.space.show(space: "anfs") })   # an Anfs::Result, ok ones kept
  #   cache.cached([:count, path], 30) { ... }                       # any value
  class ReadCache
    # How long a read's result is kept, and how old one is still served while it is read again
    READ_TTL = 15
    STALE_TTL = 600
    ALWAYS = ->(_) { true }

    # A read in progress that others wait on: its value, or what it raised
    class Flight
      def initialize
        @mutex = Mutex.new
        @done = ConditionVariable.new
        @state = nil
      end

      def finish(state)
        @mutex.synchronize do
          @state = state
          @done.broadcast
        end
      end

      def value
        @mutex.synchronize { @done.wait(@mutex) until @state }
        kind, value = @state
        kind == :error ? raise(value) : value
      end
    end

    # clock: what its ages are measured on, and its background reads run on (Anfs::Clock)
    def initialize(clock: Clock::REAL)
      @clock = clock
      @mutex = Mutex.new
      @cache = {}      # key => [when, value]
      @flights = {}    # key => Flight, while one thread reads it first
      @refreshing = {} # key => true, while one thread reads it again
      @generation = 0  # clear's count: a read that began before the last clear is not kept
    end

    # A read's Anfs::Result (rpc's: an Anfs::RPC), kept READ_TTL seconds when it succeeded; read
    # again, the tool's error forgets it (only an unreachable API's keeps it served)
    def read(rpc, request)
      cached([:read, request], READ_TTL, keep: :ok?.to_proc, stale_if: :unreachable?.to_proc) do
        rpc.read(request.method, request.params)
      end
    end

    # The block's value, kept ttl seconds under key (when keep says so of it); older, up to
    # STALE_TTL, it is served while the block runs again in the background (once at a time). A
    # value read again that keep refuses forgets the old one, unless stale_if says it may stay.
    def cached(key, ttl, keep: ALWAYS, stale_if: ALWAYS, &block)
      hit = @mutex.synchronize { @cache[key] }
      if hit
        age = @clock.now - hit.first
        return hit.last if age < ttl
        return revalidate(key, keep, stale_if, block) || hit.last if age < STALE_TTL
      end
      first(key, keep, block)
    end

    def clear
      @mutex.synchronize do
        @cache.clear
        @generation += 1
      end
    end

    private

    # Nothing to serve: this thread reads it, or waits for the one that already is
    def first(key, keep, block)
      flight, mine = @mutex.synchronize do
        @flights[key] ? [@flights[key], false] : [(@flights[key] = Flight.new), true]
      end
      return flight.value unless mine

      run(key, keep, block, flight)
    end

    def run(key, keep, block, flight)
      generation = @mutex.synchronize { @generation }
      value = block.call
      store(key, keep, value, generation)
      flight.finish([:ok, value])
      value
    rescue Exception => e # rubocop:disable Lint/RescueException -- the waiters get it, then it goes on
      flight.finish([:error, e])
      raise
    ensure
      @mutex.synchronize { @flights.delete(key) if @flights[key].equal?(flight) }
    end

    def store(key, keep, value, generation)
      return unless keep.call(value)

      @mutex.synchronize { @cache[key] = [@clock.now, value] if generation == @generation }
    end

    # A value read again: kept as store keeps it, or the old one forgotten (unless stale_if keeps it)
    def replace(key, keep, stale_if, value, generation)
      return store(key, keep, value, generation) if keep.call(value) || stale_if.call(value)

      @mutex.synchronize { @cache.delete(key) if generation == @generation }
    end

    # A new value for key, read by a thread (one keep refuses forgets the old, unless stale_if
    # keeps it); nil (the caller serves the old one)
    def revalidate(key, keep, stale_if, block)
      return if @mutex.synchronize { @refreshing[key].tap { @refreshing[key] = true } }

      generation = @mutex.synchronize { @generation }
      @clock.thread do
        replace(key, keep, stale_if, block.call, generation)
      rescue StandardError
        nil
      ensure
        @mutex.synchronize { @refreshing.delete(key) }
      end
      nil
    end
  end
end
