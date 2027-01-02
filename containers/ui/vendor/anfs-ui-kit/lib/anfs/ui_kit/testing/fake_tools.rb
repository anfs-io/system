# frozen_string_literal: true

require "anfs/sdk/fake"

# The ui's one seam to the tools (Anfs::RPC) over the SDK's public fake of the toolkit API
# (Anfs::SDK::Transport::Fake): the real RPC and the real Ruby SDK client (its typed methods, its
# errors by code, Output#line), given an in-process transport in place of the socket or the pipe:
# no sockets, no threads, no process. It responds to each request from a table or a block, by the
# method and its params (string keys, as the SDK sends them), and records what it was asked: calls
# (reads, the API's own methods) and streaming calls (a job's, with "yes" => true), each
# [method, params], in order.
#
#   FakeTools.new("pmm.machine.list" => [...], ["psm.skill.show", { "skill" => "anfs/hi" }] => {...})
#   FakeTools.new { |method, params| fixtures.fetch([method, params]) { ... } }
#
# A result is the method's (the tool's --json, parsed), a FakeTools.failure (a call whose tool
# exited N, the API's error by code:, or with neither an API that cannot be reached), or for a
# streaming call its lines (each a line of text or an action's JSON object; FakeTools.ran(lines, exit:) for
# an exit other than 0). In a table, a method alone stands for it with no params; no result:
# the API's MethodNotFound.
class FakeTools < Anfs::RPC
  Fake = Anfs::SDK::Transport::Fake

  # A failed run (exit 1, unless exit:), or the API's error (code:, exit: nil); neither: not reached
  def self.failure(error, exit: 1, command: nil, code: nil)
    return Fake.unreachable(error) if code.nil? && exit.nil?
    return Fake.failed(error, exit:, command:) unless code

    Fake.error(error, code:, data: { "exit" => exit, "command" => command }.compact)
  end

  # A streaming call's lines and how it ended: exit 0, or another (error: the API's message for it)
  def self.ran(lines, exit: 0, error: nil, command: nil, code: nil)
    Fake.streaming(lines, error: (failure(error.to_s, exit:, command:, code:) unless exit&.zero?))
  end

  # What `anfs kind list --json` answers (the kinds register: core's, then the installed
  # packages'), as on a machine with hrm, vrm, dvm, agm, pim, dsm and wim (a few of their state
  # kinds)
  CATALOG_KINDS = [
    *[%w[packages package ppm package.yml installed], %w[containers container pcm compose.yml installed],
      %w[machines machine pmm machine.yml installed], %w[images image pmm image.yml installed],
      %w[skills skill psm SKILL.md installed], %w[spaces space wsm space.yml installed nested],
      %w[stacks stack stm stack.yml], %w[isos iso iso isos.yml entries]].map do |kind, noun, tool, manifest, *flags|
      { "kind" => kind, "type" => "resource", "noun" => noun, "tool" => tool, "manifest" => manifest,
        "package" => "core", "flags" => flags }
    end,
    *[%w[people person hrm person.yml], %w[routines routine agm routine.yml], %w[releases release vrm release.yml],
      %w[devices device dvm device.yml], %w[agents agent agm agent.yml], %w[blueprints blueprint pim blueprint.yml],
      %w[targets target pim target.yml]].map do |kind, noun, tool, manifest|
      { "kind" => kind, "type" => "resource", "noun" => noun, "tool" => tool, "manifest" => manifest,
        "package" => tool, "flags" => [] }
    end,
    *[%w[items item wim], %w[units unit wim], %w[docs document dsm], %w[register notice dsm],
      %w[questions question dsm]].map do |kind, noun, tool|
      { "kind" => kind, "type" => "record", "noun" => noun, "tool" => tool, "manifest" => nil, "package" => tool,
        "flags" => [] }
    end,
    # state kinds with a page of their own (agm's: Admin's /harnesses/<name>, /jobs/<name>)
    *[%w[harnesses harness agm], %w[jobs job agm]].map do |kind, noun, tool|
      { "kind" => kind, "type" => "state", "noun" => noun, "tool" => tool, "manifest" => nil, "package" => tool,
        "flags" => [] }
    end
  ].freeze

  attr_reader :transport

  # socket: whether it is the toolkit API's socket (the ui in its container: the Restart is
  # offered), else a pipe on the host; clock: its client's cache's (a test's, to move its reads'
  # ages: Anfs::SDK::Cache)
  def initialize(results = nil, socket: true, clock: Anfs::Clock::REAL, &block)
    @socket = socket
    @transport = block ? Fake.new { |method, params| block.call(method, params) } : Fake.new(results)
    super(client: Anfs::SDK::Client.new(transport: @transport, grant: "write", timeout: 1), clock:)
  end

  def socket? = @socket

  # What it was asked: [method, params] each, by how
  def calls = asked_by(streaming: false)
  def streaming_calls = asked_by(streaming: true)
  alias reads calls

  private

  def asked_by(streaming:) = @transport.asked.select { it.streaming == streaming }.map { [it.method, it.params] }
end
