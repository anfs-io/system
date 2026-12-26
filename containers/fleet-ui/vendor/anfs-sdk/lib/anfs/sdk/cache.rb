# frozen_string_literal: true

module Anfs
  module SDK
    # What a client read, kept so a caller does not wait on a tool every time it asks (anfs-z1jkv,
    # moved down from the ui-kit's ReadCache: anfs-sbfx0, one policy for every consumer). A value
    # is kept ttl seconds; older, up to stale_ttl, it is served at once while one thread reads it
    # again (stale while revalidate), so a caller waits for a tool only on its first read. On a
    # miss one thread reads and the others asking for the same key meanwhile wait for its value
    # (one read, not one per caller). clear forgets everything (a write changed something); a read
    # begun before it is not kept. A read again that keep refuses forgets the value it would have
    # replaced, unless stale_if says the old one may stay (only an API not reached keeps it).
    #
    #   cache = Anfs::SDK::Cache.new
    #   anfs = Anfs.client(cache:)
    #   anfs.cached.wsm.space.show(space: "anfs")      # a read, kept (Client#cached)
    #   cache.cached([:count, path], 30) { ... }       # any value
    class Cache
      # How long a read's result is kept, and how old one is still served while it is read again
      TTL = 15
      STALE_TTL = 600
      ALWAYS = ->(_) { true }

      # What the cache measures its ages on and runs its reads again in: monotonic seconds, a
      # thread (a test gives one whose time it moves, and whose threads it runs at once)
      class Clock
        def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        def thread(&) = Thread.new(&)

        REAL = new.freeze
      end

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

      attr_reader :ttl, :stale_ttl

      # clock: anything with now and thread (Clock::REAL); ttl and stale_ttl in seconds
      def initialize(clock: Clock::REAL, ttl: TTL, stale_ttl: STALE_TTL)
        @clock = clock
        @ttl = ttl
        @stale_ttl = stale_ttl
        @mutex = Mutex.new
        @cache = {}      # key => [when, value]
        @flights = {}    # key => Flight, while one thread reads it first
        @refreshing = {} # key => true, while one thread reads it again
        @generation = 0  # clear's count: a read that began before the last clear is not kept
      end

      # The block's value, kept ttl seconds under key (when keep says so of it); older, up to
      # stale_ttl, it is served while the block runs again in the background (once at a time). A
      # value read again that keep refuses forgets the old one, unless stale_if says it may stay.
      # What the block raises is raised (to every caller waiting on it) and nothing is kept; a
      # read again that raises forgets the old value, unless stale_if (given the error) keeps it.
      def cached(key, ttl = @ttl, keep: ALWAYS, stale_if: ALWAYS, &block)
        hit = @mutex.synchronize { @cache[key] }
        if hit
          age = @clock.now - hit.first
          return hit.last if age < ttl
          return revalidate(key, keep, stale_if, block) || hit.last if age < @stale_ttl
        end
        first(key, keep, block)
      end

      def clear
        @mutex.synchronize do
          @cache.clear
          @generation += 1
        end
      end

      # How many values it holds
      def size = @mutex.synchronize { @cache.size }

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

      # A value read again: kept as store keeps it, or the old one forgotten (unless stale_if
      # keeps it)
      def replace(key, keep, stale_if, value, generation)
        return store(key, keep, value, generation) if keep.call(value) || stale_if.call(value)

        forget(key, generation)
      end

      def forget(key, generation) = @mutex.synchronize { @cache.delete(key) if generation == @generation }

      # A new value for key, read by a thread (one keep refuses forgets the old, unless stale_if
      # keeps it; so does an error); nil (the caller serves the old one)
      def revalidate(key, keep, stale_if, block)
        return if @mutex.synchronize { @refreshing[key].tap { @refreshing[key] = true } }

        generation = @mutex.synchronize { @generation }
        @clock.thread do
          replace(key, keep, stale_if, block.call, generation)
        rescue StandardError => e
          forget(key, generation) unless stale_if.call(e)
        ensure
          @mutex.synchronize { @refreshing.delete(key) }
        end
        nil
      end
    end
  end
end
