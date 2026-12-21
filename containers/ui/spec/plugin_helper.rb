# frozen_string_literal: true

# A ui plugin's specs (core/containers/ui, anfs-skck): `require "plugin_helper"` in the plugin's
# spec/, and run them with the ui's bundle: bin/plugin-spec <plugin dir> (the ui's dev image, the
# plugin mounted), as the ui's own specs run. It gives:
#
#   plugin_app(dir) { |argv| ... }           a rack-test app with the plugin loaded, its reads
#                                             answered by a FakeAPI (the toolkit API's side): the
#                                             block gets the request's run argv and returns the
#                                             data, or a Hash with "exit"/"error" for a failure
#   fixture(path)                             a JSON file under the plugin's spec/fixtures, parsed
#   plugin_jobs                               what its writes started: [{argv:, subject:, verb:}]
#   write(path, params, method: :patch)       PATCH (or :post, :delete) <path> as a same-origin form
#                                             from this machine, with the session's CSRF token
#   csrf_token                                that token (the plugin's first page's meta)
#
# The ui's own reads (a space's page: wsm show, where a plugin's space_section renders) go to the
# same FakeAPI.
#
# The fixtures are the tool's real --json output (recorded), so the plugin and the tool stay in
# step: the tool's own tests hold the shape.
require_relative "spec_helper"

module PluginHelper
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

  def self.included(base)
    base.include Rack::Test::Methods
    base.after { @plugin_api&.close }
  end

  def plugin_jobs = (@plugin_jobs ||= RecordingJobs.new)

  # The app with the plugin in dir loaded; reads go through a FakeAPI the block answers
  def plugin_app(dir, &answer)
    # the block's answer is the data; one with an exit (a failed run: "exit", "error") is the error
    @plugin_api = FakeAPI.new do |request, reply|
      argv = FakeAPI.rpc_argv(request)
      data = answer.call(argv)
      failed = data.is_a?(Hash) && data.key?("exit")
      reply.call(failed ? FakeAPI.rpc_exit(data["exit"], data["error"].to_s, argv) : FakeAPI.rpc_ok(data))
    end
    cli = Anfs::CLI.new(rpc: Anfs::RPC.new(@plugin_api.url))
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

  # The app's class, for its opts (ui.opts[:local_only] = false)
  def ui = @ui || raise("call plugin_app(dir) { |argv| ... } first")

  def app = ui.app

  # A JSON fixture of the plugin's spec (spec/fixtures/<path>)
  def fixture(path, dir: plugin_spec_dir) = JSON.parse(File.read(File.join(dir, "fixtures", path)))

  def plugin_spec_dir = File.dirname(caller_locations.find { it.path.end_with?("_spec.rb") }.path)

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
