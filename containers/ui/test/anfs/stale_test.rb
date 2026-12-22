# frozen_string_literal: true

require "test_helper"
require "fileutils"

class StaleTest < UiTest
  def setup
    @root = Dir.mktmpdir
    FileUtils.mkdir_p(File.join(@root, "lib/anfs"))
    File.write(File.join(@root, "container.yml"), "version: 0.12.0\n")
    File.write(File.join(@root, "app.rb"), "# app\n")
    File.write(File.join(@root, "lib/anfs/store.rb"), "# store\n")
    @now = [100.0]
    @stale = Anfs::Stale.new(root: @root, every: 2, clock: -> { @now[0] })
  end

  def teardown = FileUtils.rm_rf(@root)

  def later = @now[0] += 5

  test "says nothing while the code on disk is what it started with" do
    later
    assert_nil @stale.message
    assert_equal "0.12.0", @stale.started_version
  end

  test "says to restart when a new lib/ file is there (anfs-30d7: Anfs::Back), with the versions" do
    File.write(File.join(@root, "lib/anfs/back.rb"), "# back\n")
    File.write(File.join(@root, "container.yml"), "version: 0.13.0\n")
    later
    assert_equal "anfs-ui 0.13.0 is on disk, 0.12.0 is running: restart it (pcm down ui && pcm up ui) to run it",
                 @stale.message
  end

  test "says so for a changed file with the version unchanged; views/ are not its business" do
    FileUtils.mkdir_p(File.join(@root, "views"))
    File.write(File.join(@root, "views/x.rb"), "# a view\n")
    later
    assert_nil @stale.message
    File.write(File.join(@root, "app.rb"), "# app, edited\n")
    later
    assert @stale.message.start_with?("anfs-ui's code changed on disk since it started: restart it")
  end

  test "reads the disk at most every few seconds" do
    later
    assert_nil @stale.message
    File.write(File.join(@root, "lib/anfs/back.rb"), "# back\n")
    @now[0] += 1
    assert_nil @stale.message
    later
    refute_nil @stale.message
  end
end

class StalePagesTest < AppTest
  FakeStale = Struct.new(:message)

  def app
    stale = FakeStale.new("anfs-ui 0.13.0 is on disk, 0.12.0 is running: restart it")
    @app ||= Class.new(App) { opts[:stale] = stale }.app
  end

  def setup = header("Host", "localhost")

  test "puts what Anfs::Stale says on every page" do
    get "/admin"
    assert_has last_response.body, 'class="stale', "anfs-ui 0.13.0 is on disk, 0.12.0 is running"
    get "/admin/events"
    assert_has last_response.body, "anfs-ui 0.13.0 is on disk"
  end
end
