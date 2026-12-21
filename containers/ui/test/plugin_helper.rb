# frozen_string_literal: true

# A ui plugin's tests (core/containers/ui, anfs-skck): `require "plugin_helper"` in the plugin's
# test/, a class of PluginTest, and run them with the ui's bundle: bin/plugin-test <plugin dir>
# (the ui's dev image, the plugin mounted), as the ui's own tests run. It gives:
#
#   plugin_app(dir) { |argv| ... }           a rack-test app with the plugin loaded, its reads
#                                             answered by FakeTools (the ui's seam to the tools):
#                                             the block gets each read's argv and returns the
#                                             data, or a Hash with "exit"/"error" for a failure
#   fixture(path)                             a JSON file under the plugin's test/fixtures, parsed
#   plugin_jobs                               what its writes started: [{argv:, subject:, verb:}]
#   write(path, params, method: :patch)       PATCH (or :post, :delete) <path> as a same-origin form
#                                             from this machine, with the session's CSRF token
#   csrf_token                                that token (the plugin's first page's meta)
#
# The ui's own reads (a space's page: wsm show, where a plugin's space_section renders) go to the
# same FakeTools.
#
# The fixtures are the tool's real --json output (recorded), so the plugin and the tool stay in
# step: the tool's own tests hold the shape.
require_relative "test_helper"

class PluginTest < UiTest
  include Rack::Test::Methods

  # Records the jobs an action starts, in place of Anfs::Jobs (nothing runs)
  class RecordingJobs
    attr_reader :started

    def initialize = @started = []
    def latest(_key) = {}
    def all = []
    def [](_id) = nil

    def command(argv:, subject:, verb:, **)
      @started << { argv:, subject:, verb: }
      Anfs::Jobs::Job.new("feed", "plugin", subject, verb, argv, "running", nil, [], Time.now)
    end
  end

  def plugin_jobs = (@plugin_jobs ||= RecordingJobs.new)

  # The app with the plugin in dir loaded; its reads are the block's answers
  def plugin_app(dir, &answer)
    # the block's answer is the data; one with an exit (a failed run: "exit", "error") is the error
    @plugin_tools = FakeTools.new do |argv|
      data = answer.call(argv)
      failed = data.is_a?(Hash) && data.key?("exit")
      failed ? FakeTools.failure(data["error"].to_s, exit: data["exit"], command: argv) : data
    end
    cli = @plugin_tools
    plugins = Anfs::Plugins.new([File.expand_path(dir)], cli:)
    raise "plugin did not load: #{plugins.failures.map(&:error).join("; ")}" unless plugins.failures.empty?

    jobs = plugin_jobs
    @ui = Class.new(App) do
      opts.merge!(plugins:, jobs:, cli:, store: store_with({}), local_only: true)
      plugins.mount(self)
    end
    header "Host", "localhost"
    @ui
  end

  # What the plugin's pages read, each an argv
  def plugin_reads = @plugin_tools.reads

  # The app's class, for its opts (ui.opts[:local_only] = false)
  def ui = @ui || raise("call plugin_app(dir) { |argv| ... } first")

  def app = ui.app

  # A JSON fixture of the plugin's test (test/fixtures/<path>)
  def fixture(path, dir: plugin_test_dir) = JSON.parse(File.read(File.join(dir, "fixtures", path)))

  def plugin_test_dir = File.dirname(caller_locations.find { it.path.end_with?("_test.rb") }.path)

  # The session's CSRF token, as a page gives it (its <meta name="csrf-token">: Turbo sends it)
  def csrf_token(page = ui.opts[:plugins].first.home)
    get page
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1] or raise "no csrf-token on #{page}"
  end

  def write(path, params, method: :patch, token: csrf_token)
    custom_request(method.to_s.upcase, path, params,
                   { "HTTP_ORIGIN" => "http://localhost", "HTTP_X_CSRF_TOKEN" => token })
  end
end
