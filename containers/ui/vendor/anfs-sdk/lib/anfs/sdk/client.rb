# frozen_string_literal: true

module Anfs
  module SDK
    # A client of the toolkit API (`anfs rpc`, core AGENTS.md "The toolkit API"): JSON-RPC 2.0, a
    # request per line. The tools are its accessors (client.dsm.list, client.pmm.image.list,
    # generated from the schema); #call reaches any method, a tool's the schema does not cover too.
    #
    # Where it goes, the first that is given:
    #   transport: any object that answers the Transport interface (transport.rb): the client's
    #              own, e.g. a Transport::Fake in a test (require "anfs/sdk/fake")
    #   url:       tcp://host:port or unix:///path (the listener), with token: or token_file:;
    #              exec:[program] for a pipe
    #   exec:      a pipe to `anfs rpc --grant <grant>`: true (the installed anfs), a program, or
    #              the whole argv
    #   listener:  true: this host's listener for grant (macOS: 127.0.0.1, the port and token file
    #              in $ANFS_STATE_HOME/rpc; Linux: the socket in $XDG_RUNTIME_DIR/anfs)
    #   ANFS_RPC_URL and ANFS_RPC_TOKEN in env (what pcm gives a container with toolkit:)
    #   else a pipe to the installed anfs, as exec: true
    # grant is read (the default) or write; through a token, the token decides.
    class Client
      include Tools::Accessors

      GRANTS = %w[read write].freeze
      TIMEOUT = 90

      attr_reader :transport, :grant, :timeout

      def initialize(transport: nil, url: nil, token: nil, token_file: nil, exec: nil, listener: nil, # rubocop:disable Metrics/ParameterLists
                     grant: "read", timeout: TIMEOUT, env: ENV)
        @grant = grant.to_s
        raise ArgumentError, "grant is read or write, not #{grant}" unless GRANTS.include?(@grant)

        @env = env
        @timeout = timeout
        @transport = transport ? Transport.check(transport) : pick(url:, token:, token_file:, exec:, listener:)
        @ids = 0
        @lock = Mutex.new
        @tools = {}
      end

      def url = transport.url

      # The same transport, another timeout (seconds; nil: none)
      def with(timeout:) = dup.tap { it.reset(timeout) }

      # The Request a typed call makes, not sent (Anfs::SDK.request): request { it.dsm.list(repo:) },
      # or request("tool.group.verb", key: value); #call sends it
      def request(method = nil, params = {}, &) = SDK.request(method, params, &)

      # One method (by name, or a Request), its result. With a block, a stream (params stream: true): each line of the
      # run, an Output, as it comes, then the result ({"exit" => 0}); a stream has no timeout.
      # Raises a RemoteError by the answer's code (Refused, NeedsTerminal, RunFailed, ...), a
      # ConnectionError when the API cannot be reached or does not answer.
      def call(method, params = {}, &block)
        if method.is_a?(Request)
          params = method.params
          method = method.method
        end
        params = params.to_h.transform_keys(&:to_s)
        params["stream"] = true if block
        id = next_id
        answer = transport.request({ jsonrpc: "2.0", id:, method:, params: }, timeout: block ? nil : timeout) do |note|
          output(note, id, &block) if block
        end
        raise RemoteError.for(answer["error"]) if answer.key?("error")

        answer["result"]
      end

      # Ends an exec: pipe's process (a socket has nothing open between requests)
      def close = transport.close

      protected

      def reset(timeout)
        @timeout = timeout
        @tools = {}
      end

      private

      # A run.output of this request's, as an Output
      def output(note, id)
        yield Output.from(note["params"]) if note["method"] == "run.output" && note.dig("params", "id") == id
      end

      def tool(name, klass) = (@tools[name] ||= klass.new(self))

      def next_id = @lock.synchronize { @ids += 1 }

      def pick(url:, token:, token_file:, exec:, listener:)
        return from_url(url, token:, token_file:) if url
        return pipe(exec) if exec
        return Listener.transport(grant:, env: @env) if listener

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
               else [Listener.anfs(@env), "rpc", "--grant", grant]
               end
        Transport::Exec.new(argv)
      end
    end

    # Where this host's listener is, and the installed anfs (core AGENTS.md "The listener")
    module Listener
      PORT = 47_100

      module_function

      def transport(grant:, env: ENV)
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
