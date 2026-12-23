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

      # The socket (core's, or any): tcp://host:port or unix:///path. One connection, kept: the
      # token line goes first on it (when there is a token: the socket's TCP mode; token_file is
      # read at each connection, so a new token is picked up), then every request, several in
      # flight at once from any thread (anfsd's server answers them concurrently, in the order
      # they finish; a per-connection `anfs rpc` one after another). A reader thread hands each
      # response to its request by id, and each call.output to the request it names. A connection
      # that ends (or answers something that is not JSON-RPC) fails what was in flight with a
      # ConnectionError, and the next request connects again; so does one idle for IDLE seconds
      # (a proxy between may have dropped it unsaid), and one opened before a fork.
      class Socket
        include Reader

        IDLE = 30

        attr_reader :url

        def initialize(url, token: nil, token_file: nil, connect_timeout: 5, idle: IDLE)
          @url = url
          @idle = idle
          @token = token.to_s.empty? ? nil : token
          @token_file = token_file
          @connect_timeout = connect_timeout
          uri = URI(url)
          @target = case uri.scheme
                    when "tcp" then [:tcp, uri.host, uri.port]
                    when "unix" then [:unix, uri.path]
                    else raise ArgumentError, "a socket is tcp://host:port or unix:///path, not #{url}"
                    end
          @lock = Mutex.new
          @conn = nil
        end

        def request(request, timeout:, &)
          id = request[:id]
          queue = Thread::Queue.new
          conn = @lock.synchronize do
            current = connection
            current.wait_for(id, queue)
            current
          end
          conn.send_line(JSON.generate(request))
          wait(conn, queue, timeout, &)
        rescue SystemCallError, IOError, SocketError => e
          drop(conn, e)
          raise ConnectionError, "the toolkit API at #{url}: #{e.message}"
        ensure
          conn&.done(id)
        end

        def close = @lock.synchronize { @conn&.close(nil) && (@conn = nil) }

        private

        def wait(conn, queue, timeout)
          deadline = timeout && (now + timeout)
          loop do
            left = deadline && [deadline - now, 0].max
            message = queue.pop(timeout: left)
            raise Timeout, "the toolkit API at #{url} gave no response after #{timeout}s" if message.nil?
            raise message if message.is_a?(Exception)
            next yield(message) if !message.key?("id") && message.key?("method")

            conn.touch
            return message
          end
        end

        def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        # The open connection, or a new one (under @lock)
        def connection
          return @conn if @conn&.usable?

          @conn&.close(nil)
          @conn = Connection.new(self, open, token, @idle)
        end

        def drop(conn, error)
          @lock.synchronize { @conn = nil if @conn.equal?(conn) }
          conn&.close(ConnectionError.new("the toolkit API at #{url}: #{error.message}"))
        end

        def open
          return ::Socket.tcp(@target[1], @target[2], connect_timeout: @connect_timeout) if @target.first == :tcp

          UNIXSocket.new(@target.last)
        end

        def token
          return @token if @token || @token_file.nil?

          File.read(File.expand_path(@token_file)).strip
        rescue SystemCallError => e
          raise ConnectionError, "the toolkit API's token (#{@token_file}): #{e.message}"
        end

        # One connection: its writes one line at a time, its reader thread, the requests waiting
        class Connection
          def initialize(socket, io, token, idle)
            @socket = socket
            @idle = idle
            @io = io
            @pid = Process.pid
            @pending = {}
            @pending_lock = Mutex.new
            @write = Mutex.new
            @closed = false
            touch
            send_line(JSON.generate(token:)) if token
            @reader = Thread.new { read }
            @reader.report_on_exception = false
          end

          def usable? = !@closed && @pid == Process.pid && now - @used < @idle

          def touch = (@used = now)

          def wait_for(id, queue) = @pending_lock.synchronize { @pending[id] = queue }

          def done(id) = @pending_lock.synchronize { @pending.delete(id) }

          def send_line(line)
            @write.synchronize do
              raise IOError, "closed" if @closed

              @io.write("#{line}\n")
            end
            touch
          end

          # Ends it; what is in flight gets error (nil: a ConnectionError saying it closed)
          def close(error)
            return true if @closed

            @closed = true
            @io.close unless @io.closed?
            @reader&.kill unless Thread.current == @reader
            fail_all(error || ConnectionError.new("the toolkit API at #{@socket.url} closed the connection"))
            true
          rescue IOError
            true
          end

          private

          def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

          def read
            @io.each_line { route(@socket.send(:parse, it)) }
            finish(ConnectionError.new("the toolkit API at #{@socket.url} closed the connection without a response"))
          rescue ConnectionError => e
            finish(e)
          rescue SystemCallError, IOError => e
            finish(ConnectionError.new("the toolkit API at #{@socket.url}: #{e.message}"))
          end

          # A response to its request; a call.output to the request it names; an error without an
          # id (unauthorized, the first line) to every request waiting
          def route(message)
            if !message.key?("id") && message.key?("method")
              waiting(message.dig("params", "id"))&.push(message)
            elsif message["id"].nil?
              everyone.each { it.push(message) }
            else
              waiting(message["id"])&.push(message)
            end
          end

          def waiting(id) = @pending_lock.synchronize { @pending[id] }

          def everyone = @pending_lock.synchronize { @pending.values }

          def finish(error)
            @closed = true
            @io.close unless @io.closed?
            fail_all(error)
          rescue IOError
            fail_all(error)
          end

          def fail_all(error) = everyone.each { it.push(error) }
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
