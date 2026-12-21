# frozen_string_literal: true

require "json"

# The ui's one seam to the tools (Anfs::CLI) over a fake of the toolkit API: the real CLI and the
# real Ruby SDK (its typed methods, its errors by code, Output#line), with an in-process transport
# in place of the listener or the pipe: no sockets, no threads, no process. It answers each request
# from a table or a block, by the method and its params (string keys, as the SDK sends them), and
# records what it was asked: calls (reads, the API's own methods) and streams (a job's runs, with
# "yes" => true), each [method, params], in order.
#
#   FakeTools.new("pmm.list" => [...], ["psm.show", { "skill" => "stack/hi" }] => {...})
#   FakeTools.new { |method, params| fixtures.fetch([method, params]) { ... } }
#
# An answer is the method's result (the tool's --json, parsed), a FakeTools.failure (a run that
# exited N, the API's error by code:, or with neither an API that cannot be reached), or for a
# stream its lines (each a line of text or an action's JSON object; FakeTools.ran(lines, exit:) for
# an exit other than 0). In a table, a method alone stands for it with no params.
class FakeTools < Anfs::CLI
  Failure = Data.define(:error, :exit_code, :command, :code)
  Ran = Data.define(:lines, :failure)

  NOTHING = "the fake tools have no answer for"

  # A failed run (exit 1, unless exit:), or the API's error (code:, exit: nil); neither: not reached
  def self.failure(error, exit: 1, command: nil, code: nil) = Failure.new(error:, exit_code: exit, command:, code:)

  # A stream's lines and how it ended: exit 0, or another (error: the API's message for it)
  def self.ran(lines, exit: 0, error: nil, command: nil, code: nil)
    Ran.new(lines:, failure: (failure(error.to_s, exit:, command:, code:) unless exit&.zero?))
  end

  # The SDK's client on a transport of the test's: everything else is the SDK's own
  class Client < Anfs::SDK::Client
    def initialize(transport)
      @fake = transport
      super(url: "tcp://fake-tools:1", grant: "write", timeout: 1)
    end

    private

    def pick(**) = @fake
  end

  # The toolkit API's side, in process: a request in, its notifications yielded, its response out
  class Transport
    def initialize(tools) = @tools = tools
    def url = "fake-tools"
    def close = nil

    def request(request, **, &)
      params = JSON.parse(JSON.generate(request[:params])) # as the wire carries them
      stream = params.delete("stream")
      answer = @tools.send(:fake_answer, stream ? :stream : :call, request[:method], params)
      respond(request[:id], answer, stream, &)
    end

    private

    def respond(id, answer, stream, &)
      answer = Ran.new(lines: Array(answer), failure: nil) if stream && !answer.is_a?(Failure) && !answer.is_a?(Ran)
      return error(id, answer) if answer.is_a?(Failure)
      return { "jsonrpc" => "2.0", "id" => id, "result" => answer } unless answer.is_a?(Ran)

      answer.lines.each { yield output(id, it) }
      answer.failure ? error(id, answer.failure) : { "jsonrpc" => "2.0", "id" => id, "result" => { "exit" => 0 } }
    end

    def output(id, line)
      params = line.is_a?(Hash) ? { "id" => id, "data" => line } : { "id" => id, "out" => line.to_s }
      { "jsonrpc" => "2.0", "method" => "run.output", "params" => params }
    end

    # A run's exit N is error N (data: exit, command, needs: terminal for 77); the API's own error
    # its code; with neither, the API was not reached
    def error(id, failure)
      raise Anfs::SDK::ConnectionError, failure.error if failure.code.nil? && failure.exit_code.nil?

      exit_code = failure.exit_code
      data = { "exit" => exit_code, "command" => failure.command, "needs" => ("terminal" if exit_code == 77) }.compact
      { "jsonrpc" => "2.0", "id" => id,
        "error" => { "code" => failure.code || exit_code, "message" => failure.error, "data" => data } }
    end
  end

  attr_reader :asked

  # listener: whether it is the toolkit API's listener (the ui in its container: the Restart is
  # offered), else a pipe on the host
  def initialize(answers = nil, listener: true, &block)
    @answers = answers
    @block = block
    @listener = listener
    @asked = []
    @mutex = Mutex.new
    super(client: Client.new(Transport.new(self)))
  end

  def listener? = @listener

  # What it was asked: [method, params] each, by how
  def calls = asked_by(:call)
  def streams = asked_by(:stream)
  alias reads calls

  private

  def asked_by(how) = @mutex.synchronize { @asked.select { it.first == how }.map(&:last) }

  def fake_answer(how, method, params)
    @mutex.synchronize { @asked << [how, [method, params]] }
    return @block.call(method, params) if @block

    @answers.fetch([method, params]) do
      params.empty? ? @answers.fetch(method) { nothing(method, params) } : nothing(method, params)
    end
  end

  def nothing(method, params) = self.class.failure("#{NOTHING} #{method} #{JSON.generate(params)}")
end
