# frozen_string_literal: true

# A ui plugin's tests (core/containers/ui, anfs-skck): `require "plugin_helper"` in the plugin's
# test/, a class of PluginTest, and run them with the ui's bundle: bin/plugin-test <plugin dir>
# (the ui's dev image, the plugin mounted), as the ui's own tests run. It gives:
#
#   plugin_app(dir) { |method, params| ... }  a rack-test app with the plugin loaded, its reads
#                                             answered by FakeTools (the ui's seam to the tools,
#                                             over the SDK): the block gets each read's method and
#                                             params (string keys) and returns the data, or a Hash
#                                             with "exit"/"error" for a failure
#   fixture(path)                             a JSON file under the plugin's test/fixtures, parsed
#   plugin_jobs                               what its writes started: [{request:, subject:, verb:}]
#                                             (request: an Anfs::Request, its method and params);
#                                             plugin_jobs[id] each job (an Anfs::Jobs::Job, running:
#                                             a test sets its status and output to end it)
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

  # The methods anfsd keeps by store version: rpc.discover's "x-anfs-cache": "store", the commands
  # core's AGENTS.md names declared `cli_cmd --cache store` (the ui never keeps them)
  KEPT_BY_VERSION = %w[wim.count wim.graph.show wim.type.show dsm.count
                       dsm.question.list dsm.record.list dsm.record.show dsm.record.resolve].freeze

  # Records the jobs an action starts, in place of Anfs::Jobs (nothing runs): each one running, its
  # id feed, feed2, ..., its key its owner's
  class RecordingJobs
    attr_reader :started, :all

    def initialize
      @started = []
      @all = []
    end

    def [](id) = @all.find { it.id == id }

    # The newest job for each subject of a key (Anfs::Jobs#latest)
    def latest(key) = @all.reverse.select { it.key == key }.to_h { [it.subject, it] }

    # A kind's row action (a plugin's kind: pcm's containers), recorded as start_call records
    def start(kind, verb, subject) = start_call(owner: kind, request: kind.action_call(verb, subject), subject:, verb:)

    def start_call(request:, subject:, verb:, owner: nil)
      @started << { request:, subject:, verb: }
      id = @all.empty? ? "feed" : "feed#{@all.size + 1}"
      job = Anfs::Jobs::Job.new(id, owner&.key || "plugin", subject, verb, request.words, "running", nil, [],
                                Time.now, nil, request)
      @all.unshift(job)
      job
    end
  end

  def plugin_jobs = (@plugin_jobs ||= RecordingJobs.new)

  # The app with the plugin in dir loaded (also: other plugins' dirs after it, a test's own); its
  # reads are the block's answers
  def plugin_app(dir, also: [], &answer)
    # the block's answer is the data; one with an exit (a failed run: "exit", "error") is the error,
    # with "code" the API's error of that code (-32601: the method is not there)
    @plugin_tools = FakeTools.new do |method, params|
      data = answer.call(method, params)
      failed = data.is_a?(Hash) && data.key?("exit")
      next data unless failed

      FakeTools.failure(data["error"].to_s, exit: data["exit"], command: method.split("."), code: data["code"])
    end
    # what anfsd keeps by store version is never kept by the ui (Anfs::KeptByVersion), as on a ui
    # whose API is anfsd's socket
    rpc = Anfs::KeptByVersion.install(@plugin_tools, methods: KEPT_BY_VERSION)
    plugins = Anfs::Plugins.new([dir, *also].map { File.expand_path(it) }, rpc:)
    raise "plugin did not load: #{plugins.failures.map(&:error).join("; ")}" unless plugins.failures.empty?

    jobs = plugin_jobs
    @ui = Class.new(App) do
      opts.merge!(plugins:, jobs:, rpc:, store: store_with({}), local_only: true)
      plugins.mount(self)
    end
    header "Host", "localhost"
    @ui
  end

  # What the plugin's pages read, each [method, params]
  def plugin_reads = @plugin_tools.reads

  # The app's class, for its opts (ui.opts[:local_only] = false)
  def ui = @ui || raise("call plugin_app(dir) { |method, params| ... } first")

  def app = ui.app

  # A JSON fixture of the plugin's test (test/fixtures/<path>)
  def fixture(path, dir: plugin_test_dir) = JSON.parse(File.read(File.join(dir, "fixtures", path)))

  def plugin_test_dir = File.dirname(caller_locations.find { it.path.end_with?("_test.rb") }.path)

  # The session's CSRF token, as a page gives it (its <meta name="csrf-token">: Turbo sends it)
  def csrf_token(page = Anfs.place(nil, ui.opts[:plugins].first.home))
    get page
    last_response.body[/<meta name="csrf-token" content="([^"]+)"/, 1] or raise "no csrf-token on #{page}"
  end

  def write(path, params, method: :patch, token: csrf_token)
    custom_request(method.to_s.upcase, path, params,
                   { "HTTP_ORIGIN" => "http://localhost", "HTTP_X_CSRF_TOKEN" => token })
  end
end
