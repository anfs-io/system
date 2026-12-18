# frozen_string_literal: true

require_relative "plugin_helper"

# Home's notice (anfs-nqwgb point 4): one at a time from the toolkit's state, by priority, a button
# to where it is dealt with, dismissed for the browser's session (public/notice.js; the cookie).
RSpec.describe Anfs::Notices do
  let(:store) { store_with }
  let(:bus) { Anfs::BusStatus::State.new(state: :unreachable, since: Time.now, detail: "nats", retry_at: nil) }
  let(:failed) do
    Anfs::Jobs::Job.new("ab12", "packages", "x", "install", %w[ppm install x], Anfs::Jobs::FAILED, 1, [], Time.now)
  end

  it "orders the failing checks first, then what waits, then a newer version" do
    waiting = Anfs::Notice.new(key: "items-waiting", text: "Waiting on you: 2 in Items", href: "/items", tone: :warn)
    notices = described_class.ordered(described_class.core(store:, bus:, jobs: [failed]) + [waiting])

    expect(notices.map(&:key)).to eq(%w[bus-down commands-failed items-waiting packages-outdated])
    expect(notices[1]).to have_attributes(text: "A command failed today: ppm install x", href: "/commands/ab12",
                                          button: "See the output", icon: :alert)
    expect(notices.last).to have_attributes(text: "A newer version of core/ppm is in its source",
                                            href: "/packages?q=status:outdated", icon: :update)
  end

  it "gives a notice a new id when it changes, so a dismissed one comes back" do
    one = Anfs::Notice.new(key: "Commands failed!", text: "1 failed", href: "/x")
    expect(one.id).to match(/\Acommands-failed--[0-9a-f]{8}\z/)
    expect(one.id).to eq(Anfs::Notice.new(key: "Commands failed!", text: "1 failed", href: "/x").id)
    expect(one.id).not_to eq(Anfs::Notice.new(key: "Commands failed!", text: "2 failed", href: "/x").id)
  end

  it "reads the dismissed ids from the cookie, and picks the first not dismissed" do
    notices = described_class.ordered(described_class.core(store:, bus:))
    dismissed = described_class.dismissed("#{notices.first.id}.<bad>")

    expect(dismissed).to eq([notices.first.id])
    expect(described_class.pick(notices, dismissed)).to eq(notices[1])
    expect(described_class.pick(notices, notices.map(&:id))).to be_nil
  end

  it "hides the notices not shown, over their flex (the hidden attribute alone loses to it)" do
    css = File.read(File.expand_path("../public/app.css", __dir__))
    expect(css).to include(".notice[hidden], .notices[hidden] { display: none; }")
  end

  describe "on Home" do
    include PluginHelper

    before { plugin_app(File.expand_path("fixtures/plugins/hello", __dir__)) { [] } }

    def app = @ui

    def notice_ids = last_response.body.scan(/data-notice-id="([^"]+)"/).flatten

    def shown = last_response.body[/<div role="status" class="notice [^>]*data-notice-id="([^"]+)"/, 1]

    it "shows the first, its button and its dismiss; a plugin's attention and its own notice follow" do
      get "/"

      body = last_response.body
      expect(body).to include('id="notice"', 'data-controller="notice"', 'data-action="notice#dismiss"')
      expect(body).to include("Waiting on you: 4 in Hello", ">Open<", "A new greeting is ready", ">Read it<")
      expect(notice_ids.size).to eq(2)
      expect(shown).to eq(notice_ids.first)
      expect(body.scan('<div role="status" hidden').size).to eq(1)
    end

    it "shows the next when the first is dismissed in the session, and none when all are" do
      get "/"
      first, second = notice_ids

      set_cookie "#{Anfs::Notices::COOKIE}=#{first}"
      get "/"
      expect(shown).to eq(second)

      set_cookie "#{Anfs::Notices::COOKIE}=#{first}.#{second}"
      get "/"
      expect(shown).to be_nil
      expect(last_response.body).to include('<div id="notice" class="notices" hidden')
    end
  end
end
