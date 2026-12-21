# frozen_string_literal: true

require "json"

# The stale banner's Restart (anfs-zpilh). The toolkit API is a stand-in that records its requests:
# nothing here restarts anything.
class FakeRestartAPI
  attr_reader :requests
  attr_accessor :status, :start_answer

  def initialize
    @requests = []
    @status = nil
    @start_answer = Anfs::RPC::Reply.new(result: { "detached" => "ui-restart" }, error: nil)
  end

  # A method and its params, as Anfs::RPC#call takes them; status: anfs.detached's result
  def call(method, params = {})
    @requests << { "method" => method, "params" => JSON.parse(JSON.generate(params)) }
    return @start_answer if method == "anfs.detach"

    return Anfs::RPC::Reply.new(result: @status, error: nil) if @status

    Anfs::RPC::Reply.new(result: nil, error: { "code" => -32_004, "message" => "no detached run ui-restart" })
  end

  def detaches = @requests.select { it["method"] == "anfs.detach" }.map { it["params"] }
end

RSpec.describe Anfs::Restart do
  let(:api) { FakeRestartAPI.new }
  let(:now) { [100.0] }
  let(:restart) { described_class.new(rpc: api, every: 3, clock: -> { now[0] }, started_at: 1_000) }

  it "is down then up of ui only, one detached run of the toolkit API, with -y" do
    restart.start
    expect(api.detaches).to eq([{ "runs" => [{ "method" => "pcm.down", "params" => { "service" => "ui" } },
                                             { "method" => "pcm.up", "params" => { "service" => "ui" } }],
                                  "name" => "ui-restart", "yes" => true }])
    expect(restart.state).to be_running
  end

  it "asks the host how it went while it runs, at most every few seconds" do
    restart.start
    api.status = { "detached" => "ui-restart", "status" => "running" }
    now[0] += 1
    expect(restart.state).to be_running
    expect(api.requests.size).to eq(1)
    now[0] += 3
    api.status = { "detached" => "ui-restart", "status" => "failed", "exit" => 1, "ended" => 1_200,
                   "command" => %w[pcm down ui -y], "error" => "pcm: ui: podman compose down failed" }
    expect(restart.state).to have_attributes(status: "failed", error: "pcm: ui: podman compose down failed")
    now[0] += 30
    restart.state
    expect(api.requests.size).to eq(2)
  end

  it "a failure from before this process started is not its concern; nothing on record is nothing" do
    expect(restart.state).to be_nil
    other = described_class.new(rpc: api, started_at: 1_000)
    api.status = { "detached" => "ui-restart", "status" => "failed", "ended" => 900, "error" => "old" }
    expect(other.state).to be_nil
    late = described_class.new(rpc: api, started_at: 1_000)
    api.status = { "detached" => "ui-restart", "status" => "failed", "ended" => 1_100, "error" => "pcm up failed" }
    expect(late.state.error).to eq("pcm up failed")
  end

  it "a refusal is a failure at once, with the API's error" do
    refusal = "refused: a write request (detach) under --grant read"
    api.start_answer = Anfs::RPC::Reply.new(result: nil, error: { "code" => -32_002, "message" => refusal })
    restart.start
    expect(restart.state).to have_attributes(status: "failed",
                                             error: "refused: a write request (detach) under --grant read")
  end

  it "is not offered without the toolkit API (on the host the container is not this process)" do
    bare = described_class.new(rpc: nil)
    expect(bare).not_to be_available
    expect(bare.state).to be_nil
  end
end

RSpec.describe App do
  include Rack::Test::Methods

  let(:api) { FakeRestartAPI.new }
  let(:message) { "anfs-ui 0.36.0 is on disk, 0.35.0 is running: restart it" }
  let(:stale) { instance_double(Anfs::Stale, message:) }
  let(:restart) { Anfs::Restart.new(rpc: api) }
  let(:remote_actions) { false }
  let(:app) do
    stale = self.stale
    restart = self.restart
    remote = remote_actions
    Class.new(described_class) do
      opts[:stale] = stale
      opts[:restart] = restart
      opts[:remote_actions] = remote
      opts[:local_only] = false
    end.app
  end
  let(:origin) { { "HTTP_ORIGIN" => "http://localhost" } }

  before { header "Host", "localhost" }

  def token(env = origin)
    get "/", {}, env
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1]
  end

  it "shows Restart on the stale banner, confirmed, to a viewer who may act" do
    get "/"
    expect(last_response.body).to include(message, '<form method="post" action="/restart"',
                                          %(data-turbo-confirm="#{Views::StaleBanner::CONFIRM}"))
  end

  it "shows no Restart to a viewer who may not act, nor without the toolkit API, nor when not stale" do
    get "/", {}, "REMOTE_ADDR" => "192.168.1.20"
    expect(last_response.body).to include(message)
    expect(last_response.body).not_to include('action="/restart"')

    stale = self.stale
    bare = Class.new(described_class) do
      opts[:stale] = stale
      opts[:restart] = Anfs::Restart.new(rpc: nil)
    end
    page = Rack::MockRequest.new(bare.app).get("/", "HTTP_HOST" => "localhost", "REMOTE_ADDR" => "127.0.0.1")
    expect(page.body).to include(message)
    expect(page.body).not_to include('action="/restart"')

    allow(stale).to receive(:message).and_return(nil)
    get "/"
    expect(last_response.body).not_to include('class="stale', 'action="/restart"')
  end

  it "POST /restart starts the detached run and answers with the page refreshed, now Restarting…" do
    post "/restart", {}, origin.merge("HTTP_X_CSRF_TOKEN" => token)
    expect(last_response).to be_ok
    expect(last_response.body).to eq(EventStream::REFRESH)
    expect(api.detaches.size).to eq(1)

    api.status = { "detached" => "ui-restart", "status" => "running" }
    get "/"
    expect(last_response.body).to include("Restarting…", 'data-controller="restart"',
                                          %(data-restart-boot-value="#{restart.boot}"),
                                          'data-restart-url-value="/restart"')
    expect(last_response.body).not_to include('action="/restart"')
  end

  it "GET /restart is the page's poll: this process and the restart's status" do
    restart.start
    get "/restart"
    expect(last_response.headers["content-type"]).to start_with("application/json")
    expect(JSON.parse(last_response.body)).to eq("boot" => restart.boot, "status" => "running")
  end

  it "a failed restart stays on the banner with pcm's error, and offers Restart again" do
    api.status = { "detached" => "ui-restart", "status" => "failed", "exit" => 1, "ended" => Time.now.to_i,
                   "error" => "pcm: ui did not start" }
    get "/"
    expect(last_response.body).to include(message, "The restart failed: pcm: ui did not start", 'action="/restart"')
  end

  it "refuses another origin, a missing token, a viewer who may not act, and a ui that is not stale" do
    post "/restart", {}, { "HTTP_ORIGIN" => "http://evil.example" }
    expect(last_response.status).to eq(403)
    post "/restart", {}, origin
    expect(last_response.status).to eq(403)
    post "/restart", {}, origin.merge("REMOTE_ADDR" => "192.168.1.20", "HTTP_X_CSRF_TOKEN" => token)
    expect(last_response.status).to eq(403)
    allow(stale).to receive(:message).and_return(nil)
    post "/restart", {}, origin.merge("HTTP_X_CSRF_TOKEN" => token)
    expect(last_response.status).to eq(422)
    expect(api.detaches).to be_empty
  end
end
