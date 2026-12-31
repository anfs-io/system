# frozen_string_literal: true

require "uri"

module Anfs
  class Recordings
    # rrweb's event types and incremental sources, as its EventType and IncrementalSource number them
    FULL_SNAPSHOT = 2
    INCREMENTAL = 3
    META = 4
    MOUSE_MOVE = 1
    MOUSE_INTERACTION = 2
    SCROLL = 3
    VIEWPORT_RESIZE = 4
    TOUCH_MOVE = 6
    # MouseInteractions: Click, TouchStart
    CLICKS = [2, 7].freeze
    # The longest a pointer at rest counts as dwelling there (a person who left the desk)
    DWELL_CAP = 3000

    # A recording's events read into its visits and its pointer's points
    class Reader
      def initialize(id, events, bytes)
        @id = id
        @events = self.class.sorted(events)
        @bytes = bytes
        @visits = []
        @points = []
        @moves = []
      end

      # rrweb's events in time order (a batch sent late, at a page's close, is in order again)
      def self.sorted(events) = events.sort_by.with_index { |event, i| [event["timestamp"].to_f, i] }

      def call
        @events.each_with_index { |event, index| read(event, index) }
        close_visit(@events.last&.dig("timestamp").to_i)
        first = @events.first&.dig("timestamp").to_i
        last = @events.last&.dig("timestamp").to_i
        { events: @events, points: @points,
          summary: Summary.new(id: @id, start: first, finish: last, visits: @visits, events: @events.size,
                               bytes: @bytes) }
      end

      private

      def read(event, index)
        data = event["data"].is_a?(Hash) ? event["data"] : {}
        case event["type"]
        when META then meta(event, data, index)
        when FULL_SNAPSHOT then full_snapshot(data)
        when INCREMENTAL then incremental(event, data) if @visit
        end
      end

      def meta(event, data, index)
        close_visit(event["timestamp"].to_i)
        href = data["href"].to_s
        @visit = { path: path_of(href), href:, start: event["timestamp"].to_i, width: data["width"].to_i,
                   height: data["height"].to_i, index: }
        @scroll = [0, 0]
      end

      def full_snapshot(data)
        @document = data.dig("node", "id")
        offset = data["initialOffset"] || {}
        @scroll = [offset["left"].to_i, offset["top"].to_i]
      end

      def incremental(event, data)
        case data["source"]
        when MOUSE_MOVE, TOUCH_MOVE then moves(event, data)
        when MOUSE_INTERACTION then click(data)
        when SCROLL then @scroll = [data["x"].to_i, data["y"].to_i] if data["id"] == @document
        when VIEWPORT_RESIZE then @visit[:width] = data["width"].to_i
        end
      end

      def moves(event, data)
        at = event["timestamp"].to_i
        Array(data["positions"]).grep(Hash).each do |pos|
          left, top = page_xy(pos)
          @moves << [at + pos["timeOffset"].to_i, left, top]
        end
      end

      # A viewport's position at the page's coordinates (the document's scroll added)
      def page_xy(pos) = [pos["x"].to_i + @scroll[0], pos["y"].to_i + @scroll[1]]

      def click(data)
        return unless CLICKS.include?(data["type"]) && data["x"] && data["y"]

        point(*page_xy(data), click: true, dwell: 0)
      end

      # A visit ends where the next begins (or the recording does): its pointer's rests become dwell
      def close_visit(finish)
        return unless @visit

        moves = @moves.sort_by(&:first)
        moves.each_with_index do |(time, left, top), i|
          upto = moves[i + 1]&.first || finish
          point(left, top, click: false, dwell: (upto - time).clamp(0, DWELL_CAP))
        end
        @visits << Visit.new(**@visit, finish: [finish, @visit[:start]].max)
        @visit = nil
        @moves = []
      end

      def point(left, top, click:, dwell:)
        @points << Point.new(path: @visit[:path], bucket: Recordings.bucket_of(@visit[:width]).key,
                             x: [left, 0].max, y: [top, 0].max, click:, dwell:)
      end

      # A page's path, without its query or fragment ("/" for none)
      def path_of(href)
        path = URI.parse(href).path.to_s
        path.empty? ? "/" : path
      rescue URI::InvalidURIError
        "/"
      end
    end
  end
end
