# frozen_string_literal: true

module Anfs
  module SDK
    # The grant a call of method with params needs: GRANTS', but a read whose x-anfs-write-if
    # param is given at all (pcm.container.logs with follow) is a write, as the API takes it
    def self.grant_of(method, params = {})
      grant = GRANTS[method]
      cond = WRITE_IF[method]
      return grant unless grant == "read" && cond

      params.to_h.transform_keys(&:to_s).key?(cond) ? "write" : grant
    end

    # The API's limit on a call (its rpc_timeout: whole seconds; the API runs the call up to the
    # lower of that and the method's most, LIMITS): asked by a client given one
    # (Client.new(rpc_timeout:), with(rpc_timeout:)) of every method that takes it (LIMITS), or by
    # a call's own params; none: the API's default. The client's timeout is only how long it waits:
    # for an asked limit past it, the limit and GRACE more, so the API's 124 (TimedOut) comes
    # before the client's Timeout. A streaming call has no limit.
    module Limit
      GRACE = 5

      # How long the transport waits; params gain rpc_timeout when the client asks one
      def self.ask(method, params, timeout, rpc_timeout)
        return timeout unless LIMITS.key?(method)

        params["rpc_timeout"] ||= rpc_timeout&.ceil
        params.delete("rpc_timeout") if params["rpc_timeout"].nil?
        asked = params["rpc_timeout"].to_i
        timeout && asked.positive? ? [timeout, asked + GRACE].max : timeout
      end
    end

    # A client's cache (Client, cache:): its cached view, changed!, and a call through it
    module CachedReads
      # A read again that did not reach the API keeps the value served
      UNREACHED = ->(value) { value.is_a?(ConnectionError) }

      # This client, its reads through its cache (the class comment); ArgumentError without one
      def cached
        raise ArgumentError, "this client has no cache (Anfs.client(cache: Anfs::SDK::Cache.new))" unless cache

        @cached ||= Cached.new(self)
      end

      # Forget what the cache holds: something changed that the client did not write
      def changed! = cache&.clear

      # Its cache from now on (an app that builds the client before its cache: the ui-kit's RPC)
      def cache=(cache)
        @cache = cache
        @cached = nil
      end

      # A method's result as call answers it, kept in the cache when the method is a read
      # (client.cached's calls); any other method as call
      def call_cached(method, params = {}, &)
        if method.is_a?(Request)
          params = method.params
          method = method.method
        end
        return call(method, params, &) if block_given? || !cache || SDK.grant_of(method, params) != "read"

        key = [method, params.to_h.transform_keys(&:to_s).compact].freeze
        cache.cached(key, stale_if: UNREACHED) { call(method, params) }
      end

      # A method's result as call_raw answers it (never typed), kept in the cache as call_cached
      # keeps a typed one, under its own key (the method, its params, :raw): the models' reads
      # through client.cached (anfs-model's Gateway: a store's documents, its schemas), which
      # were read afresh on every page (5vye2sapoc: dsm.document.list, 5 s each); any other method as
      # call_raw
      def call_raw_cached(method, params = {})
        return call_raw(method, params) if !cache || SDK.grant_of(method, params) != "read"

        key = [method, params.to_h.transform_keys(&:to_s).compact, :raw].freeze
        cache.cached(key, stale_if: UNREACHED) { call_raw(method, params) }
      end

      private

      # The block's value; a write's (a method of the write grant, or a read made one by its
      # x-anfs-write-if param) clears the cache, done or failed
      def after_write(method, params = {})
        yield
      ensure
        cache.clear if cache && SDK::GRANTS.key?(method) && SDK.grant_of(method, params) != "read"
      end
    end

    # A call whose result is never typed (Client includes it)
    module RawCalls
      # One method's result as anfs gave it (the JSON parsed), never typed: for a reader of the
      # fields a method's declared result lacks (anfs-model's rows of wim's view through
      # dsm.record.list, keel). The version check, its errors and a write's cache clearing as call's
      def call_raw(method, params = {})
        server_version if version_check?
        after_write(method, params) { send_request(method, params) }
      end
    end

    # A client of the toolkit API (`anfs rpc`, core AGENTS.md "The toolkit API"): JSON-RPC 2.0, a
    # request per line. The tools are its accessors (client.wim.item.list, client.pmm.image.list,
    # generated from the schema); #call reaches any method, a tool's the schema does not cover too.
    #
    # Where it goes, the first that is given:
    #   transport: any object that has the Transport interface (transport.rb): the client's
    #              own, e.g. a Transport::Fake in a test (require "anfs/sdk/fake")
    #   url:       tcp://host:port or unix:///path (the socket), with token: or token_file:;
    #              exec:[program] for a pipe
    #   exec:      a pipe to `anfs rpc --grant <grant>`: true (the installed anfs), a program, or
    #              the whole argv
    #   socket:    true: this machine's socket for grant (macOS: 127.0.0.1, the port and token file
    #              in $ANFS_STATE_HOME/rpc; Linux: the socket in $XDG_RUNTIME_DIR/anfs)
    #   ANFS_RPC_URL and ANFS_RPC_TOKEN in env (what pcm gives a container with toolkit:)
    #   else a pipe to the installed anfs, as exec: true
    # grant is read (the default) or write; through a token, the token decides.
    #
    # The version check: before its first call the client asks anfs.version.show (the API's version,
    # rpc.discover's info.version) and raises Incompatible unless it has the MAJOR.MINOR of
    # SCHEMA_VERSION, the schema the SDK was generated from (Compatibility). Once per client: a
    # response is kept (a client of an incompatible anfs raises on every call), a ConnectionError is
    # not (the next call asks again). A transport that responds to #version (Transport::Fake) is asked
    # that in place of a request. version_check: false, or ANFS_SDK_VERSION_CHECK=0 in env, skips
    # it, for development against an anfs of another line.
    #
    # The cache (cache: an Anfs::SDK::Cache, anfs-sbfx0): client.cached is this client whose reads
    # (a method of the read grant, GRANTS; not streaming) are kept in it, by method and params, and
    # served stale while read again (Cache); every write through the client (a method of the write
    # grant, streaming or not) clears it when it returns, as does client.changed!. A read again
    # that fails with the tool's error forgets the value; one that does not reach the API keeps it
    # served. Without cache: there is no client.cached; every call is read afresh.
    class Client # rubocop:disable Metrics/ClassLength -- the API's one client: its calls, cache, limit and version check
      include Tools::Accessors
      include CachedReads

      GRANTS = %w[read write].freeze
      TIMEOUT = 90

      attr_reader :transport, :grant, :timeout, :rpc_timeout, :cache

      def initialize(transport: nil, url: nil, token: nil, token_file: nil, exec: nil, socket: nil, # rubocop:disable Metrics/ParameterLists
                     grant: "read", timeout: TIMEOUT, rpc_timeout: nil, env: ENV, version_check: nil, cache: nil)
        @grant = grant.to_s
        raise ArgumentError, "grant is read or write, not #{grant}" unless GRANTS.include?(@grant)

        @env = env
        @timeout = timeout
        @rpc_timeout = rpc_timeout
        @transport = transport ? Transport.check(transport) : pick(url:, token:, token_file:, exec:, socket:)
        @ids = 0
        @lock = Mutex.new
        @tools = {}
        @version_check = version_check.nil? ? env["ANFS_SDK_VERSION_CHECK"].to_s != "0" : version_check
        @check_lock = Mutex.new
        @cache = cache
      end

      # Whether the client checks the server's version before its first call
      def version_check? = @version_check

      # The server's version (anfs.version.show's version), checked: raises Incompatible when this SDK
      # cannot talk to it. Asked once; what every call checks first
      def server_version
        @check_lock.synchronize { @checked ||= ask_version }
        raise @checked if @checked.is_a?(Incompatible)

        @checked
      end

      def url = transport.url

      # The same transport, another timeout (the seconds it waits; nil: none) or rpc_timeout (the
      # API's limit it asks of a call: Limit)
      def with(timeout: self.timeout, rpc_timeout: self.rpc_timeout) = dup.tap { it.reset(timeout, rpc_timeout) }

      # The Request a typed call makes, not sent (Anfs::SDK.request): request { it.wim.item.list(store:) },
      # or request("tool.group.verb", key: value); #call sends it
      def request(method = nil, params = {}, &) = SDK.request(method, params, &)

      # One method (by name, or a Request), its result: typed (Result) when the schema declares
      # it, whether the method is called by its typed stub or by name (RESULTS), else the JSON as
      # it is. With a block, a streaming call (params streaming: true): each line of the call, an Output,
      # as it comes, then the result ({"exit" => 0}); a streaming call has no timeout.
      # Raises a RemoteError by the response's error code (Refused, NeedsTerminal, CallFailed, ...), a
      # ConnectionError when the API cannot be reached or does not respond; Incompatible before the
      # first call when the anfs is not one this SDK was generated for (the version check, above).
      def call(method, params = {}, &)
        if method.is_a?(Request)
          params = method.params
          method = method.method
        end
        server_version if version_check?
        result = after_write(method, params) { send_request(method, params, &) }
        block_given? ? result : typed(method, result, params)
      end

      # Ends what the transport holds open: an exec: pipe's process, a socket's connection
      def close = transport.close

      protected

      def reset(timeout, rpc_timeout)
        @timeout = timeout
        @rpc_timeout = rpc_timeout
        @tools = {}
      end

      private

      # A result as its method's result class, when the schema declares one (RESULTS: a list's
      # is [class]); a list's page (limit, after or offset given) a Page of them, which reads the
      # next by the same call after its cursor
      def typed(method, value, params = {})
        result = RESULTS[method]
        return value unless result
        return result.from(value) unless result.is_a?(Array)
        return result.first.many(value) unless Page.page?(value)

        rest = params.to_h.transform_keys(&:to_s).except("offset", "after")
        Page.from(value, row: result.first) { |cursor| call(method, rest.merge("after" => cursor)) }
      end

      def send_request(method, params, &block)
        params = params.to_h.transform_keys(&:to_s)
        params["streaming"] = true if block
        wait = block ? nil : Limit.ask(method, params, timeout, rpc_timeout)
        id = next_id
        request = { jsonrpc: "2.0", id:, method:, params: }
        response = transport.request(request, timeout: wait) do |notification|
          output(notification, id, &block) if block
        end
        raise RemoteError.for(response["error"]) if response.key?("error")

        response["result"]
      end

      # The server's version, or the Incompatible to raise: the transport's own (#version), else
      # anfs.version.show's version (release, then anfs, from an anfs that has no version key)
      def ask_version
        version = if transport.respond_to?(:version) && transport.version
                    transport.version
                  else
                    result = send_request("anfs.version.show", {})
                    result.is_a?(Hash) ? result["version"] || result["release"] || result["anfs"] : nil
                  end
        Compatibility.compatible?(SCHEMA_VERSION, version) ? version.to_s : Incompatible.new(version)
      rescue MethodNotFound
        Incompatible.new(nil)
      end

      # A call.output JSON-RPC notification of this request's, as an Output
      def output(notification, id)
        return unless notification["method"] == "call.output" && notification.dig("params", "id") == id

        yield Output.from(notification["params"])
      end

      def tool(name, klass) = (@tools[name] ||= klass.new(self))

      def next_id = @lock.synchronize { @ids += 1 }

      def pick(url:, token:, token_file:, exec:, socket:)
        return from_url(url, token:, token_file:) if url
        return pipe(exec) if exec
        return Socket.local(grant:, env: @env) if socket

        env_url = @env["ANFS_RPC_URL"].to_s
        return from_url(env_url, token: @env["ANFS_RPC_TOKEN"], token_file: nil) unless env_url.empty?

        pipe(true)
      end

      def from_url(url, token:, token_file:)
        return pipe(url.delete_prefix("exec:").then { it.empty? || it }) if url.start_with?("exec:")

        Transport::Socket.new(url, token:, token_file:)
      end

      def pipe(exec)
        argv = case exec
               when Array then exec
               when String then [exec, "rpc", "--grant", grant]
               else [Socket.anfs(@env), "rpc", "--grant", grant]
               end
        Transport::Exec.new(argv)
      end
    end

    Client.include(RawCalls)

    # A client whose reads go through its cache (Client#cached): its tools as the client's, call and
    # call_raw (the models' Gateway's reads, each kept as it came)
    class Cached
      include Tools::Accessors

      attr_reader :client

      def initialize(client)
        @client = client
        @tools = {}
      end

      def call(method, params = {}, &) = client.call_cached(method, params, &)
      def call_raw(method, params = {}) = client.call_raw_cached(method, params)
      def request(...) = client.request(...)
      def cached = self
      def changed! = client.changed!
      def cache = client.cache
      def url = client.url
      def grant = client.grant

      private

      def tool(name, klass) = (@tools[name] ||= klass.new(self))
    end

    # Where this machine's socket is, and the installed anfs (core AGENTS.md "The socket")
    module Socket
      PORT = 47_100

      module_function

      def local(grant:, env: ENV)
        if RUBY_PLATFORM.include?("darwin")
          Transport::Socket.new("tcp://127.0.0.1:#{port(env)}",
                                token_file: File.join(state(env), "rpc", "token.#{grant}"))
        else
          runtime = env.fetch("XDG_RUNTIME_DIR") { "/run/user/#{Process.uid}" }
          socket = grant == "write" ? "rpc-write.sock" : "rpc.sock"
          Transport::Socket.new("unix://#{File.join(runtime, "anfs", socket)}")
        end
      end

      def state(env)
        return env["ANFS_STATE_HOME"] if env["ANFS_STATE_HOME"]

        File.join(env["XDG_STATE_HOME"] || File.join(Dir.home, ".local", "state"), "anfs")
      end

      def port(env)
        return env["ANFS_RPC_PORT"] unless env["ANFS_RPC_PORT"].to_s.empty?

        File.read(File.join(state(env), "rpc", "port")).strip
      rescue SystemCallError
        PORT
      end

      # The installed anfs: $ANFS_BIN_DIR/anfs (ANFS_BIN_DIR, the tools' directory), else ~/.local/bin's
      def anfs(env = ENV) = File.join(env.fetch("ANFS_BIN_DIR") { File.join(Dir.home, ".local", "bin") }, "anfs")
    end
  end
end
