# frozen_string_literal: true

require "fileutils"
require "json"
require_relative "recordings/reader"
require_relative "recordings/heatmap"

module Anfs
  # Recordings (stencil, anfs-60csf): where a person's attention goes in the ui, kept on this
  # machine, with their consent. A browser that said yes (Recordings::Consent, a cookie) records its
  # tab with rrweb (public/vendor/rrweb: the DOM and its changes, the pointer, clicks and scrolls;
  # every input's text masked, a [data-sensitive] element, the CSRF token and hidden inputs blocked)
  # and posts its events in batches to /admin/recordings/<id>/events; each batch is one line of the
  # recording's file, <dir>/<id>.ndjson, under the ui's state (ANFS_UI_STATE_HOME/recordings, the
  # tool's state: `anfs path show tool`). Nothing leaves the machine. Read back, a recording is a
  # replay (rrweb's Replayer over its events) and its visits (a page, from its Meta event to the
  # next); every recording's visits of a page at a width make that page's heat map (Heatmap).
  #
  # ANFS_UI_RECORDING=0 turns it off entirely: no banner, no recorder, no page, every route a 404.
  class Recordings
    ID = /\h{16}/
    # The most one batch may be (a full snapshot of a long page is the largest), and one recording
    MAX_BATCH = 4 * 1024 * 1024
    MAX_FILE = 200 * 1024 * 1024
    # (rrweb's events read: Reader; the widths and a page's heat map: Heatmap)

    # One page seen in a recording: its path (no query: a list's filters are the same page), its
    # address as it was, when (ms since the epoch, rrweb's), the viewport, and where its events are
    # in the file (index: its Meta event's, among every event)
    Visit = Data.define(:path, :href, :start, :finish, :width, :height, :index) do
      def bucket = Recordings.bucket_of(width)
      def duration = finish - start
    end

    # A recording as the list shows it
    Summary = Data.define(:id, :start, :finish, :visits, :events, :bytes) do
      def duration = finish - start
      def started_at = Time.at(start / 1000.0)
      def pages = visits.map(&:path).uniq
    end

    # Where a pointer was: a page's coordinates (the viewport's plus the document's scroll), clicks
    # (a click or a touch) and dwell (ms the pointer rested there)
    Point = Data.define(:path, :bucket, :x, :y, :click, :dwell)

    # Is the feature on (ANFS_UI_RECORDING, default 1)
    def self.enabled?(env = ENV) = env.fetch("ANFS_UI_RECORDING", "1") != "0"

    # The recordings' directory: _ANFS_UI_RECORDINGS_DIR (anfs-ui __serve's: its state's), else the
    # tool's state as the paths register has it (ANFS_STATE_HOME/tools/anfs-ui, XDG's state)
    def self.default_dir(env = ENV)
      env.fetch("_ANFS_UI_RECORDINGS_DIR") do
        anfs = env["ANFS_STATE_HOME"].to_s
        if anfs.empty?
          state = env["XDG_STATE_HOME"].to_s
          anfs = File.join(state.empty? ? File.join(Dir.home, ".local/state") : state, "anfs")
        end
        File.join(anfs, "tools", "anfs-ui", "recordings")
      end
    end

    attr_reader :dir

    def initialize(dir: self.class.default_dir, enabled: self.class.enabled?)
      @dir = dir
      @enabled = enabled
      @mutex = Mutex.new
      @parsed = {}
    end

    def enabled? = @enabled

    def file(id) = File.join(@dir, "#{id}.ndjson")
    def exist?(id) = id.to_s.match?(/\A#{ID}\z/o) && File.file?(file(id))

    # Appends one batch (an Array of rrweb's events, each an object with a numeric type and
    # timestamp): the bytes written, nil when it is not one or the recording is full
    def append(id, events)
      return unless id.to_s.match?(/\A#{ID}\z/o) && valid?(events)

      line = "#{JSON.generate(events)}\n"
      @mutex.synchronize do
        FileUtils.mkdir_p(@dir, mode: 0o700)
        path = file(id)
        next if File.size?(path).to_i + line.bytesize > MAX_FILE

        File.open(path, File::WRONLY | File::APPEND | File::CREAT, 0o600) { it.write(line) }
      end
    end

    # The id deleted, nil for none
    def delete(id)
      return unless exist?(id)

      @mutex.synchronize do
        File.delete(file(id))
        @parsed.delete(id)
      end
      id
    end

    # Every recording, the latest first
    def list
      return [] unless File.directory?(@dir)

      ids = Dir[File.join(@dir, "*.ndjson")].map { File.basename(it, ".ndjson") }
      ids.filter_map { summary(it) }.sort_by { -it.start }
    end

    def summary(id) = (parsed(id)&.fetch(:summary) if exist?(id))

    # A recording's events, in order (from: a visit's index to the next visit's, for a heat map's
    # backdrop)
    # (read from its file each time: what is kept in memory is a recording's summary and points)
    def events(id, visit: nil)
      return [] unless (data = parsed(id))

      events = Reader.sorted(read_events(file(id)))
      return events unless visit

      visits = data[:summary].visits
      return [] unless (index = visits.index { it.index == visit })

      events[visit...(visits[index + 1]&.index || events.size)]
    end

    # The pages recorded, each with its visits (every recording's), the most visited first
    def pages
      pages = list.flat_map(&:visits).group_by(&:path).map do |path, visits|
        { path:, visits: visits.size, buckets: visits.map { it.bucket.key }.uniq }
      end
      pages.sort_by { [-it[:visits], it[:path]] }
    end

    # A page's heat map at a width (a Bucket): Heatmap#to_h
    def heatmap(path, bucket) = Heatmap.new(path, bucket).add(list) { points(it) }.to_h

    def points(id) = parsed(id)&.fetch(:points) || []

    private

    def valid?(events)
      events.is_a?(Array) && !events.empty? &&
        events.all? { it.is_a?(Hash) && it["type"].is_a?(Integer) && it["timestamp"].is_a?(Numeric) }
    end

    # A recording read once while its file is as it was (its size and time)
    def parsed(id)
      path = file(id)
      stat = File.stat(path)
      key = [stat.size, stat.mtime.to_f]
      cached = @mutex.synchronize { @parsed[id] }
      return cached[:data] if cached && cached[:key] == key

      read(id, path, stat.size).tap { |data| @mutex.synchronize { @parsed[id] = { key:, data: } } }
    rescue SystemCallError
      nil
    end

    def read(id, path, bytes) = Reader.new(id, read_events(path), bytes).call.except(:events)

    def read_events(path)
      File.foreach(path).flat_map do |line|
        batch = JSON.parse(line)
        batch.is_a?(Array) ? batch : []
      rescue JSON::ParserError
        []
      end
    end
  end
end
