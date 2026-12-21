# frozen_string_literal: true

require_relative "../../vendor/anfs-sdk/lib/anfs/sdk/fake"

# The ui's one seam to the tools (Anfs::CLI) over the SDK's public fake of the toolkit API
# (Anfs::SDK::Transport::Fake): the real CLI and the real Ruby SDK client (its typed methods, its
# errors by code, Output#line), given an in-process transport in place of the listener or the pipe:
# no sockets, no threads, no process. It answers each request from a table or a block, by the
# method and its params (string keys, as the SDK sends them), and records what it was asked: calls
# (reads, the API's own methods) and streams (a job's runs, with "yes" => true), each
# [method, params], in order.
#
#   FakeTools.new("pmm.list" => [...], ["psm.show", { "skill" => "stack/hi" }] => {...})
#   FakeTools.new { |method, params| fixtures.fetch([method, params]) { ... } }
#
# An answer is the method's result (the tool's --json, parsed), a FakeTools.failure (a run that
# exited N, the API's error by code:, or with neither an API that cannot be reached), or for a
# stream its lines (each a line of text or an action's JSON object; FakeTools.ran(lines, exit:) for
# an exit other than 0). In a table, a method alone stands for it with no params; nothing answers:
# the API's MethodNotFound.
class FakeTools < Anfs::CLI
  Fake = Anfs::SDK::Transport::Fake

  # A failed run (exit 1, unless exit:), or the API's error (code:, exit: nil); neither: not reached
  def self.failure(error, exit: 1, command: nil, code: nil)
    return Fake.unreachable(error) if code.nil? && exit.nil?
    return Fake.failed(error, exit:, command:) unless code

    Fake.error(error, code:, data: { "exit" => exit, "command" => command }.compact)
  end

  # A stream's lines and how it ended: exit 0, or another (error: the API's message for it)
  def self.ran(lines, exit: 0, error: nil, command: nil, code: nil)
    Fake.stream(lines, error: (failure(error.to_s, exit:, command:, code:) unless exit&.zero?))
  end

  attr_reader :transport

  # listener: whether it is the toolkit API's listener (the ui in its container: the Restart is
  # offered), else a pipe on the host
  def initialize(answers = nil, listener: true, &block)
    @listener = listener
    @transport = block ? Fake.new { |method, params| block.call(method, params) } : Fake.new(answers)
    super(client: Anfs::SDK::Client.new(transport: @transport, grant: "write", timeout: 1))
  end

  def listener? = @listener

  # What it was asked: [method, params] each, by how
  def calls = asked_by(stream: false)
  def streams = asked_by(stream: true)
  alias reads calls

  private

  def asked_by(stream:) = @transport.asked.select { it.stream == stream }.map { [it.method, it.params] }
end
