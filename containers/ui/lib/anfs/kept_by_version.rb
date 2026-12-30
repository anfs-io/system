# frozen_string_literal: true

module Anfs
  # The ui's read cache (the ui-kit's Anfs::ReadCache: kept TTL seconds, served stale while the ui
  # runs and read again behind the page) for every read but those anfsd keeps by the versions of the stores
  # they name (keel, anfs-klmu0; lifeboat Q4, keel Q7): a method that says "x-anfs-cache": "store"
  # in rpc.discover (`cli_cmd --cache store`: wim count, wim graph show, wim unit list|show, dsm
  # count, dsm question list, dsm record list|show, ...) is asked every time, since anfsd answers
  # it from its own cache while each store is at the version it was read at (never stale) and
  # reads it again only after a store moved: kept here too, a page would show the old rows up to
  # ten minutes after a change. Only when the ui reaches the API through a socket (anfsd's: the
  # container's, or the native ui's when anfsd serves it, the ui-kit's Anfs::RPC.client); through
  # a pipe to `anfs rpc` nothing keeps them, and every read stays kept here as before.
  #
  # rpc.discover is read in the background (every tool's schema: 7-10 s on a busy start, jersey
  # anfs-6deiy), never waited on: until it answers every read is kept, as while it fails, and when
  # it answers what was kept of its methods is forgotten, so the next read of one asks anfsd.
  #
  #   Anfs::KeptByVersion.install(rpc)                     # its client's cache, before the first read
  #   Anfs::KeptByVersion.install(other, kept: Anfs::KeptByVersion.of(rpc))   # the same methods, read once
  class KeptByVersion < ReadCache
    # How long a failed read of which methods they are is kept before it is asked again
    RETRY = 60

    # Which methods anfsd keeps: a list, or read once in the background from a callable, shared
    # by the caches that follow it (one rpc.discover for all the ui's clients); each is told when
    # they are known, to forget what it kept of them
    class Methods
      def initialize(source, clock: Clock::REAL)
        @source = source
        @clock = clock
        @lock = Mutex.new
        @kept = source.respond_to?(:call) ? nil : Set.new(Array(source))
        @reading = false
        @failed_at = nil
        @followers = []
      end

      # A cache told when the methods are known (its forget_kept)
      def follow(cache) = @lock.synchronize { @followers << cache }

      # The methods, once known; until then none (every read kept) while they are read in the
      # background, and for RETRY seconds after that read failed
      def to_set
        @lock.synchronize do
          return @kept if @kept
          return Set.new if @reading || (@failed_at && @clock.now - @failed_at < RETRY)

          @reading = true
        end
        @clock.thread { read }
        @lock.synchronize { @kept || Set.new }
      end

      private

      def read
        kept = Set.new(@source.call)
        followers = @lock.synchronize do
          @kept = kept
          @followers.dup
        end
        followers.each { it.forget_kept(kept) }
      rescue SDK::Error, KeyError, NoMethodError, TypeError
        @lock.synchronize { @failed_at = @clock.now }
      ensure
        @lock.synchronize { @reading = false }
      end
    end

    # Its Methods (another client's cache may follow them: install's kept:)
    attr_reader :methods_kept

    # The rpc's client given this cache (rpc: an Anfs::RPC); methods: the kept methods (a list),
    # else read from rpc.discover once, when the API is anfsd's socket (rpc.socket?); kept: another
    # cache's Methods (KeptByVersion.of), followed in their place
    def self.install(rpc, methods: nil, kept: nil, clock: Clock::REAL)
      client = rpc.models.client
      kept ||= Methods.new(methods || (-> { from_discover(client) } if rpc.socket?), clock:)
      client.cache = new(kept:, clock:)
      rpc
    end

    # The Methods the cache an install gave rpc follows
    def self.of(rpc) = rpc.models.client.cache.methods_kept

    # The methods rpc.discover says anfsd keeps by store version
    def self.from_discover(client)
      Array(client.call_raw("rpc.discover", {})["methods"]).filter_map do |method|
        method["name"] if method.is_a?(Hash) && method["x-anfs-cache"] == "store"
      end
    end

    # methods: a list, a callable that gives one (read once, in the background), or nil: none
    # (every read kept); kept: a Methods to follow in their place
    def initialize(methods: nil, kept: nil, clock: Clock::REAL, **)
      super(clock:, **)
      @methods_kept = kept || Methods.new(methods, clock:)
      @methods_kept.follow(self)
    end

    # A client's read (its key [method, params]) of a method anfsd keeps is read now; any other
    # value as the SDK's cache keeps it
    def cached(key, *, **, &)
      return yield if kept?(key)

      super
    end

    # Whether a key is a read of a method anfsd keeps by store version
    def kept?(key) = key.is_a?(Array) && key.first.is_a?(String) && kept_methods.include?(key.first)

    def kept_methods = @methods_kept.to_set

    # What it kept of these methods, forgotten: from now on they are asked every time
    def forget_kept(methods)
      @mutex.synchronize { @cache.delete_if { |key, _| key.is_a?(Array) && methods.include?(key.first) } }
    end
  end
end
