# frozen_string_literal: true

require "test_helper"

# A bus test's password file and status, in a temp dir of its own
module BusFixture
  PASSWORD = "f00dfeedcafe5ecret"

  def setup
    @dir = Dir.mktmpdir("bus")
    @lines = []
    @sleeps = []
  end

  def teardown = FileUtils.rm_rf(@dir)

  def password = PASSWORD
  def password_file = (@password_file ||= File.join(@dir, "reader").tap { File.write(it, "#{password}\n") })
  def config = Anfs::Bus::Config.new(url: "nats://127.0.0.1:47222", user: "reader", password_file:)
  def status = (@status ||= Anfs::BusStatus.new(log: ->(line) { @lines << line }))
end

module FakeBus
  # A message of the fake client's
  FakeMsg = Struct.new(:data, :subject, :acked) do
    def ack = self.acked = true
  end

  # NATS's client, JetStream and the pull subscription in one: each fetch delivers a batch, then
  # the connection closes.
  class FakeNats
    attr_reader :consumers, :batches, :logins

    def initialize(batches, consumer: nil)
      @batches = batches.map { |batch| batch.map { FakeMsg.new(it, "anfs.machine.anfs.x.y", false) } }
      @consumers = [consumer].compact
      @logins = []
    end

    def connect(url, **opts)
      @logins << [url, opts]
      self
    end

    def jetstream = self

    def consumer_info(_stream, name)
      return if @consumers.any? { it[:durable_name] == name }

      raise NATS::JetStream::Error::NotFound.new(description: "consumer not found")
    end

    def add_consumer(stream, config) = @consumers << config.merge(stream:)

    def pull_subscribe(*) = self

    def fetch(_batch, **, &)
      raise NATS::IO::ConnectionClosedError, "closed" if (@fetched = (@fetched || 0) + 1) > @batches.size

      @batches[@fetched - 1].each(&)
    end

    def closed? = false
    def close = nil
  end

  # Runs the bus until `stop` sleeps have been asked for (each try ends in one), collecting events.
  def run_bus(connect, stop: 1)
    events = []
    sleeper = lambda do |seconds|
      @sleeps << seconds
      raise StopIteration if @sleeps.size >= stop
    end
    bus = Anfs::Bus.new(config:, status:, sleeper:, connect:)
    begin
      bus.run { events << it }
    rescue StopIteration
      nil
    end
    events
  end
end

class BusTest < UiTest
  include FakeBus
  include BusFixture

  test "makes the durable consumer ui once, then yields each event and acks it" do
    nats = FakeNats.new([['{"type":"io.anfs.container.started"}', "not json", "[1]"], ['{"type":"io.anfs.x.y"}']])

    events = run_bus(nats.method(:connect))

    assert_equal [{ "type" => "io.anfs.container.started" }, { "type" => "io.anfs.x.y" }], events
    assert(nats.batches.flatten.all?(&:acked))
    assert_equal [{ durable_name: "ui", ack_policy: "explicit", deliver_policy: "new", filter_subject: "anfs.>",
                    stream: "ANFS" }], nats.consumers
    assert_equal [["nats://127.0.0.1:47222",
                   { user: "reader", pass: password, name: "anfs-ui", reconnect: false, connect_timeout: 5 }]],
                 nats.logins
    assert_equal :unreachable, status.current.state
    assert_equal ["anfs-ui: bus connected: nats://127.0.0.1:47222",
                  "anfs-ui: bus unreachable: lost the connection: closed; next try in 1s"], @lines
  end

  test "keeps an existing consumer, and a handler's failure is not the connection's" do
    nats = FakeNats.new([%w[{"n":1} {"n":2}]], consumer: { durable_name: "ui" })
    seen = []

    bus = Anfs::Bus.new(config:, status:, sleeper: ->(_) { raise StopIteration }, connect: nats.method(:connect))
    _, err = capture_io do
      bus.run do |event|
        seen << event
        raise "boom" if event["n"] == 1
      end
    rescue StopIteration
      nil
    end

    assert_match(/anfs-ui: event anfs.machine.anfs.x.y: RuntimeError: boom/, err)
    assert_equal [{ "n" => 1 }, { "n" => 2 }], seen
    assert_equal 1, nats.consumers.size
  end

  test "retries an unreachable bus after 1, 2, 5, 10, 30, then every 60 s, with one log line" do
    refused = ->(*) { raise Errno::ECONNREFUSED, "connect(2) for 127.0.0.1:47222" }

    run_bus(refused, stop: 8)

    assert_equal [1, 2, 5, 10, 30, 60, 60, 60], @sleeps
    assert_equal 1, @lines.size
    assert @lines.first.start_with?("anfs-ui: bus unreachable: cannot connect to nats://127.0.0.1:47222 " \
                                    "(is it running? anfs bus status): ")
    assert_equal :unreachable, status.current.state
    assert_operator status.current.retry_at, :>, Time.now + 50
  end

  test "starts the backoff again once a connection was made" do
    nats = FakeNats.new([[]])
    tries = 0
    flaky = lambda do |*args, **opts|
      tries += 1
      raise Errno::ECONNREFUSED if [1, 2, 4].include?(tries)

      nats.connect(*args, **opts).tap { nats.instance_variable_set(:@fetched, 0) }
    end

    run_bus(flaky, stop: 4)

    assert_equal [1, 2, 1, 2], @sleeps
  end

  test "is broken, looked for again every 60 s, when there is no password file (anfs/nats half-installed)" do
    File.delete(password_file)

    run_bus(->(*) { raise "never" }, stop: 2)

    assert_equal :broken, status.current.state
    assert_equal "no reader password at #{password_file}: anfs/nats is broken or half-installed: reinstall it " \
                 "(ppm install -r anfs/nats); the ui looks for it again every minute", status.current.detail
    assert_equal [60, 60], @sleeps
    assert_equal ["anfs-ui: bus broken: #{status.current.detail}"], @lines
  end

  test "is broken when the password file cannot be read" do
    File.delete(password_file)
    Dir.mkdir(password_file) # unreadable as a file, even for root

    run_bus(->(*) { raise "never" })

    assert_equal :broken, status.current.state
    assert status.current.detail.start_with?("cannot read the reader password at #{password_file} (EISDIR): " \
                                             "anfs/nats is broken or half-installed: reinstall it")
  end

  test "says an unreachable bus is down: is it running, and anfs bus status, never an install" do
    run_bus(->(*) { raise Errno::ECONNREFUSED, "connect(2) for 127.0.0.1:47222" })

    assert_equal :unreachable, status.current.state
    assert status.current.detail.start_with?("cannot connect to nats://127.0.0.1:47222 (is it running? " \
                                             "anfs bus status): ")
    refute_has status.current.detail, "install"
  end

  test "never logs or shows the password, or a URL's user and password" do
    leaky = ->(url, pass:, **) { raise NATS::IO::AuthError, "Authorization Violation for #{url} with #{pass}" }
    config = self.config.with(url: "nats://reader:#{password}@127.0.0.1:47222")

    begin
      Anfs::Bus.new(config:, status:, sleeper: ->(_) { raise StopIteration }, connect: leaky).run
    rescue StopIteration
      nil
    end

    assert_has @lines.join, "Authorization Violation for nats://127.0.0.1:47222 with [redacted]"
    [@lines.join, status.current.detail].each { refute_includes it, password }
  end
