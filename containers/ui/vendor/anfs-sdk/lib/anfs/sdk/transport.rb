# frozen_string_literal: true

require "json"
require "open3"
require "socket"
require "uri"

module Anfs
  module SDK
    # How a request reaches `anfs rpc`. A transport is any object with these three (Socket and Exec
    # here; Transport::Fake, require "anfs/sdk/fake", for tests; Client.new(transport:) for your own):
    #
    #   request(request, timeout:) { |notification| }   request: the JSON-RPC request, a Hash with
    #       symbol keys (:jsonrpc, :id, :method, :params; params string-keyed, "streaming" => true
    #       for a streaming call); timeout: seconds, nil for none. Yields each JSON-RPC notification
    #       (a Hash, as parsed from the wire: "method" => "call.output", "params" => {"id", "out" or "data"}) before the
    #       response, and returns the response (a Hash, string keys: "id" and "result" or "error").
    #       Raises ConnectionError (Timeout) when the API is not reached or does not respond.
    #   url      where it goes, for messages (Client#url)
    #   close    ends anything it holds open (Client#close)
    module Transport
      INTERFACE = %i[request url close].freeze

      # transport, when it has the interface; else ArgumentError naming what it lacks
      def self.check(transport)
        missing = INTERFACE.reject { transport.respond_to?(it) }
        return transport if missing.empty?

        raise ArgumentError,
              "a transport has #{INTERFACE.join(", ")}; #{transport.class} has no #{missing.join(", ")}"
      end

      # Reads JSON-RPC lines from io until the response to id
      module Reader
        private

        def read_response(io, id, timeout)
          io.timeout = timeout
          io.each_line do |line|
            message = parse(line)
            next yield(message) if !message.key?("id") && message.key?("method")
            return message if message["id"] == id || message["id"].nil?
          end
          nil
        rescue IO::TimeoutError
          raise Timeout, "the toolkit API at #{url} gave no response after #{timeout}s"
        end

        def parse(line)
          message = JSON.parse(line)
          unless message.is_a?(Hash)
            raise ConnectionError,
                  "the toolkit API at #{url} responded with something that is not JSON-RPC"
          end

          message
        rescue JSON::ParserError
          raise ConnectionError, "the toolkit API at #{url} responded with something that is not JSON"
        end

        def lines(token, request)
          token_line = token ? "#{JSON.generate(token:)}\n" : ""
          "#{token_line}#{JSON.generate(request)}\n"
        end
      end

      # The socket (core's, or any): tcp://host:port or unix:///path, one connection per request,
      # as the socket starts one `anfs rpc` per connection. The token line goes first when there
      # is a token (the socket's TCP mode); token_file is read at each request, so a new token
      # is picked up.
      class Socket
        include Reader

        attr_reader :url

        def initialize(url, token: nil, token_file: nil, connect_timeout: 5)
          @url = url
          @token = token.to_s.empty? ? nil : token
          @token_file = token_file
          @connect_timeout = connect_timeout
          uri = URI(url)
          @target = case uri.scheme
                    when "tcp" then [:tcp, uri.host, uri.port]
                    when "unix" then [:unix, uri.path]
                    else raise ArgumentError, "a socket is tcp://host:port or unix:///path, not #{url}"
                    end
        end

        def request(request, timeout:, &)
          io = connect
          io.write(lines(token, request))
          read_response(io, request[:id], timeout, &) ||
            raise(ConnectionError, "the toolkit API at #{url} closed the connection without a response")
        rescue SystemCallError, IOError, SocketError => e
          raise ConnectionError, "the toolkit API at #{url}: #{e.message}"
        ensure
          io&.close
        end

        def close; end

        private

        def connect
          return ::Socket.tcp(@target[1], @target[2], connect_timeout: @connect_timeout) if @target.first == :tcp

          UNIXSocket.new(@target.last)
        end

        def token
          return @token if @token || @token_file.nil?

          File.read(File.expand_path(@token_file)).strip
        rescue SystemCallError => e
          raise ConnectionError, "the toolkit API's token (#{@token_file}): #{e.message}"
        end
      end

      # A pipe to `anfs rpc --grant <grant>` (no socket: this machine itself, scripts, tests): one
      # process for the client's life, its requests one at a time. A timeout, or the process
      # ending, ends it; the next request starts another.
      class Exec
        include Reader

        STDERR_LINES = 20

        attr_reader :argv

        def initialize(argv, env: {})
          @argv = argv
          @env = env
          @lock = Mutex.new
        end

        def url = "exec:#{argv.join(" ")}"

        def request(request, timeout:, &)
          @lock.synchronize do
            start unless alive?
            @stdin.write(lines(nil, request))
            @stdin.flush
            read_response(@stdout, request[:id], timeout, &) || raise(ConnectionError, ended)
          rescue Timeout
            stop
            raise
          rescue SystemCallError, IOError => e
            stop
            raise ConnectionError, "#{url}: #{e.message}"
          end
        end

        def close = @lock.synchronize { stop }

        private

        def alive? = @wait&.alive?

        def start
          stop
          @stdin, @stdout, stderr, @wait = Open3.popen3(@env, *argv)
          @stderr = []
          @drain = Thread.new do
            stderr.each_line do |line|
              @stderr << line.chomp
              @stderr.shift while @stderr.size > STDERR_LINES
            end
          rescue IOError
            nil
          end
        end

        def ended
          status = @wait&.join(2)&.value
          @drain&.join(1)
          last = @stderr&.reject { it.strip.empty? }&.last
          stop
          "#{url} ended without a response#{" (exit #{status.exitstatus})" if status&.exitstatus}#{": #{last}" if last}"
        end

        def stop
          [@stdin, @stdout].each { it&.close unless it&.closed? }
          if @wait&.alive?
            Process.kill("TERM", @wait.pid)
            @wait.join(2) || Process.kill("KILL", @wait.pid)
          end
          @drain&.join(1)
          @stdin = @stdout = @wait = @drain = nil
        rescue Errno::ESRCH
          nil
        end
      end
    end
  end
end
