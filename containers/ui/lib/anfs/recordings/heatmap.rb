# frozen_string_literal: true

module Anfs
  class Recordings
    # A heat map's cell, in CSS pixels
    CELL = 8

    # The viewport widths a page's heat map is drawn for: the ui's own breakpoints (the phone's tab
    # bar under 640 px; the rail from 1024 px, with room for the list's panes)
    Bucket = Data.define(:key, :label, :range)
    BUCKETS = [Bucket.new(key: "phone", label: "Phone, under 640 px", range: 0...640),
               Bucket.new(key: "tablet", label: "Tablet, 640 to 1023 px", range: 640...1024),
               Bucket.new(key: "desktop", label: "Desktop, 1024 px and wider", range: 1024..)].freeze

    def self.bucket_of(width) = BUCKETS.find { it.range.cover?(width.to_i) } || BUCKETS.last
    def self.bucket(key) = BUCKETS.find { it.key == key }

    # The width a heat map is asked for (its key), else the first of those it was seen at
    def self.bucket_for(key, seen) = bucket(key.to_s) || bucket(seen.first) || BUCKETS.last

    # A page's heat map at a width (a Bucket), from every recording: its cells, [x, y, clicks, dwell
    # ms] (CELL px each, at the page's coordinates), and the latest visit to draw them over (its
    # recording's id and the Visit)
    class Heatmap
      def initialize(path, bucket)
        @path = path
        @bucket = bucket
        @cells = Hash.new { |h, k| h[k] = [0, 0] }
        @backdrop = nil
      end

      # summaries: Recordings#list's; the block a recording's points
      def add(summaries)
        summaries.each do |summary|
          yield(summary.id).each { count(it) }
          summary.visits.each { backdrop(summary.id, it) }
        end
        self
      end

      def to_h
        { cells: @cells.map { |(col, row), (clicks, dwell)| [col * CELL, row * CELL, clicks, dwell] },
          backdrop: @backdrop }
      end

      private

      def count(point)
        return unless point.path == @path && point.bucket == @bucket.key

        cell = @cells[[point.x / CELL, point.y / CELL]]
        cell[0] += 1 if point.click
        cell[1] += point.dwell
      end

      def backdrop(id, visit)
        return unless visit.path == @path && visit.bucket == @bucket
        return if @backdrop && @backdrop[:visit].start >= visit.start

        @backdrop = { id:, visit: }
      end
    end
  end
end
