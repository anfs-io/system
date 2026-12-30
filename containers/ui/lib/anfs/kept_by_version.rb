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
  #   Anfs::KeptByVersion.install(rpc)        # its client's cache, before the first read
  class KeptByVersion < ReadCache
    # How long a failed read of which methods they are is kept before it is asked again
    RETRY = 60

    # The rpc's client given this cache (rpc: an Anfs::RPC); methods: the kept methods (a list),
    # else read from rpc.discover once, when the API is anfsd's socket (rpc.socket?)
    def self.install(rpc, methods: nil, clock: Clock::REAL)
      client = rpc.models.client
      source = methods || (-> { from_discover(client) } if rpc.socket?)
      client.cache = new(methods: source, clock:)
      rpc
    end

    # The methods rpc.discover says anfsd keeps by store version
    def self.from_discover(client)
      Array(client.call_raw("rpc.discover", {})["methods"]).filter_map do |method|
        method["name"] if method.is_a?(Hash) && method["x-anfs-cache"] == "store"
      end
    end

    # methods: a list, a callable that gives one (read once), or nil: none (every read kept)
    def initialize(methods: nil, clock: Clock::REAL, **)
      super(clock:, **)
      @clock = clock
      @methods = methods
      @kept = methods.respond_to?(:call) ? nil : Set.new(Array(methods))
      @kept_lock = Mutex.new
      @failed_at = nil
    end

    # A client's read (its key [method, params]) of a method anfsd keeps is read now; any other
    # value as the SDK's cache keeps it
    def cached(key, *, **, &)
      return yield if kept?(key)

      super
    end

    # Whether a key is a read of a method anfsd keeps by store version
    def kept?(key) = key.is_a?(Array) && key.first.is_a?(String) && kept_methods.include?(key.first)

    def kept_methods
      @kept_lock.synchronize do
        @kept || (@failed_at && @clock.now - @failed_at < RETRY ? Set.new : read_kept)
      end
    end

    private

    def read_kept
      @kept = Set.new(@methods.call)
    rescue SDK::Error, KeyError, NoMethodError, TypeError
      @failed_at = @clock.now
      Set.new
    end
  end
end
