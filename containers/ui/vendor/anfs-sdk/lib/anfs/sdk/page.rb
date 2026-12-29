# frozen_string_literal: true

module Anfs
  module SDK
    # One page of a list (anfs-gptfs Q18): what a list method returns when it is given limit, after
    # or offset (core's table.sh, PAGES; the schema's components.schemas.Page). rows are the list's
    # rows, typed as the unpaged list's are; total the rows the filters match (every page's); offset
    # the rows before this one (nil after a cursor); next_cursor the next page's after (nil on the
    # last page). A page is its rows (Enumerable), and pages on: next_page, each_page.
    #
    #   page = anfs.wim.item.list(store:, state: "ready", limit: 50, offset: 100)   # a ui's page 3
    #   page.rows.map(&:id); page.total; page.offset
    #   anfs.wim.item.list(store:, limit: 200).each_page { |p| p.each { ... } }      # an agent's, by cursor
    Page = Data.define(:rows, :total, :offset, :next_cursor) do
      include Enumerable

      # A page from the wire ({"rows" => [...], "total" => N, ...}), its rows each through
      # <row> (a result class's from; none: as they are), and how the next is read (a block given
      # the next page's cursor); anything else as it is
      def self.from(value, row: nil, &fetch)
        return value unless page?(value)

        rows = Array(value["rows"]).map { row ? row.from(it) : Result.frozen(it) }.freeze
        new(rows:, total: value["total"], offset: value["offset"], next_cursor: value["next_cursor"], fetch:)
      end

      # fetch: the next page's reader, given its cursor (none: next_page cannot read it)
      def initialize(rows:, total: nil, offset: nil, next_cursor: nil, fetch: nil)
        @fetch = fetch
        super(rows:, total:, offset:, next_cursor:)
      end

      # Whether a list's result is a page: an object with rows
      def self.page?(value) = value.is_a?(Hash) && value.key?("rows") && value["rows"].is_a?(Array)

      def each(&) = rows.each(&)
      def size = rows.size
      def empty? = rows.empty?

      # Whether there are more after it
      def more? = !next_cursor.nil?

      # The next page (the same call, after this one's cursor), nil on the last
      def next_page
        return unless more?
        raise ArgumentError, "this page does not know its call: page it with next_cursor" unless @fetch

        @fetch.call(next_cursor)
      end

      # This page, then each after it, to the last; an Enumerator without a block
      def each_page
        return enum_for(:each_page) unless block_given?

        page = self
        while page
          yield page
          page = page.next_page
        end
        self
      end

      # Its fields as plain JSON-shaped Ruby (rows' to_h)
      def to_h = { rows: Result.plain(rows), total:, offset:, next_cursor: }
    end
  end
end
