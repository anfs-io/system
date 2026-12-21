# frozen_string_literal: true

RSpec.describe "the toolkit API client" do
  let(:hub) { Anfs::Hub.new }
  let(:packages) { Anfs::KINDS.fetch("packages") }

  after { @api&.close }

  def api(transport = :tcp, &) = (@api = FakeAPI.new(transport, &))

  def rpc(token: nil) = Anfs::RPC.new(@api.url, token:, timeout: 2)

  def request(method, params) = { "jsonrpc" => "2.0", "id" => 1, "method" => method, "params" => params }

  describe Anfs::RPC do
    it "is off without ANFS_RPC_URL, which leaves the tools to ANFS_BIN" do
      expect(described_class.from_env({})).to be_nil
      expect(described_class.from_env({ "ANFS_RPC_URL" => "" })).to be_nil
      expect(described_class.from_env({ "ANFS_RPC_URL" => "unix:///run/anfs/rpc.sock" }).url)
        .to eq("unix:///run/anfs/rpc.sock")
    end

    it "refuses a URL that is neither tcp:// nor unix://" do
      expect { described_class.new("http://localhost:47100") }.to raise_error(ArgumentError, /tcp:/)
    end

    it "says what went wrong when nothing listens" do
      port = TCPServer.new("127.0.0.1", 0).then { |server| server.addr[1].tap { server.close } }

      expect { described_class.new("tcp://127.0.0.1:#{port}").call("anfs.version") }
        .to raise_error(described_class::Error, %r{toolkit API at tcp://127.0.0.1:#{port}})
    end
  end

  describe Anfs::CLI do
    %i[tcp unix].each do |transport|
      it "runs a list over #{transport} (JSON-RPC 2.0's anfs.run) and parses its result, the token line first" do
        api(transport) { |_request, answer| answer.call(rpc_ok([{ "package" => "core/anfs" }])) }

        result = Anfs::CLI.new(rpc: rpc(token: "abc")).run("ppm", "list")

        expect(result).to have_attributes(ok?: true, rows: [{ "package" => "core/anfs" }])
        expect(@api.connections(1)).to eq([[{ "token" => "abc" }, request("anfs.run", "argv" => %w[ppm list])]])
      end
    end

    it "sends no token line without a token" do
      api(:unix) { |_request, answer| answer.call(rpc_ok([])) }

      Anfs::CLI.new(rpc: rpc(token: "")).run("pcm", "list")

      expect(@api.connections(1)).to eq([[request("anfs.run", "argv" => %w[pcm list])]])
    end

    it "shows the API's error where a tool's stderr would be, and a refusal" do
      api do |request, answer|
        argv = rpc_argv(request)
        answer.call(argv[0] == "wsm" ? rpc_exit(3, "wsm: no such source", argv) : rpc_error(-32_002, "refused: x"))
      end

      expect(Anfs::CLI.new(rpc: rpc).run("wsm", "list"))
        .to have_attributes(ok?: false, error: "wsm: no such source", exit_code: 3)
      expect(Anfs::CLI.new(rpc: rpc).run("psm", "list")).to have_attributes(error: "refused: x", exit_code: nil)
    end

    it "keeps the command of a 77 for a person to run" do
      api { |_r, answer| answer.call(rpc_exit(77, "sudo", %w[pmm list --json])) }

      expect(Anfs::CLI.new(rpc: rpc).run("pmm", "list"))
        .to have_attributes(needs_terminal?: true, command: %w[pmm list --json], error: "sudo")
    end

    it "reports an API that cannot be reached" do
      api { |_r, answer| answer.call(rpc_ok([])) }
      url = @api.url
      @api.close

      expect(Anfs::CLI.new(rpc: Anfs::RPC.new(url)).run("ppm", "list").error).to include("toolkit API at #{url}")
    end
  end

  describe Anfs::Jobs do
    let(:finished) { Queue.new }

    def run(kind, verb, subject)
      jobs = Anfs::Jobs.new(hub:, rpc: rpc, on_finish: ->(k) { finished << k })
      jobs.start(kind, verb, subject).tap { finished.pop(timeout: 5) }
    end

    it "streams each line as it comes (run.output, the request's id) and asks for yes instead of the kind's -y" do
      api do |_request, answer|
        answer.call(rpc_output(out: "installing stack/ruby"))
        answer.call(rpc_output(out: "done").merge("params" => { "id" => 2, "out" => "another request's" }))
        answer.call(rpc_output(out: "done"))
        answer.call(rpc_ok({ "exit" => 0 }))
      end

      job = run(packages, "install", "stack/ruby")

      expect(job).to have_attributes(status: "ok", exit_code: 0, output: ["installing stack/ruby", "done"])
      expect(@api.connections(1).first.last)
        .to eq(request("anfs.run", "argv" => %w[ppm install stack/ruby], "yes" => true, "stream" => true))
    end

    it "shows an action's JSON lines (its --json, units/cli/09) as the lines a person reads" do
      api do |_request, answer|
        answer.call(rpc_output(data: { "note" => "starting" }))
        answer.call(rpc_output(data: { "item" => "stack/ruby", "status" => "installed", "detail" => "3.4.1" }))
        answer.call(rpc_output(data: { "item" => "stack/git", "status" => "kept", "detail" => nil }))
        answer.call(rpc_output(data: { "warning" => "careful" }))
        answer.call(rpc_output(out: "a child's line"))
        answer.call(rpc_output(data: { "summary" => "Installed 1 package", "counts" => { "installed" => 1 },
                                       "exit" => 0 }))
        answer.call(rpc_output(data: { "next" => "ppm show stack/ruby" }))
        answer.call(rpc_output(data: { "result" => { "id" => "x" } }))
        answer.call(rpc_ok({ "exit" => 0 }))
      end

      job = run(packages, "install", "stack/ruby")

      expect(job).to have_attributes(status: "ok", exit_code: 0)
      expect(job.output).to eq(["starting", "  stack/ruby  installed  3.4.1", "  stack/git  kept", "warning: careful",
                                "a child's line", "Installed 1 package", "next: ppm show stack/ruby", '{"id":"x"}'])
    end

    it "asks for yes on every kind's command: every tool takes -y" do
      api { |_request, answer| answer.call(rpc_ok({ "exit" => 0 })) }

      run(Anfs::KINDS.fetch("spaces"), "install", "lgat/next")

      expect(@api.connections(1).first.last.dig("params", "argv")).to eq(%w[wsm install lgat/next])
    end

    it "says to run a command in a terminal on 77, which is not a failure" do
      api { |_request, answer| answer.call(rpc_exit(77, "needs a terminal", %w[pmm up -y alpha])) }

      job = run(Anfs::KINDS.fetch("machines"), "up", "alpha")

      expect(job).to have_attributes(status: "needs a terminal", exit_code: 77)
      expect(job.output.last).to eq("Run this in a terminal: pmm up -y alpha")
    end

    it "says so when the grant is read and the command a write" do
      refusal = "refused: a write request (install) under --grant read"
      api { |_request, answer| answer.call(rpc_error(-32_002, refusal)) }

      job = run(packages, "install", "stack/ruby")

      expect(job.status).to eq("failed")
      expect(job.output).to eq(["refused: a write request (install) under --grant read", Anfs::Jobs::REFUSED])
    end
  end

  describe Views::Panel do
    it "shows a 77 as a command to run in a terminal, not as a failure" do
      result = Anfs::Result.new(rows: nil, error: "needs sudo", exit_code: 77, command: %w[pmm list --json])
      snapshot = Anfs::Store::Snapshot.new(result:, changed_at: Time.now)

      html = described_class.new(kind: Anfs::KINDS.fetch("machines"), snapshot:).call

      expect(html).to include("Run this in a terminal:", "pmm list --json", "needs sudo")
      expect(html).not_to include("failed")
    end
  end
end
