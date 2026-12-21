# frozen_string_literal: true

require "json"
require "socket"
require "uri"

module Anfs
  # A client of the toolkit API (`anfs rpc` behind the listener): JSON-RPC 2.0, a line each way,
  # over tcp:// or unix://. One connection per request, as the listener starts one `anfs rpc` per
  # connection. The token line goes first when there is a token; without one (a unix socket) none
  # is sent.
  class RPC
    class Error < StandardError; end

    # JSON-RPC's error codes this client tells apart, and anfs's (core AGENTS.md, The toolkit API);
    # a run's own failure is its exit status
    REFUSED = -32_002
    NEEDS_TERMINAL = 77

    # An answer: the result, or the error ({"code", "message", "data"}); data holds a failed run's
    # exit and command (and needs: terminal)
    Reply = Data.define(:result, :error) do
      def ok? = error.nil?
      def message = error&.fetch("message", nil).to_s
      def code = error&.fetch("code", nil)
      def data = error&.fetch("data", nil) || {}
      def exit_code = ok? ? 0 : data["exit"]
      def command = data["command"]
      def needs_terminal? = data["needs"] == "terminal"
      def refused? = code == REFUSED
    end

    # The one switch between the two modes: nil when ANFS_RPC_URL is not set, and the tools are
    # then run from ANFS_BIN (on the host, while developing).
    def self.from_env(env = ENV)
      url = env["ANFS_RPC_URL"].to_s
      new(url, token: env["ANFS_RPC_TOKEN"]) unless url.empty?
    end

    # An action's --json object (core's log.sh: item, info, note, warning, summary, next; table.sh:
    # result) as the line the tool prints for a person
    def self.line(data)
      return data.to_s unless data.is_a?(Hash)
      return "  #{data.values_at("item", "status", "detail").compact.join("  ")}" if data.key?("item")

      prefixed = %w[next warning].find { data.key?(it) }
      return "#{prefixed}: #{data[prefixed]}" if prefixed

      text = data["summary"] || data["info"] || data["note"]
      text ? text.to_s : JSON.generate(data.fetch("result", data))
    end

    ID = 1

    attr_reader :url

    def initialize(url, token: nil, timeout: 90)
      @url = url
      @token = token.to_s.empty? ? nil : token
      @timeout = timeout
      @target = parse(url)
    end

    # One method and its Reply. With a block, a stream (params stream: true): each run.output line
    # is yielded, as text, until the response (a stream has no timeout): its "out" as it is, an
    # action's object ("data", units/cli/09) as the line the tool prints at a terminal.
    def call(method, params = {}, &)
      params = params.merge(stream: true) if block_given?
      connect do |io|
        send_lines(io, { jsonrpc: "2.0", id: ID, method:, params: })
        io.timeout = @timeout unless block_given?
        read_reply(io, &)
      end
    end

    private

    def parse(url)
      uri = URI(url)
      case uri.scheme
      when "tcp" then [:tcp, uri.host, uri.port]
      when "unix" then [:unix, uri.path]
      else raise ArgumentError, "ANFS_RPC_URL is tcp://host:port or unix:///path, not #{url}"
      end
    end

    def connect
      io = @target.first == :tcp ? Socket.tcp(*@target.drop(1), connect_timeout: 5) : UNIXSocket.new(@target.last)
      yield io
    rescue SystemCallError, IOError, SocketError => e
      raise Error, "the toolkit API at #{@url}: #{e.message}"
    ensure
      io&.close
    end

    def send_lines(io, request)
      io.write("#{JSON.generate(token: @token)}\n") if @token
      io.write("#{JSON.generate(request)}\n")
    end

    def read_reply(io)
      each_answer(io) do |answer|
        if answer["method"] == "run.output"
          output(answer["params"] || {}) { yield it } if block_given?
          next
        end
        next unless answer.key?("id")

        return Reply.new(result: answer["result"], error: answer["error"])
      end
      raise Error, "the toolkit API closed the connection without an answer"
    end

    def output(params)
      return unless params["id"] == ID

      yield params["out"] if params.key?("out")
      yield self.class.line(params["data"]) if params.key?("data")
    end

    def each_answer(io)
      io.each_line do |line|
        answer = JSON.parse(line)
        raise Error, "the toolkit API answered something that is not JSON-RPC" unless answer.is_a?(Hash)

        yield answer
      rescue JSON::ParserError
        raise Error, "the toolkit API answered something that is not JSON"
      end
    rescue IO::TimeoutError
      raise Error, "the toolkit API gave no answer after #{@timeout}s"
    end
  end
end
