# frozen_string_literal: true

require "json"

# The fake of the ui's one seam to the tools (Anfs::CLI): in process, no sockets, no threads. It
# answers from a table or a block, keyed as the ui asks: a read or a list by its argv
# ([tool, *argv]), one of the API's methods by [method, params] (params with string keys), a job's
# run by its argv. It records what it was asked: reads, calls and streams, in order.
#
#   FakeTools.new(%w[psm show stack/hi] => {...})          the table (anything else: a failure)
#   FakeTools.new { |key| fixtures.fetch(key) { ... } }    the block
#
# An answer is the data the tool prints (--json, parsed), a FakeTools.failure (a run that exited N,
# a refusal: code), or for a stream its lines (FakeTools.ran(lines, exit:) for an exit other than 0).
class FakeTools
  Failure = Data.define(:error, :exit_code, :command, :code)
  Ran = Data.define(:lines, :failure)

  NOTHING = "the fake tools have no answer for"

  # A failed run (exit 1, unless exit:), or the API's error (code:, exit: nil)
  def self.failure(error, exit: 1, command: nil, code: nil) = Failure.new(error:, exit_code: exit, command:, code:)

  # A stream's lines and how it ended: exit 0, or another (error: what the lines do not say, nil when
  # they say it all, as a tool's own stderr does)
  def self.ran(lines, exit: 0, error: nil, command: nil, code: nil)
    Ran.new(lines:, failure: (failure(error, exit:, command:, code:) unless exit&.zero?))
  end

  attr_reader :asked

  # listener: whether it is the toolkit API's listener (the ui in its container: Restart, About's
  # anfs.version), else the host's tools
  def initialize(answers = nil, listener: true, &block)
    @answers = answers
    @block = block
    @listener = listener
    @asked = []
    @mutex = Mutex.new
  end

  def listener? = @listener

  # What it was asked, by how: :run, :read, :call, :stream ([how, key] in @asked)
  def reads = asked_by(:run, :read)
  def calls = asked_by(:call)
  def streams = asked_by(:stream)

  def run(*argv) = result(:run, argv, list: true)
  def read(*argv) = result(:read, argv, list: false)

  def call(method, params = {})
    return Anfs::Result.new(rows: nil, error: Anfs::CLI::NO_API, exit_code: nil) unless @listener

    result(:call, [method, JSON.parse(JSON.generate(params))], list: false)
  end

  def stream(argv)
    answer = answer(:stream, argv)
    return to_result(answer, argv) if answer.is_a?(Failure)

    ran = answer.is_a?(Ran) ? answer : Ran.new(lines: Array(answer), failure: nil)
    ran.lines.each { yield "#{it}\n" }
    failed = ran.failure
    Anfs::Result.new(rows: nil, error: failed&.error, exit_code: failed ? failed.exit_code : 0,
                     command: failed&.command, code: failed&.code)
  end

  private

  def asked_by(*hows) = @mutex.synchronize { @asked.select { hows.include?(it.first) }.map(&:last) }

  def answer(how, key)
    @mutex.synchronize { @asked << [how, key] }
    return @block.call(key) if @block

    @answers.fetch(key) { failure("#{NOTHING} #{key.inspect}") }
  end

  def failure(...) = self.class.failure(...)

  def result(how, key, list:)
    to_result(answer(how, key), key, list:)
  end

  def to_result(answer, key, list: false)
    case answer
    when Anfs::Result then answer
    when Failure
      Anfs::Result.new(rows: nil, error: answer.error.to_s.empty? ? "exit #{answer.exit_code}" : answer.error,
                       exit_code: answer.exit_code, command: answer.command, code: answer.code)
    else
      return to_result(failure("#{key.first}: expected a JSON list", exit: 0), key) if list && !answer.is_a?(Array)

      Anfs::Result.new(rows: answer, error: nil, exit_code: 0)
    end
  end
end
