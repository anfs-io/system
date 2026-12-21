# frozen_string_literal: true

require "json"
require "open3"

module Anfs
  # command is set for exit 77: what to run in a terminal instead. code: the toolkit API's error
  # code, when it answered one (Anfs::RPC::REFUSED: a write under the read grant).
  Result = Data.define(:rows, :error, :exit_code, :command, :code) do
    def initialize(command: nil, code: nil, **) = super

    def ok? = error.nil?

    def needs_terminal? = exit_code == NEEDS_TERMINAL

    def refused? = code == RPC::REFUSED
  end

  # A confirm or a sudo the toolkit API cannot answer: the command has to be run by a person.
  NEEDS_TERMINAL = 77

  # The ui's one way to the tools: every read, a job's run, About's version and the Restart go
  # through it, and come back as a Result. Through the toolkit API when there is one
  # (ANFS_RPC_URL), else from ANFS_BIN. Never raises: the tools report failure as text on stderr
  # plus an exit code, and a panel has to be able to show that.
  class CLI
    # The tools append every invocation to a shared log; a dashboard's reads
    # are not worth a line in it.
    ENV_OVERRIDES = { "ANFS_LOG" => "off" }.freeze

    # Neither the toolkit API (ANFS_RPC_URL) nor the tools themselves (ANFS_BIN).
    UNAVAILABLE = "the tools are not reachable from here (no ANFS_RPC_URL, and not in ANFS_BIN)"
    # What the API's own methods (anfs.version, anfs.detach) answer without it
    NO_API = "no toolkit API here (no ANFS_RPC_URL)"

    class Timeout < StandardError; end

    def initialize(bin_dir: ENV.fetch("ANFS_BIN", File.expand_path("~/.local/bin")), timeout: 30,
                   rpc: RPC.from_env)
      @bin_dir = bin_dir
      @timeout = timeout
      @rpc = rpc
    end

    # Through the toolkit API's listener (the ui in its container), not the tools themselves
    def listener? = !@rpc.nil?

    # A list: rows is an array, anything else is a failure
    def run(tool, *) = @rpc ? remote(tool, *, list: true) : local(tool, *, list: true)

    # A tool's --json of any shape (a detail view, a plugin's read): rows is the value as parsed
    def read(tool, *) = @rpc ? remote(tool, *, list: false) : local(tool, *, list: false)

    # One of the toolkit API's own methods (anfs.version, anfs.detach, anfs.detached): rows is its
    # result. Only through the API.
    def call(method, params = {})
      return failure(NO_API, nil) unless @rpc

      reply = @rpc.call(method, params)
      reply.ok? ? Result.new(rows: reply.result, error: nil, exit_code: 0) : failure(reply)
    rescue RPC::Error => e
      failure(e.message, nil)
    end

    # A command that changes something, as a job runs it: each line it prints is yielded as it
    # comes. The Result's exit_code is its exit status (nil: it never ran); its error is what the
    # lines do not say (the API's message, a tool that cannot be run), nil when they say it all.
    # The command's own -y is the API's yes.
    def stream(argv, &)
      @rpc ? remote_stream(argv, &) : local_stream(argv, &)
    rescue RPC::Error, SystemCallError => e
      failure(e.message, nil)
    end

    private

    def local(tool, *argv, list:)
      path = File.join(@bin_dir, tool)
      return failure("#{tool}: #{UNAVAILABLE}", nil) unless File.executable?(path)

      out, err, status = capture(path, *argv, "--json")
      status.success? ? rows(tool, JSON.parse(out), list:) : failure(err.strip, status.exitstatus)
    rescue JSON::ParserError
      failure("#{tool}: output was not JSON", 0)
    rescue Timeout
      failure("#{tool}: no answer after #{@timeout}s", nil)
    rescue SystemCallError => e
      failure(e.message, nil)
    end

    # The API adds --json and ANFS_LOG=off to a read itself. An argv, so anfs.run (the toolkit
    # API's argv method, until the SDK's typed methods): a text answer is a string.
    def remote(tool, *argv, list:)
      reply = @rpc.call("anfs.run", argv: [tool, *argv])
      return failure(reply) unless reply.ok?
      return failure("#{tool}: output was not JSON", 0) if !list && reply.result.is_a?(String)

      rows(tool, reply.result, list:)
    rescue RPC::Error => e
      failure(e.message, nil)
    end

    # Own process group: stopping the server from a terminal must not cut an install off half-way.
    def local_stream(argv)
      Open3.popen2e(File.join(@bin_dir, argv.first), *argv.drop(1), pgroup: true) do |stdin, out, wait|
        stdin.close
        out.each_line { yield it }
        Result.new(rows: nil, error: nil, exit_code: wait.value.exitstatus)
      end
    end

    def remote_stream(argv, &)
      reply = @rpc.call("anfs.run", argv: argv - ["-y"], yes: true, &)
      reply.ok? ? Result.new(rows: nil, error: nil, exit_code: 0) : failure(reply)
    end

    def rows(tool, rows, list: true)
      return Result.new(rows:, error: nil, exit_code: 0) if !list || rows.is_a?(Array)

      failure("#{tool}: expected a JSON list", 0)
    end

    # A message and its exit, or an RPC::Reply's error
    def failure(message, exit_code = nil, command = nil, code: nil)
      if message.is_a?(RPC::Reply)
        return failure(message.message, message.exit_code, message.command, code: message.code)
      end

      Result.new(rows: nil, error: message.empty? ? "exit #{exit_code}" : message, exit_code:, command:, code:)
    end

    # Own process group, so a timeout takes the tool's children with it
    # (psm runs npx).
    def capture(*cmd)
      Open3.popen3(ENV_OVERRIDES, *cmd, pgroup: true) do |stdin, stdout, stderr, wait|
        stdin.close
        out, err = [stdout, stderr].map { |io| reader(io) }
        unless wait.join(@timeout)
          kill_group(wait.pid)
          raise Timeout
        end
        [out.value, err.value, wait.value]
      end
    end

    # Quiet: on a timeout the pipes are closed under these threads.
    def reader(io) = Thread.new { io.read }.tap { it.report_on_exception = false }

    def kill_group(pid)
      Process.kill("TERM", -pid)
    rescue Errno::ESRCH
      nil
    end
  end
end
