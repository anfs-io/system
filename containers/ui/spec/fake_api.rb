# frozen_string_literal: true

require "json"
require "socket"
require "tmpdir"

# The toolkit API's answers, JSON-RPC 2.0 (core AGENTS.md, The toolkit API): a result, an error,
# a stream's run.output line. id 1: the client's, one request per connection.
module RPCAnswers
  def rpc_ok(result) = { "jsonrpc" => "2.0", "id" => 1, "result" => result }

  def rpc_error(code, message, data = nil)
    error = { "code" => code, "message" => message }
    error["data"] = data if data
    { "jsonrpc" => "2.0", "id" => 1, "error" => error }
  end

  # A run that exited <code> (77: needs a terminal)
  def rpc_exit(code, message, command)
    data = { "exit" => code, "command" => command }
    data["needs"] = "terminal" if code == 77
    rpc_error(code, message, data)
  end

  def rpc_output(**params) = { "jsonrpc" => "2.0", "method" => "run.output", "params" => { "id" => 1, **params } }

  # anfs.run's argv, from a request
  def rpc_argv(request) = request.dig("params", "argv")
end

# The toolkit API's side of a connection, in the spec: a TCPServer or a UNIXServer on a temp path.
# Each connection reads an optional token line and one request, then the block answers it with
# `answer.call(hash)` per line. What it received is kept per connection: [[line, ...], ...].
class FakeAPI
  include RPCAnswers
  extend RPCAnswers

  attr_reader :url, :received

  def initialize(transport = :tcp, &handler)
    @handler = handler
    @received = Queue.new
    @server, @url = transport == :tcp ? tcp : unix
    @thread = Thread.new { loop { serve(@server.accept) } }
  end

  def connections(count, timeout: 5) = Array.new(count) { @received.pop(timeout:) }

  def close
    @thread.kill
    @server.close
    FileUtils.rm_rf(@dir) if @dir
  end

  private

  def tcp
    server = TCPServer.new("127.0.0.1", 0)
    [server, "tcp://127.0.0.1:#{server.addr[1]}"]
  end

  def unix
    @dir = Dir.mktmpdir("fake-api")
    path = File.join(@dir, "rpc.sock")
    [UNIXServer.new(path), "unix://#{path}"]
  end

  def serve(io)
    lines = [JSON.parse(io.gets)]
    lines << JSON.parse(io.gets) if lines.first.key?("token")
    @received << lines
    @handler.call(lines.last, ->(answer) { io.write("#{JSON.generate(answer)}\n") })
  rescue IOError, SystemCallError
    nil
  ensure
    io.close
  end
end
