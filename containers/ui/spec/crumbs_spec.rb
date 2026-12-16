# frozen_string_literal: true

require_relative "spec_helper"

# A detail page's breadcrumb (anfs-6vcb): ruby_ui's Breadcrumb (Views::Crumbs), the list's crumb going
# back to the list as it was (?back=, Anfs::Back: a path on this site only).
RSpec.describe "breadcrumbs" do
  include Rack::Test::Methods

  describe Anfs::Back do
    let(:allowed) { ["/jobs", %r{\A/items/units/[\w.-]+\z}] }

    def back(value) = described_class.path(value, allowed:, fallback: "/jobs")

    it "takes a path on this site that is one of the allowed, with its query" do
      expect(back("/jobs?page=2&sort=command&dir=desc")).to eq("/jobs?page=2&sort=command&dir=desc")
      expect(back("/items/units/toolkit-api")).to eq("/items/units/toolkit-api")
    end

    it "refuses anything else: another site, a scheme, //, a backslash, another path, a fragment, nothing" do
      ["https://evil.example/jobs", "//evil.example/jobs", "/\\evil.example", "javascript:alert(1)", "/jobsx",
       "/system", "/jobs#x", "", nil, "/jobs?#{"x" * 3000}", "/jobs\nLocation: x", "jobs"].each do |value|
        expect(back(value)).to eq("/jobs"), value.inspect
      end
    end

    it "adds back to a link only when it keeps something" do
      expect(described_class.link("/jobs/ab12", "/jobs?page=2", plain: "/jobs"))
        .to eq("/jobs/ab12?back=%2Fjobs%3Fpage%3D2")
      expect(described_class.link("/jobs/ab12", "/jobs", plain: "/jobs")).to eq("/jobs/ab12")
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

    it "is Activity › Commands › the command, Commands going back to the list as it was" do
      get "/jobs?sort=command&dir=desc&per=10"
      expect(last_response.body).to include('href="/jobs/ab12?back=%2Fjobs%3Fper%3D10%26sort%3Dcommand%26dir%3Ddesc"')

      get "/jobs/ab12", back: "/jobs?per=10&sort=command&dir=desc"
      expect(crumbs).to include("Activity", 'href="/jobs?per=10&sort=command&dir=desc"', ">Commands</a>",
                                'aria-current="page"', "ppm install -y stack/node")
      expect(crumbs.scan("<li").size).to eq(5) # three crumbs, two separators
      expect(last_response.body).to include('data-keys-back="/jobs?per=10&sort=command&dir=desc"',
                                            "Back to packages")
      expect(last_response.body).to match(/turbo-stream-source src="[^"]*back=%2Fjobs/) # the stream keeps it
    end

    it "goes back to the plain list for a back that is not one of its own" do
      get "/jobs/ab12", back: "https://evil.example/"
      expect(crumbs).to include('href="/jobs"')
      expect(crumbs).not_to include("evil")
    end

    it "keeps one line on a phone: the crumbs before the last truncate, the last keeps most of it" do
      get "/jobs/ab12"
      expect(crumbs).to include("flex-nowrap", "min-w-0 shrink", "block truncate", "max-w-[70%] shrink-0")
    end
  end
end