end

class BusConfigTest < UiTest
  include BusFixture

  test "is anfs/nats's own on the host: its port file and users/reader" do
    FileUtils.mkdir_p(File.join(@dir, "anfs/tools/nats/users"))
    File.write(File.join(@dir, "anfs/tools/nats/port"), "47999\n")

    config = Anfs::Bus::Config.from_env("XDG_STATE_HOME" => @dir, "ANFS_BUS_URL" => "")

    assert_equal Anfs::Bus::Config.new(url: "nats://127.0.0.1:47999", user: "reader",
                                       password_file: File.join(@dir, "anfs/tools/nats/users/reader")), config
  end

  test "is the environment's in the container" do
    config = Anfs::Bus::Config.from_env("ANFS_BUS_URL" => "nats://host.containers.internal:47222",
                                        "ANFS_BUS_PASSWORD_FILE" => "/run/secrets/anfs-bus-reader")

    assert_attributes config, url: "nats://host.containers.internal:47222",
                              password_file: "/run/secrets/anfs-bus-reader"
  end
end

# The real thing: nats-server (the dev image's) on a random port in a temp dir, the reader with the
# permissions anfs/nats gives it (its lib/anfs.d/nats/bus.sh), the stream as anfsd makes it.
module NatsServer
  include BusFixture

  PERMISSIONS = %w[$JS.API.INFO $JS.API.STREAM.INFO.ANFS $JS.API.CONSUMER.*.ANFS.>
                   $JS.API.CONSUMER.DURABLE.CREATE.ANFS.> $JS.API.CONSUMER.MSG.NEXT.ANFS.> $JS.ACK.ANFS.>].freeze
  SERVER = ENV["PATH"].split(":").map { File.join(it, "nats-server") }.find { File.executable?(it) }

  def url = "nats://127.0.0.1:#{@port}"
  def config = Anfs::Bus::Config.new(url:, user: "reader", password_file:)

  # JSON.generate, not to_json: the app loads ActiveSupport (anfs-model's), whose to_json writes >
  # as \u003e, which nats-server's config does not read
  def start_server(port = -1)
    File.write(File.join(@dir, "server.conf"), <<~CONF)
      listen: 127.0.0.1:#{port}
      jetstream { store_dir: "#{@dir}/js" }
      authorization {
        users: [
          {user: "admin", password: "adminpw"}
          {user: "reader", password: "#{password}", permissions: {
            subscribe: {allow: ["anfs.>", "_INBOX.>"]}
            publish: {allow: #{JSON.generate(PERMISSIONS)}}
          }}
        ]
      }
    CONF
    @pid = Process.spawn(SERVER, "-c", "server.conf", "--ports_file_dir", @dir,
                         chdir: @dir, %i[out err] => File::NULL)
    ports = File.join(@dir, "nats-server_#{@pid}.ports")
    50.times { File.exist?(ports) ? break : sleep(0.1) }
    @port = JSON.parse(File.read(ports))["nats"].first[/\d+\z/] if port == -1
  end

  def stop_server
    Process.kill("TERM", @pid)
    Process.wait(@pid)
    @pid = nil
  end

  def admin = (@admin ||= NATS.connect(url, user: "admin", pass: "adminpw"))

  def until_true(seconds = 10)
    deadline = Time.now + seconds
    sleep 0.05 until yield || Time.now > deadline
  end

  def setup
    super
    skip "no nats-server on PATH" unless SERVER
    start_server
    admin.jetstream.add_stream(name: "ANFS", subjects: ["anfs.>"])
  end

  def teardown
    stop_bus if @bus
    @admin&.close
    stop_server if @pid
    super
  end

  def start_bus(backoff: [0.2])
    events = Queue.new
    @bus = Anfs::Bus.new(config:, status:, backoff:)
    @threads = [Thread.new { @bus.run { events << it } }]
    until_true { status.current.connected? }
    events
  end

  # As the process ending would: no thread, no connection (its pull goes with it).
  def stop_bus
    @threads.each(&:kill)
    @bus.instance_variable_get(:@nc)&.close
  end
end

class BusAgainstNatsServerTest < UiTest
  include NatsServer

  test "matches the reader's permissions in anfs/nats" do
    skip "no core checkout here (CORE)" unless CORE

    bus_sh = File.read(File.join(CORE, "packages/nats/home/.local/lib/anfs.d/nats/bus.sh"))
    PERMISSIONS.each { assert_includes bus_sh, %("#{it}") }
  end

  test "yields what anfsd publishes, as it comes, and acks it" do
    events = start_bus
    admin.jetstream.publish("anfs.machine.anfs.container.started", '{"type":"io.anfs.container.started"}')

    assert_equal({ "type" => "io.anfs.container.started" }, events.pop(timeout: 5))
    until_true { admin.jetstream.consumer_info("ANFS", "ui").num_ack_pending.zero? }
    info = admin.jetstream.consumer_info("ANFS", "ui")
    assert_equal 0, info.num_ack_pending
    assert_equal 0, info.num_pending
  end

  test "takes up after a restart of the ui where it left off, and never sees history from before it existed" do
    admin.jetstream.publish("anfs.machine.anfs.old.event", '{"n":0}')
    start_bus
    stop_bus
    admin.jetstream.publish("anfs.machine.anfs.x.y", '{"n":1}')

    events = start_bus

    assert_equal({ "n" => 1 }, events.pop(timeout: 5))
    assert_nil events.pop(timeout: 0.5)
  end

  test "is unreachable while the server is down, without spinning, and connects again" do
    events = start_bus(backoff: [0.3])
    stop_server
    until_true { status.current.state == :unreachable }
    before = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
    sleep 2
    cpu = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - before

    start_server(@port)
    until_true { status.current.connected? }
    @admin = nil
    admin.jetstream.publish("anfs.machine.anfs.x.y", '{"n":2}')

    assert_operator cpu, :<, 0.1
    assert_equal({ "n" => 2 }, events.pop(timeout: 5))
    assert_equal 1, @lines.grep(/unreachable/).size
  end

  # The person's by-hand step after the subjects changed (agents/05b): anfsd stopped, the stream
  # removed with its consumers (ui's too), anfsd started (it makes ANFS again). The pull on the
  # deleted consumer ends with an error, and the loop makes ui again (new events only) once the
  # stream is back, after its backoff; no restart of the ui.
  test "makes its consumer again when the stream is removed and made again" do
    events = start_bus(backoff: [0.2])
    admin.jetstream.delete_stream("ANFS")
    until_true { status.current.state == :unreachable }
    assert_equal :unreachable, status.current.state
    admin.jetstream.add_stream(name: "ANFS", subjects: ["anfs.>"])
    until_true { status.current.connected? }
    admin.jetstream.publish("anfs.machine.anfs.container.started", '{"n":3}')

    assert_equal({ "n" => 3 }, events.pop(timeout: 5))
    assert_equal "new", admin.jetstream.consumer_info("ANFS", "ui").config.deliver_policy
  end

  test "is refused a publish to the stream's subjects as the reader" do
    reader = NATS.connect(url, user: "reader", pass: password)
    errors = Queue.new
    reader.on_error { errors << it }
    reader.publish("anfs.machine.anfs.x.y", "{}")

    assert_match(/Permissions Violation/, errors.pop(timeout: 2)&.message)
  ensure
    reader&.close
  end
end
