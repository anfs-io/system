# frozen_string_literal: true

require "fileutils"
require "tmpdir"

RSpec.describe Anfs::Stale do
  around do |example|
    Dir.mktmpdir do |dir|
      @root = dir
      FileUtils.mkdir_p(File.join(dir, "lib/anfs"))
      File.write(File.join(dir, "container.yml"), "version: 0.12.0\n")
      File.write(File.join(dir, "app.rb"), "# app\n")
      File.write(File.join(dir, "lib/anfs/store.rb"), "# store\n")
      example.run
    end
  end

  let(:now) { [100.0] }
  let(:stale) { described_class.new(root: @root, every: 2, clock: -> { now[0] }) }

  def later = now[0] += 5

  it "says nothing while the code on disk is what it started with" do
    stale
    later
    expect(stale.message).to be_nil
    expect(stale.started_version).to eq("0.12.0")
  end

  it "says to restart when a new lib/ file is there (anfs-30d7: Anfs::Back), with the versions" do
    stale
    File.write(File.join(@root, "lib/anfs/back.rb"), "# back\n")
    File.write(File.join(@root, "container.yml"), "version: 0.13.0\n")
    later
    expect(stale.message).to eq("anfs-ui 0.13.0 is on disk, 0.12.0 is running: " \
                                "restart it (pcm down ui && pcm up ui) to run it")
  end

  it "says so for a changed file with the version unchanged; views/ are not its business" do
    stale
    FileUtils.mkdir_p(File.join(@root, "views"))
    File.write(File.join(@root, "views/x.rb"), "# a view\n")
    later
    expect(stale.message).to be_nil
    File.write(File.join(@root, "app.rb"), "# app, edited\n")
    later
    expect(stale.message).to start_with("anfs-ui's code changed on disk since it started: restart it")
  end

  it "reads the disk at most every few seconds" do
    stale
    later
    expect(stale.message).to be_nil
    File.write(File.join(@root, "lib/anfs/back.rb"), "# back\n")
    now[0] += 1
    expect(stale.message).to be_nil
    later
    expect(stale.message).not_to be_nil
  end
end

RSpec.describe App do
  include Rack::Test::Methods

  let(:stale) { instance_double(Anfs::Stale, message: "anfs-ui 0.13.0 is on disk, 0.12.0 is running: restart it") }
  let(:app) do
    stale = self.stale
    Class.new(described_class) { opts[:stale] = stale }.app
  end

  before { header "Host", "localhost" }

  it "puts what Anfs::Stale says on every page" do
    get "/"
    expect(last_response.body).to include('class="stale', "anfs-ui 0.13.0 is on disk, 0.12.0 is running")
    get "/commands"
    expect(last_response.body).to include("anfs-ui 0.13.0 is on disk")
  end
end
