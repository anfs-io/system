# frozen_string_literal: true

require_relative "../../vendor/anfs-sdk/lib/anfs/sdk"

module Anfs
  # command is set for exit 77: what to run in a terminal instead. code: the toolkit API's error
  # code, when it answered one (Refused's: a write under the read grant).
  Result = Data.define(:rows, :error, :exit_code, :command, :code) do
    def initialize(command: nil, code: nil, **) = super

    def ok? = error.nil?

    def needs_terminal? = exit_code == NEEDS_TERMINAL

    def refused? = code == REFUSED
  end

  # A confirm or a sudo the toolkit API cannot answer: the command has to be run by a person.
  NEEDS_TERMINAL = 77
  # The toolkit API's code for a write under the read grant (Anfs::SDK::Refused)
  REFUSED = -32_002

  # One method of the toolkit API and its params (string keys, nil ones left out), as a typed call
  # sends it: what a plugin's read is kept under, and what a job runs
  Request = Data.define(:method, :params) do # rubocop:disable Lint/DataDefineOverride -- JSON-RPC's word for it
    def self.of(method, params = {}) = new(method:, params: params.to_h.compact.transform_keys(&:to_s))

    # Its words, as a job's page shows it: dsm.state id=anfs-x state=done
    def words = [method, *params.map { |key, value| "#{key}=#{Array(value).join(",")}" }]
  end

  # The ui's one way to the tools: the toolkit API through the Ruby SDK (anfs-io/sdk, vendored in
  # vendor/anfs-sdk: bin/vendor-sdk), in the container the listener pcm gives it (ANFS_RPC_URL,
  # ANFS_RPC_TOKEN), on the host a pipe to the installed `anfs rpc` (exec:). Every read, a job's
  # run, About's version and the Restart go through it and come back as a Result: it never
  # raises, the SDK's errors are a Result's error, exit and command, so a panel can show them.
  #
  #   cli.read { |anfs| anfs.psm.show(skill: "stack/hi") }   a typed method (any shape)
  #   cli.list { |anfs| anfs.pmm.image.list }                one that must answer a list
  #   cli.call("tool.group.verb", key: value)               any method by name (a stack tool's)
  #   cli.request { |anfs| anfs.dsm.state(id:, state:) }     the Request, not sent (a job's)
  #   cli.stream(request) { |line| ... }                     a job's run, each line as the tool prints it
  class CLI
    # A read's answer, within this (seconds); a stream has none
    TIMEOUT = 90

    # The SDK's client: the listener (ANFS_RPC_URL) in the container; on the host the installed
    # anfs (ANFS_BIN's) through a pipe, under the write grant as the person's own ui
    def self.client(env = ENV)
      return SDK::Client.new(env:, timeout: TIMEOUT) unless env["ANFS_RPC_URL"].to_s.empty?

      SDK::Client.new(exec: true, grant: "write", env:, timeout: TIMEOUT)
    end

    def initialize(client: self.class.client)
      @client = client
    end

    # Through the toolkit API's listener (the ui in its container), not a pipe on the host
    def listener? = @client.transport.is_a?(SDK::Transport::Socket)

    # A method's result, any shape but a text answer
    def read(method = nil, params = {}, &) = answer(request(method, params, &), list: false)

    # A method's result, which must be a list
    def list(method = nil, params = {}, &) = answer(request(method, params, &), list: true)

    # Any method's result, as it is (a text answer a string)
    def call(method, params = {}) = answer(Request.of(method, params), list: nil)

    # The Request a typed call makes (the block, given a client that records instead of sending),
    # or one by name; nil when the block made none
    def self.request(method = nil, params = {})
      return Request.of(method, params) if method

      recorder = Recorder.new
      made = yield recorder
      made if made.is_a?(Request) && recorder.requests.include?(made)
    end

    def request(...) = self.class.request(...)

    # A command that changes something, as a job runs it (yes: true, as a person's -y): each line
    # it prints, as it prints it (Output#line), as it comes. The Result's exit_code is 0, or the
    # failure's.
    def stream(request)
      @client.call(request.method, request.params.merge("yes" => true)) { yield it.line }
      Result.new(rows: nil, error: nil, exit_code: 0)
    rescue SDK::Error => e
      failure(e)
    end

    private

    def answer(request, list:)
      rows = @client.call(request.method, request.params)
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

    # A client whose calls are recorded, not sent: a typed method (client.dsm.list(repo:)) answers
    # the Request it would send
    class Recorder
      include SDK::Tools::Accessors

      attr_reader :requests

      def initialize = @requests = []

      def call(method, params = {}) = Request.of(method, params).tap { @requests << it }

      private

      def tool(name, klass) = ((@tools ||= {})[name] ||= klass.new(self))
    end
  end
end
