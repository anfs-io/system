# frozen_string_literal: true

require "test_helper"

class EventStreamTest < UiTest
  # Stands in for the socket: collects writes, and raises like a closed
  # connection once it has taken `limit` of them.
  class FakeSocket
    attr_reader :writes

    def initialize(limit)
      @limit = limit
      @writes = []
      @closed = false
    end

    def write(text)
      raise Errno::EPIPE if @writes.size == @limit

      @writes << text
    end

    def close = @closed = true
    def closed? = @closed
  end

  def setup
    @store = store_with
    @hub = Anfs::Hub.new
  end

  def run_stream(show, limit:, publish: [])
    socket = FakeSocket.new(limit)
    store = @store
    target, keys, content =
      if show == "overview"
        ["overview", [*Anfs::KINDS.keys, "bus"], -> { Views::Overview.new(store:, bus: Anfs::BusStatus.new.current) }]
      else
        ["panel-#{show}", [show], -> { Views::Panel.new(kind: Anfs::KINDS.fetch(show), snapshot: store[show]) }]
      end
    thread = Thread.new { EventStream.new(hub: @hub, target:, keys:, keepalive: 0.05, &content).call(socket) }
    sleep 0.01 until @hub.size == 1 || !thread.alive?
    publish.each { @hub.publish(it) }
    thread.join(2)
    socket
  end

  test "sends the panel as a Turbo Stream on connect, one SSE data line per line" do
    socket = run_stream("containers", limit: 1)

    assert socket.writes.first.start_with?('data: <turbo-stream action="replace" target="panel-containers"><template>')
    assert socket.writes.first.end_with?("</template></turbo-stream>\n\n")
  end

  test "sends the panel again when its kind changes, and a keepalive otherwise" do
    @store.put("containers", Anfs::Result.new(rows: [{ "container" => "stack/minio", "status" => nil }], error: nil,
                                              exit_code: 0))
    socket = run_stream("containers", limit: 3, publish: %w[containers])

    assert_includes socket.writes[1], "minio"
    assert_equal ": keepalive\n\n", socket.writes[2]
  end

  test "ignores other kinds on a kind's page, and follows every kind and the bus on the overview" do
    assert_equal ": keepalive\n\n", run_stream("containers", limit: 2, publish: %w[machines]).writes[1]
    assert_includes run_stream("overview", limit: 2, publish: %w[machines]).writes[1], 'target="overview"'
    assert_includes run_stream("overview", limit: 2, publish: %w[bus]).writes[1], 'target="overview"'
    assert_equal ": keepalive\n\n", run_stream("overview", limit: 2, publish: %w[events job:1]).writes[1]
  end

  test "unsubscribes and closes when the browser goes away" do
    socket = run_stream("overview", limit: 1)

    assert_equal 0, @hub.size
    assert socket.closed?
  end
end
