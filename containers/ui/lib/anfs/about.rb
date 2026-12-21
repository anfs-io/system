# frozen_string_literal: true

require "yaml"

module Anfs
  # What the About popover says (Views::About, anfs-dcp1f): the anfs running here, as macOS's About
  # says it. anfs is released in lockstep (anfs-lje1i): one version for core, runtime and the event
  # spec, core's release definition's (releases/anfs/release.yml, core/vrm's: 0.50.0, or
  # 0.51.0-dev.N on main). Read through the toolkit API's
  # anfs.version (`anfs rpc`: release, and tools.anfsd), else on the host from the installed
  # core and ANFS_BIN's anfsd. The ui's is the version this process started with (Anfs::Stale).
  #
  # The docs are the Resource hub's: read from the installed core (compose.yml mounts its docs/),
  # so they are the running version's. The release definition beside the docs directory (on the
  # host: the checkout's own) is read too, and a version that differs from the running one is said.
  #
  # Read at most every `every` seconds: the popover asks for it when it opens (a lazy frame), and a
  # page never waits on it.
  class About
    Versions = Data.define(:release, :docs, :ui, :anfsd, :whats_new) do
      def docs_differ? = !docs.nil? && !release.nil? && docs != release
    end

    # The page that says what a release brings (core/docs releases/<major>-<minor>.md)
    WHATS_NEW = %r{\Areleases/(\d+)-(\d+)\z}

    def initialize(rpc: RPC.from_env, resources: nil, ui_version: nil, every: 60, # rubocop:disable Metrics/ParameterLists
                   sources: ENV.fetch("ANFS_SOURCES_HOME") { File.expand_path("~/.local/share/anfs/sources") },
                   bin_dir: ENV.fetch("ANFS_BIN", File.expand_path("~/.local/bin")),
                   clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) })
      @rpc = rpc
      @resources = resources
      @ui = ui_version
      @every = every
      @sources = sources
      @bin_dir = bin_dir
      @clock = clock
      @mutex = Mutex.new
      @read_at = nil
      @versions = nil
    end

    def current
      @mutex.synchronize do
        now = @clock.call
        if @versions.nil? || now - @read_at >= @every
          @versions = read
          @read_at = now
        end
        @versions
      end
    end

    # The What's new page for a release (its major.minor: 0.51.0-dev.3 is 0.51's), else the newest
    # one the docs have below it; nil when they have none. [slug, "0.50"]
    def self.whats_new(release, slugs)
      pages = slugs.grep(WHATS_NEW).map { [minor_of(it.delete_prefix("releases/").tr("-", ".")), it] }.sort
      return if pages.empty?

      want = minor_of(release) || pages.last[0]
      key, slug = pages.reverse.find { |v, _| (v <=> want) <= 0 } || pages.last
      [slug, key.join(".")]
    end

    # [major, minor] of a version (0.51.0-dev.3: [0, 51]), or nil
    def self.minor_of(version)
      m = /\A(\d+)\.(\d+)/.match(version.to_s)
      m && [m[1].to_i, m[2].to_i]
    end

    # Where core's release definition is, in a core checkout <dir>
    def self.release_file(dir) = File.join(dir, "releases", "anfs", "release.yml")

    # The version a release definition says, or nil
    def self.release_of(file)
      return unless File.file?(file)

      YAML.safe_load_file(file)&.fetch("version", nil)&.to_s
    rescue StandardError
      nil
    end

    private

    def read
      release, anfsd = @rpc ? remote : local
      Versions.new(release:, docs: docs_version || release, ui: ui_version, anfsd:,
                   whats_new: self.class.whats_new(release, doc_slugs))
    end

    def remote
      answer = @rpc.call("anfs.version").result || {}
      [answer["release"]&.to_s, answer.dig("tools", "anfsd")&.to_s]
    rescue StandardError
      [nil, nil]
    end

    def local
      [self.class.release_of(self.class.release_file(File.join(@sources, "core"))), local_anfsd]
    end

    def local_anfsd
      path = File.join(@bin_dir, "anfsd")
      return unless File.executable?(path)

      out = IO.popen([path, "version"], err: File::NULL, &:read).to_s.strip
      out.empty? ? nil : out.split.last
    rescue SystemCallError
      nil
    end

    # The release definition beside the docs directory, when it is there (the host's checkout); nil in the
    # container, which mounts docs/ alone: they are the installed core's, the running version
    def docs_version
      return unless @resources&.available?

      self.class.release_of(self.class.release_file(File.dirname(@resources.dir)))
    end

    def ui_version = @ui.respond_to?(:call) ? @ui.call : @ui

    def doc_slugs = @resources&.available? ? @resources.all.map(&:slug) : []
  end
end
