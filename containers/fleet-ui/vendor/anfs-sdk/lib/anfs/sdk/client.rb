# frozen_string_literal: true

module Anfs
  module SDK
    # A client of the toolkit API (`anfs rpc`, core AGENTS.md "The toolkit API"): JSON-RPC 2.0, a
    # request per line. The tools are its accessors (client.dsm.item.list, client.pmm.image.list,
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
    # The version check: before its first call the client asks anfs.version (the API's version,
    # rpc.discover's info.version) and raises Incompatible unless it has the MAJOR.MINOR of
    # SCHEMA_VERSION, the schema the SDK was generated from (Compatibility). Once per client: a
    # response is kept (a client of an incompatible anfs raises on every call), a ConnectionError is
    # not (the next call asks again). A transport that responds to #version (Transport::Fake) is asked
    # that in place of a request. version_check: false, or ANFS_SDK_VERSION_CHECK=0 in env, skips
    # it, for development against an anfs of another line.
    class Client
      include Tools::Accessors

      GRANTS = %w[read write].freeze
      TIMEOUT = 90

      attr_reader :transport, :grant, :timeout

      def initialize(transport: nil, url: nil, token: nil, token_file: nil, exec: nil, socket: nil, # rubocop:disable Metrics/ParameterLists
                     grant: "read", timeout: TIMEOUT, env: ENV, version_check: nil)
        @grant = grant.to_s
        raise ArgumentError, "grant is read or write, not #{grant}" unless GRANTS.include?(@grant)

        @env = env
        @timeout = timeout
        @transport = transport ? Transport.check(transport) : pick(url:, token:, token_file:, exec:, socket:)
        @ids = 0
        @lock = Mutex.new
        @tools = {}
        @version_check = version_check.nil? ? env["ANFS_SDK_VERSION_CHECK"].to_s != "0" : version_check
        @checked = nil
        @check_lock = Mutex.new
      end

      # Whether the client checks the server's version before its first call
      def version_check? = @version_check

      # The server's version (anfs.version's version), checked: raises Incompatible when this SDK
      # cannot talk to it. Asked once; what every call checks first
      def server_version
        @check_lock.synchronize { @checked ||= ask_version }
        raise @checked if @checked.is_a?(Incompatible)

        @checked
      end

      def url = transport.url

      # The same transport, another timeout (seconds; nil: none)
      def with(timeout:) = dup.tap { it.reset(timeout) }

      # The Request a typed call makes, not sent (Anfs::SDK.request): request { it.dsm.item.list(repo:) },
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
        result = send_request(method, params, &)
        block_given? ? result : typed(method, result, params)
      end

      # Ends what the transport holds open: an exec: pipe's process, a socket's connection
      def close = transport.close

      protected

      def reset(timeout)
        @timeout = timeout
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
        id = next_id
        request = { jsonrpc: "2.0", id:, method:, params: }
        response = transport.request(request, timeout: block ? nil : timeout) do |notification|
          output(notification, id, &block) if block
        end
        raise RemoteError.for(response["error"]) if response.key?("error")

        response["result"]
      end

      # The server's version, or the Incompatible to raise: the transport's own (#version), else
      # anfs.version's version (release, then anfs, from an anfs that has no version key)
      def ask_version
        version = if transport.respond_to?(:version) && transport.version
                    transport.version
                  else
                    result = send_request("anfs.version", {})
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

      # The installed anfs: $ANFS_BIN/anfs (ANFS_BIN, the tools' directory), else ~/.local/bin's
      def anfs(env = ENV) = File.join(env.fetch("ANFS_BIN") { File.join(Dir.home, ".local", "bin") }, "anfs")
    end
  end
end
