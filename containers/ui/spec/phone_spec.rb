# frozen_string_literal: true

RSpec.describe "Open on your phone" do
  include Rack::Test::Methods

  let(:tailnet) { tailnet_answering { { "exit" => 0, "data" => SERVE_LIST } } }
  let(:hosts) { [*App::HOSTS, "box.tail.ts.net"] }
  let(:app) do
    tailnet = self.tailnet
    hosts = self.hosts
    store = store_with
    Class.new(App) do
      opts[:store] = store
      opts[:tailnet] = tailnet
      opts[:hosts] = hosts
    end.app
  end

  before { header "Host", "localhost" }

  def section = last_response.body[%r{<section id="phone".*?</section>}m]

  it "shows the ui's tailnet address on System: a link, a QR code, a copy button, the Home Screen steps" do
    get "/system"

    expect(last_response).to be_ok
    expect(section).to include("Open on your phone", '<a href="https://box.tail.ts.net/"', 'data-controller="copy"',
                               'data-action="copy#copy"', "Add to Home Screen", "Add to Home screen")
    expect(section).to include('role="img"', 'aria-label="QR code for https://box.tail.ts.net/"', "<path d=\"M4 4h7")
    expect(section).not_to include("ANFS_UI_HOSTS", "Funnel")
  end

  it "lists what else the host serves (a VM's ui) apart, never as this ui's address" do
    get "/system"

    expect(section).to include("Also served from this host (1)", "https://box.tail.ts.net:8443/",
                               "http://127.0.0.1:19292")
    expect(section).not_to include('aria-label="QR code for https://box.tail.ts.net:8443/"')
  end

  it "says the name must be added to ANFS_UI_HOSTS when the ui would refuse it" do
    hosts.pop
    get "/system"

    expect(section).to include("does not answer to box.tail.ts.net",
                               "ANFS_UI_HOSTS=box.tail.ts.net", "pcm down ui &amp;&amp; pcm up ui")
  end

  context "when the address is on funnel" do
    let(:tailnet) { tailnet_answering { { "exit" => 0, "data" => SERVE_LIST.map { it.merge("funnel" => true) } } } }

    it "warns that it is on the public internet" do
      get "/system"

      expect(section).to include("On the public internet", "tailscale funnel --https=443 off")
    end
  end

  context "when it is not served" do
    let(:tailnet) { tailnet_answering { { "exit" => 0, "data" => [] } } }

    it "says how to serve it on the tailnet only, and Home says nothing" do
      get "/system"
      expect(section).to include("not on your tailnet yet", "tailscale serve --bg 9292", "Never tailscale funnel",
                                 "anfs-c0gi")
      expect(section).not_to include("QR code for")

      get "/"
      expect(last_response.body).not_to include("phone-hint")
    end
  end

  context "when tsm is not there" do
    let(:tailnet) { tailnet_answering { { "error" => "refused: tsm is not a toolkit tool" } } }

    it "says to install stack/tailscale" do
      get "/system"

      expect(section).to include("not known", "ppm install stack/tailscale", "refused: tsm is not a toolkit tool")
    end
  end

  it "puts a line on Home that links to System's QR code, closed with its ×" do
    get "/"

    hint = last_response.body[%r{<div class="phone-hint.*?</div>}m]
    expect(hint).to include('href="/system#phone"', "https://box.tail.ts.net/", 'data-controller="dismiss"',
                            'data-dismiss-key-value="anfs-ui:phone-hint"', 'data-action="dismiss#dismiss"')
  end

  it "is in System's menu" do
    get "/containers"

    expect(last_response.body[%r{<header class="site-nav.*?</header>}m]).to include('href="/system#phone"')
  end
end

RSpec.describe Views::QRCode do
  it "draws each dark module once, inside a 4-module quiet zone" do
    modules = RQRCode::QRCode.new("https://box.tail.ts.net/", level: :m).modules
    path = described_class.path(modules)
    area = path.scan(/h(\d+)v1/).sum { it.first.to_i }

    expect(area).to eq(modules.flatten.count(true))
    expect(path.scan(/M(\d+) (\d+)/).flatten.map(&:to_i).min).to eq(4)
  end
end
