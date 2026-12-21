# frozen_string_literal: true

require "json"
require_relative "../sdk"

module Anfs
  module SDK
    module Transport
      # The toolkit API in process, for tests: a transport (the interface in transport.rb) that
      # answers each request from a table or a block, by its method and params, and records what it
      # was asked. No socket, no process, no thread; the client over it is the real one (its typed
      # methods, its errors by code, Output).
      #
      #   require "anfs/sdk/fake"
      #   fake = Anfs::SDK::Transport::Fake.new("pmm.list" => [...], ["psm.show", { "skill" => "x" }] => {...})
      #   fake = Anfs::SDK::Transport::Fake.new { |method, params, stream| ... }
      #   anfs = Anfs.client(transport: fake)
      #   fake.asked   # => [Asked(method:, params:, stream:), ...], in order
      #   Fake.new(answers, version: "0.50.0")   the anfs it says it is, for the client's check
      #
      # params are as the wire carries them (string keys, through JSON), "stream" taken out (an
      # Asked's stream says it). In a table a [method, params] key answers those params; a method
      # alone answers it with none. Nothing answers: MethodNotFound.
      #
      # An answer is the method's result (as it is: not through JSON; the client types it as it does
      # the wire's, so a Hash with a result's fields is that result, and a result itself, say
      # Tools::Dsm::ListResult.from(id: "x"), is its Hash on the wire: a test says it either way), or
      # one of:
      #   Fake.error(message, code:, data: nil)     the API's error, by its code (Refused: -32_002)
      #   Fake.failed(message, exit:, command: nil) a run that exited N (code N; 77 needs a terminal)
      #   Fake.unreachable(message)                 the API not reached: ConnectionError
      #   Fake.stream(lines, error: nil)            a stream's lines (each a line of text, or an
      #                                             action's JSON object), then exit 0 or error (one
      #                                             of the three above)
      # For a stream, any other answer is its lines (Array(answer)), then exit 0.
      #
      # The client's version check (Client) asks the fake's #version, not a request: by default the
      # SDK's own SCHEMA_VERSION, so a client over a fake passes it and its asked has only the
      # test's calls. version: says another (an incompatible anfs: Incompatible on the first call);
      # version: nil makes the check a request, anfs.version, answered and recorded as any other.
      class Fake
        Asked = Data.define(:method, :params, :stream) do # rubocop:disable Lint/DataDefineOverride -- JSON-RPC's word
          def request = Request.new(method:, params:)
        end

        Error = Data.define(:message, :code, :data)
        Unreachable = Data.define(:message)
        Stream = Data.define(:lines, :error)

        def self.error(message, code:, data: nil) = Error.new(message:, code:, data:)

        def self.failed(message, exit:, command: nil)
          data = { "exit" => exit, "command" => command, "needs" => ("terminal" if exit == 77) }.compact
          Error.new(message:, code: exit, data:)
        end

        def self.unreachable(message) = Unreachable.new(message:)

        def self.stream(lines, error: nil) = Stream.new(lines: Array(lines), error:)

        # The anfs version the fake says it is, for the client's check; nil: the check asks
        # anfs.version
        attr_reader :version

        # answers: a table, or given as keywords (Fake.new("pmm.list" => [])), beside version:
        def initialize(answers = nil, **table, &block)
          @version = table.key?(:version) ? table.delete(:version) : SCHEMA_VERSION
          @answers = (answers || {}).merge(table)
          @block = block
          @asked = []
          @lock = Mutex.new
        end

        def url = "fake:"
        def close = nil

        # What it was asked, in order: each an Asked (#request: its Request)
        def asked = @lock.synchronize { @asked.dup }

        def request(request, timeout: nil, &) # rubocop:disable Lint/UnusedMethodArgument -- the interface's
          params = JSON.parse(JSON.generate(request[:params] || {}))
          stream = params.delete("stream") == true
          method = request[:method].to_s
          @lock.synchronize { @asked << Asked.new(method:, params:, stream:) }
          respond(request[:id], answer(method, params, stream), stream, &)
        end

        private

        def answer(method, params, stream)
          return @block.call(method, params, stream) if @block

          wire(@answers.fetch([method, params]) do
            next @answers.fetch(method) { nothing(method, params) } if params.empty?

            nothing(method, params)
          end)
        end

        # A result object (or a list of them) as the Hash the wire carries: string keys, nested
        # results as Hashes; any other answer as it is
        def wire(answer)
          return answer unless typed?(answer)

          JSON.parse(JSON.generate(Result.plain(answer)))
        end

        def typed?(answer)
          case answer
          when Result::Instance then true
          when Array then answer.any? { typed?(it) }
          when Hash then answer.each_value.any? { typed?(it) }
          else false
          end
        end

        def nothing(method, params)
          Error.new(message: "the fake has no answer for #{method} #{JSON.generate(params)}", code: -32_601, data: nil)
        end

        def respond(id, answer, stream)
          answer = Stream.new(lines: Array(answer), error: nil) if stream && !special?(answer)
          if answer.is_a?(Stream)
            answer.lines.each { yield output(id, it) } if stream
            return respond(id, answer.error || { "exit" => 0 }, false)
          end
          raise ConnectionError, answer.message if answer.is_a?(Unreachable)
          return error(id, answer) if answer.is_a?(Error)

          { "jsonrpc" => "2.0", "id" => id, "result" => answer }
        end

        def error(id, answer)
          { "jsonrpc" => "2.0", "id" => id,
            "error" => { "code" => answer.code, "message" => answer.message, "data" => answer.data }.compact }
        end

        def special?(answer) = [Stream, Error, Unreachable].any? { answer.is_a?(it) }

        def output(id, line)
          params = line.is_a?(Hash) ? { "id" => id, "data" => line } : { "id" => id, "out" => line.to_s }
          { "jsonrpc" => "2.0", "method" => "run.output", "params" => params }
        end
      end
    end
  end
end
