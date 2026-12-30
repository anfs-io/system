# frozen_string_literal: true

require "anfs/sdk"
require_relative "read_cache"

module Anfs
  # command is set for exit 77: what to run in a terminal instead. code: the toolkit API's error
  # code, when its response had one (Refused's: a write under the read grant).
  Result = Data.define(:rows, :error, :exit_code, :command, :code) do
    def initialize(command: nil, code: nil, **) = super

    def ok? = error.nil?

    def needs_terminal? = exit_code == NEEDS_TERMINAL

    def refused? = code == REFUSED

    # The toolkit API was not reached (no tool answered: a ConnectionError), not a tool's error
    def unreachable? = !ok? && code.nil? && exit_code.nil?
  end

  # A confirm or a sudo the toolkit API cannot respond to: the command has to be run by a person.
  NEEDS_TERMINAL = 77
  # The toolkit API's code for a write under the read grant (Anfs::SDK::Refused)
  REFUSED = -32_002

  # One method of the toolkit API and its params, as a typed call sends it (the SDK's): what a
  # plugin's read is kept under, and what a job runs; its words are what a job's page shows
  Request = SDK::Request

  # The ui's one way to the tools: the toolkit API through the Ruby SDK (anfs-io/sdk, vendored in
  # vendor/anfs-sdk: bin/vendor-sdk), in the container the socket pcm gives it (ANFS_RPC_URL,
  # ANFS_RPC_TOKEN), on the host anfsd's socket when it serves the API, else a pipe to the
  # installed `anfs rpc` (exec:). Every read, a job's
  # streaming call, About's version and the Restart go through it and come back as a Result: it never
  # raises, the SDK's errors are a Result's error, exit and command, so a panel can show them.
  #
  #   rpc.read { |anfs| anfs.psm.skill.show(skill: "stack/hi") }   a typed method (any shape)
  #   rpc.list { |anfs| anfs.pmm.image.list }                one whose result must be a list
  #   rpc.call("tool.group.verb", key: value)               any method by name (a stack tool's)
  #   rpc.request { |anfs| anfs.wim.item.update(id:, assignment:) }  the Request, not sent (a job's)
  #   rpc.call_streaming(request) { |line| ... }             a job's streaming call, each line as the tool prints it
  #   rpc.cached { |anfs| anfs.wsm.space.show(space: "anfs") } a read kept in the client's cache (the SDK's,
  #                                                          Anfs::SDK::Cache: a plugin's reads and a page's own);
  #                                                          a write through the client, or changed!, forgets them
  #   rpc.models                                             the client anfs-model's models read through: its cache
  class RPC
    # A read's response, within this (seconds); a streaming call has none
    TIMEOUT = 90

    # The SDK's client: the socket (ANFS_RPC_URL) in the container; on the host, under the write
    # grant as the person's own ui, this machine's socket when anfsd serves the API (its marker,
    # $ANFS_STATE_HOME/rpc/resident: anfsd's forward to dsmd and its reads kept by store version;
    # macOS 127.0.0.1:<rpc/port> with token.write, the SDK reading the token from its file), else
    # the installed anfs (ANFS_BIN_DIR's) through a pipe
    def self.client(env = ENV)
      return SDK::Client.new(env:, timeout: TIMEOUT) unless env["ANFS_RPC_URL"].to_s.empty?
      return SDK::Client.new(socket: true, grant: "write", env:, timeout: TIMEOUT) if resident?(env)

      SDK::Client.new(exec: true, grant: "write", env:, timeout: TIMEOUT)
    end

    # anfsd serves the toolkit API here (kernel AGENTS.md "Resident: anfsd serves it")
    def self.resident?(env = ENV) = File.exist?(File.join(SDK::Socket.state(env), "rpc", "resident"))

    # clock: its cache's (Anfs::ReadCache, the client's: one for every read through it, served stale
    # while it runs)
    def initialize(client: self.class.client, clock: Clock::REAL)
      @client = client
      @client.cache ||= ReadCache.new(clock:)
    end

    # The client the models read through (Anfs::Model.client): its reads through the cache
    def models = @client.cached

    # Through the toolkit API's socket (the ui in its container), not a pipe on the host
    def socket? = @client.transport.is_a?(SDK::Transport::Socket)

    # A method's result, any shape but a text result
    def read(method = nil, params = {}, &) = result_of(request(method, params, &), list: false)

    # A method's result as read does (a Request, or a typed call's block), kept in the client's
    # cache and served stale while read again (Anfs::SDK::Cache): a plugin's reads, the ui's own
    # pages' (Home's wsm show)
    def cached(method = nil, params = {}, &)
      request = method.is_a?(Request) ? method : request(method, params, &)
      result_of(request, list: false, via: @client.cached)
    end

    # Forget what the cache kept: a command run from the ui has changed something
    def changed! = @client.changed!

    # A method's result, which must be a list
    def list(method = nil, params = {}, &) = result_of(request(method, params, &), list: true)

    # Any method's result, as it is (a text result a string)
    def call(method, params = {}) = result_of(Request.of(method, params), list: nil)

    # The Request a typed call makes, not sent (the SDK's), or one by name; nil when the block made
    # none
    def self.request(method = nil, params = {}, &) = SDK.request(method, params, &)

    def request(...) = self.class.request(...)

    # A command that changes something, as a job calls it: a streaming call (yes: true, as a
    # person's -y), each line it prints, as it prints it (Output#line), as it comes. The Result's
    # exit_code is 0, or the failure's.
    def call_streaming(request)
      @client.call(request.method, request.params.merge("yes" => true)) { yield it.line }
      Result.new(rows: nil, error: nil, exit_code: 0)
    rescue SDK::Error => e
      failure(e)
    end

    private

    def result_of(request, list:, via: @client)
      rows = via.call(request.method, request.params)
      tool = request.method.split(".").first
      return failure("#{tool}: expected a JSON list", 0) if list && !rows.is_a?(Array)
      return failure("#{tool}: output was not JSON", 0) if list == false && rows.is_a?(String)

      Result.new(rows:, error: nil, exit_code: 0)
    rescue SDK::Error => e
      failure(e)
    end

    # A message and its exit, or the SDK's error: a RemoteError's code, exit and command (77's is
    # what a person runs), a ConnectionError's message alone
    def failure(error, exit_code = nil)
      return Result.new(rows: nil, error:, exit_code:) unless error.is_a?(Exception)

      remote = error.is_a?(SDK::RemoteError)
      Result.new(rows: nil, error: error.message, exit_code: (error.exit_code if remote),
                 command: (error.command if remote), code: (error.code if remote))
    end
  end
end
