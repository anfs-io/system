# frozen_string_literal: true

require "json"
require_relative "../sdk"

module Anfs
  module SDK
    module Transport
      # The toolkit API in process, for tests: a transport (the interface in transport.rb) that
      # responds to each request from a table or a block, by its method and params, and records what it
      # was asked. No socket, no process, no thread; the client over it is the real one (its typed
      # methods, its errors by code, Output).
      #
      #   require "anfs/sdk/fake"
      #   fake = Anfs::SDK::Transport::Fake.new("pmm.machine.list" => [...], ["psm.skill.show", { "skill" => "x" }] => {...})
      #   fake = Anfs::SDK::Transport::Fake.new { |method, params, streaming| ... }
      #   anfs = Anfs.client(transport: fake)
      #   fake.asked   # => [Asked(method:, params:, streaming:), ...], in order
      #   Fake.new(results, version: "0.50.0")   the anfs it says it is, for the client's check
      #
      # params are as the wire carries them (string keys, through JSON), "streaming" taken out (an
      # Asked's streaming says it). In a table a [method, params] key is the result for those params;
      # a method alone is its result with none. No result: MethodNotFound.
      #
      # A result is the method's (as it is: not through JSON; the client types it as it does
      # the wire's, so a Hash with a result's fields is that result, and a result itself, say
      # Tools::Wim::Item::ListResult.from(id: "x"), is its Hash on the wire: a test says it either way), or
      # one of:
      #   Fake.error(message, code:, data: nil)     the API's error, by its code (Refused: -32_002)
      #   Fake.failed(message, exit:, command: nil) a call whose tool exited N (code N; 77: a terminal)
      #   Fake.field_error(message, field:, code:, exit: 64)
      #                                             a value refused, by its field (core's
      #                                             cli_field_err, as the API lifts it: the message
      #                                             its error, data's field and code)
      #   Fake.unreachable(message)                 the API not reached: ConnectionError
      #   Fake.streaming(lines, error: nil)         a streaming call's lines (each a line of text, or an
      #                                             action's JSON object), then exit 0 or error (one
      #                                             of the three above)
      # For a streaming call, any other result is its lines (Array(result)), then exit 0.
      #
      # The client's version check (Client) asks the fake's #version, not a request: by default the
      # SDK's own SCHEMA_VERSION, so a client over a fake passes it and its asked has only the
      # test's calls. version: says another (an incompatible anfs: Incompatible on the first call);
      # version: nil makes the check a request, anfs.version.show, responded to and recorded as any
      # other.
      class Fake
        Asked = Data.define(:method, :params, :streaming) do # rubocop:disable Lint/DataDefineOverride -- JSON-RPC's word
          def request = Request.new(method:, params:)
        end

        Error = Data.define(:message, :code, :data)
        Unreachable = Data.define(:message)
        Streaming = Data.define(:lines, :error)

        def self.error(message, code:, data: nil) = Error.new(message:, code:, data:)

        def self.failed(message, exit:, command: nil)
          data = { "exit" => exit, "command" => command, "needs" => ("terminal" if exit == 77) }.compact
          Error.new(message:, code: exit, data:)
        end

        def self.field_error(message, field:, code:, exit: 64, command: nil)
          line = JSON.generate("error" => message, "field" => field.to_s, "code" => code.to_s)
          data = { "exit" => exit, "command" => command, "stderr" => line, "field" => field.to_s, "code" => code.to_s }
          Error.new(message:, code: exit, data: data.compact)
        end

        def self.unreachable(message) = Unreachable.new(message:)

        def self.streaming(lines, error: nil) = Streaming.new(lines: Array(lines), error:)

        # The anfs version the fake says it is, for the client's check; nil: the check asks
        # anfs.version.show
        attr_reader :version

        # results: a table, or given as keywords (Fake.new("pmm.machine.list" => [])), beside version:
        def initialize(results = nil, **table, &block)
          @version = table.key?(:version) ? table.delete(:version) : SCHEMA_VERSION
          @results = (results || {}).merge(table)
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
          streaming = params.delete("streaming") == true
          method = request[:method].to_s
          @lock.synchronize { @asked << Asked.new(method:, params:, streaming:) }
          respond(request[:id], result_for(method, params, streaming), streaming, &)
        end

        private

        def result_for(method, params, streaming)
          return @block.call(method, params, streaming) if @block

          wire(@results.fetch([method, params]) do
            next @results.fetch(method) { nothing(method, params) } if params.empty?

            nothing(method, params)
          end)
        end

        # A result object (or a list of them) as the Hash the wire carries: string keys, nested
        # results as Hashes; any other result as it is
        def wire(result)
          return result unless typed?(result)

          JSON.parse(JSON.generate(Result.plain(result)))
        end

        def typed?(result)
          case result
          when Result::Instance then true
          when Array then result.any? { typed?(it) }
          when Hash then result.each_value.any? { typed?(it) }
          else false
          end
        end

        def nothing(method, params)
          Error.new(message: "the fake has no result for #{method} #{JSON.generate(params)}", code: -32_601, data: nil)
        end

        def respond(id, result, streaming)
          result = Streaming.new(lines: Array(result), error: nil) if streaming && !special?(result)
          if result.is_a?(Streaming)
            result.lines.each { yield output(id, it) } if streaming
            return respond(id, result.error || { "exit" => 0 }, false)
          end
          raise ConnectionError, result.message if result.is_a?(Unreachable)
          return error(id, result) if result.is_a?(Error)

          { "jsonrpc" => "2.0", "id" => id, "result" => result }
        end

        def error(id, failure)
          { "jsonrpc" => "2.0", "id" => id,
            "error" => { "code" => failure.code, "message" => failure.message, "data" => failure.data }.compact }
        end

        def special?(result) = [Streaming, Error, Unreachable].any? { result.is_a?(it) }

        def output(id, line)
          params = line.is_a?(Hash) ? { "id" => id, "data" => line } : { "id" => id, "out" => line.to_s }
          { "jsonrpc" => "2.0", "method" => "call.output", "params" => params }
        end
      end
    end
  end
end
