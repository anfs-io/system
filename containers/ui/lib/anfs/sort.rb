# frozen_string_literal: true

require "uri"

module Anfs
  # A list's order, chosen by a header (anfs-6vcb): ?sort=<column>&dir=asc|desc in the query string,
  # applied to the whole list on the server, before Anfs::Pager pages it, so page 2 continues page 1.
  # A column is declared once (its key, label, type and how to read a row's value); only a declared
  # key is read. Values compare by type: numbers as numbers, versions as versions (0.10.0 after
  # 0.9.0), times by time, text without case and naturally (item2 before item10); blanks are last
  # either way, and ties keep the order the rows came in (the list's own: sort them by the tie-break
  # first). A column's first click is ascending, a time's descending (the newest first); the sorted
  # column's next click turns it the other way. The default (nil: the list's own order) is left out
  # of links.
  #
  #   sort = Anfs::Sort.new(columns, params: request.GET, default: %w[priority asc])
  #   rows = sort.apply(rows)
  #   sort.href("/items", request.GET, "title") # => "/items?sort=title&dir=asc"
  class Sort
    SORT_KEY = "sort"
    DIR_KEY = "dir"
    DIRS = %w[asc desc].freeze
    TYPES = %w[number version time text].freeze
    # What a cell shows when there is nothing: after the rest, either way
    BLANKS = ["", "-", "–", "—", "·"].freeze
    VERSION = /\Av?\d+(\.\d+)+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?\z/
    TIME = /\A\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})?)?\z/
    # The page is not kept by a sort's link: a new order starts at page 1
    DROPPED = %w[page show].freeze

    # type: one of TYPES, nil to tell from the values; value: ->(row) { what it sorts by }
    Column = Data.define(:key, :label, :type, :value) do
      def initialize(key:, label:, value:, type: nil)
        raise ArgumentError, "sort type #{type}" unless type.nil? || TYPES.include?(type)

        super
      end

      # A time's first click is the newest first; anything else's A to Z
      def first = type == "time" ? "desc" : "asc"
    end

    attr_reader :columns, :key, :dir, :default

    # columns: [Column]; params: the page's query (string keys); default: [key, dir], nil for the
    # list's own order
    def initialize(columns, params:, default: nil)
      @columns = columns.to_h { [it.key, it] }
      @default = default
      @key, @dir = asked(params.to_h) || default
    end

    def chosen? = !@key.nil?
    def column = @columns[@key]

    # A header's aria-sort: its direction when it is the sorted column, nil otherwise
    def aria(key)
      return unless key == @key

      @dir == "asc" ? "ascending" : "descending"
    end

    # What a click on key asks for: the other way when it is the sorted column, else its first
    def next_dir(key)
      return @columns.fetch(key).first unless key == @key

      @dir == "asc" ? "desc" : "asc"
    end

    # The query a choice of order puts in a link: sort and dir, or nothing for the default
    def pairs(key = @key, dir = @dir)
      return [] if key.nil? || [key, dir] == default

      [[SORT_KEY, key], [DIR_KEY, dir]]
    end

    # params with this order changed to key's next (or dir), the page dropped: a link's query
    def query(params, key, dir = next_dir(key))
      kept = params.to_h.transform_keys(&:to_s).except(SORT_KEY, DIR_KEY, *DROPPED)
      kept.flat_map { |name, values| Array(values).map { [name, it] } } + pairs(key, dir)
    end

    def href(path, params, key, dir = next_dir(key))
      pairs = query(params, key, dir)
      pairs.empty? ? path : "#{path}?#{URI.encode_www_form(pairs)}"
    end

    # The rows in this order (all of them: page after), stable; the rows as given when none is chosen
    def apply(rows)
      return rows unless (column = self.column)

      keyed(rows.map { column.value.call(it) }, column.type).sort { |a, b| compare(a, b) }.map { rows[it.last] }
    end

    class << self
      def blank?(value) = value.nil? || BLANKS.include?(text(value).strip)

      # A column's type from its values, when it names none: whole numbers, versions, ISO times, else text
      def detect(values)
        present = values.reject { blank?(it) }.map { text(it).strip }
        return "text" if present.empty?
        return "number" if present.all? { it.match?(/\A-?\d+\z/) }
        return "version" if present.all? { it.match?(VERSION) }
        return "time" if present.all? { it.match?(TIME) }

        "text"
      end

      # What a value sorts by, for its type: a pair whose first says whether it is of the type (those
      # that are go first), so a column's odd values sort after the rest, by their text
      def key(value, type)
        case type
        when "number" then numeric(value)
        when "version" then version(value)
        when "time" then [0, value.is_a?(Time) ? value.utc.iso8601(6) : text(value).strip]
        else [0, natural(value)]
        end
      end

      def text(value) = value.is_a?(Array) ? value.join(", ") : value.to_s

      private

      def numeric(value)
        number = Float(text(value).strip, exception: false)
        number ? [0, number] : [1, natural(value)]
      end

      # 1.2.10 after 1.2.9; a pre-release before its release (1.0.0-rc1 before 1.0.0); build metadata
      # ignored
      def version(value)
        string = text(value).strip
        return [1, natural(value)] unless string.match?(VERSION)

        [0, Gem::Version.new(string.delete_prefix("v").split("+").first)]
      end

      # Without case, digits as numbers: item2 before item10
      def natural(value)
        text(value).downcase.scan(/\d+|\D+/).map { it.match?(/\A\d/) ? [0, it.to_i] : [1, it] }
      end
    end

    private

    # [blank, key, index] per value: what compare reads
    def keyed(values, type)
      type ||= self.class.detect(values)
      values.each_with_index.map { |value, index| [self.class.blank?(value), self.class.key(value, type), index] }
    end

    # [key, dir] from the query: a declared column, its direction (else the column's first); nil else
    def asked(params)
      key = Array(params[SORT_KEY]).last.to_s
      return unless @columns.key?(key)

      dir = Array(params[DIR_KEY]).last.to_s
      [key, DIRS.include?(dir) ? dir : @columns[key].first]
    end

    # Blanks last either way; then by value, this direction; ties in the order given
    def compare((blank_a, a, i), (blank_b, b, j))
      return blank_a ? 1 : -1 if blank_a != blank_b

      value = blank_a ? 0 : (a <=> b).to_i
      (@dir == "desc" ? -value : value).nonzero? || (i <=> j)
    end
  end
end
