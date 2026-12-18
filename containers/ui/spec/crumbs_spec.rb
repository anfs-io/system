# frozen_string_literal: true

require_relative "spec_helper"

# A detail page's breadcrumb (anfs-6vcb): ruby_ui's Breadcrumb (Views::Crumbs), the list's crumb going
# back to the list as it was (?back=, Anfs::Back: a path on this site only).
RSpec.describe "breadcrumbs" do
  include Rack::Test::Methods

  describe Anfs::Back do
    let(:allowed) { ["/commands", %r{\A/items/units/[\w.-]+\z}] }

    def back(value) = described_class.path(value, allowed:, fallback: "/commands")

    it "takes a path on this site that is one of the allowed, with its query" do
      expect(back("/commands?page=2&sort=command&dir=desc")).to eq("/commands?page=2&sort=command&dir=desc")
      expect(back("/items/units/toolkit-api")).to eq("/items/units/toolkit-api")
    end

    it "refuses anything else: another site, a scheme, //, a backslash, another path, a fragment, nothing" do
      ["https://evil.example/commands", "//evil.example/commands", "/\\evil.example", "javascript:alert(1)",
       "/commandsx", "/system", "/commands#x", "", nil, "/commands?#{"x" * 3000}", "/commands\nLocation: x",
       "jobs"].each do |value|
        expect(back(value)).to eq("/commands"), value.inspect
      end
    end

    it "adds back to a link only when it keeps something" do
      expect(described_class.link("/commands/ab12", "/commands?page=2", plain: "/commands"))
        .to eq("/commands/ab12?back=%2Fcommands%3Fpage%3D2")
      expect(described_class.link("/commands/ab12", "/commands", plain: "/commands")).to eq("/commands/ab12")
      expect(described_class.link("/items/x?repo=a/b", "/items?q=1")).to eq("/items/x?repo=a/b&back=%2Fitems%3Fq%3D1")
    end
  end

  describe "a command's page" do
    let(:jobs) do
      job = Anfs::Jobs::Job.new("ab12", "packages", "stack/node", "install", %w[ppm install -y stack/node], "ok", 0,
                                ["done"], Time.utc(2026, 10, 24, 8, 1, 2), ["/packages", "Back to packages"])
      instance_double(Anfs::Jobs, latest: {}, all: [job], :[] => job)
    end
    let(:app) do
      jobs = self.jobs
      Class.new(App) { opts.merge!(store: store_with, jobs:, bus_status: Anfs::BusStatus.new(log: ->(_) {})) }.app
    end

    before { header "Host", "localhost" }

    def crumbs = last_response.body[%r{<nav aria-label="breadcrumb".*?</nav>}m]

    it "is Commands › the command, Commands going back to the list as it was" do
      get "/commands?sort=command&dir=desc&per=10"
      expect(last_response.body)
        .to include('href="/commands/ab12?back=%2Fcommands%3Fper%3D10%26sort%3Dcommand%26dir%3Ddesc"')

      get "/commands/ab12", back: "/commands?per=10&sort=command&dir=desc"
      expect(crumbs).to include('href="/commands?per=10&sort=command&dir=desc"', ">Commands</a>",
                                'aria-current="page"', "ppm install -y stack/node")
      expect(crumbs).not_to include("Activity")
      expect(crumbs.scan("<li").size).to eq(3) # two crumbs, a separator
      expect(last_response.body).to include('data-keys-back="/commands?per=10&sort=command&dir=desc"',
                                            "Back to packages")
      expect(last_response.body).to match(/turbo-stream-source src="[^"]*back=%2Fcommands/) # the stream keeps it
    end

    it "goes back to the plain list for a back that is not one of its own" do
      get "/commands/ab12", back: "https://evil.example/"
      expect(crumbs).to include('href="/commands"')
      expect(crumbs).not_to include("evil")
    end

    it "keeps one line on a phone: the crumbs before the last truncate, the last keeps most of it" do
      get "/commands/ab12"
      expect(crumbs).to include("flex-nowrap", "min-w-0 shrink", "block truncate", "max-w-[70%] shrink-0")
    end
  end
end
