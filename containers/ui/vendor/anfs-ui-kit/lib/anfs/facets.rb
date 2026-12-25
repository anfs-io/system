# frozen_string_literal: true

require "rack/utils"
require "uri"
require_relative "sort"
require_relative "pager"

module Anfs
  # A filtered list's model (anfs-8fdma): the base of Events' (Anfs::EventFilters) and a plugin's
  # (anfs/dsm's DsmUi::Filters), and of any list page (Views::ListPage). Each facet is
  # declared once; only declared params are read; every choice is in the GET query string, so a
  # filtered view is a link.
  #
  #   class SkillFilters < Anfs::Facets
  #     facet "status", "Status"                          # row.status; a value must be one the rows have
  #     facet "by", "By", value: ->(row) { row.by }, order: :count
  #     sorts SKILL_COLUMNS, default: %w[skill asc]       # Anfs::Sort over them (?sort=, ?dir=)
  #     def text(row) = "#{row.skill} #{row.how}".downcase # what q's words are looked for in
  #   end
  #
  #   filters = SkillFilters.parse(request.query_string, rows)
  #   filters.apply                       # the rows every facet and q match
  #   filters.choices(SkillFilters["status"]) # [[value, count]]: what each would show, the others held
  #   filters.choices(SkillFilters["status"], counted: false) # [[value, nil]]: no counting
  #   filters.only("/admin/skills", "status", "ok") # links, the rest of the view kept
  #   SkillFilters.except("source")       # inside a place that fixes the source: no such facet
  #
  # Every param is a filter, the search, the order, the page or the view, never where the list is
  # (anfs-ucuop): the path says that, and a list inside a place drops the facets it fixes (except).
  #
  # A facet's values are any of (repeated, or a comma list: status=ok,partial); not=<key> negates
  # it (none of them), as does a leading ^ (status=^ok); facets AND. q is words, each in the row's
  # text. none is the choice of a row with no value. A facet's value is a string or a list (tags):
  # a row matches when one of them is chosen. By default a value must be one the rows have (matched
  # without case, kept as the rows write it), anything else dropped, so nothing raw reaches a match
  # or a link; open: true takes any value (a cell's link to a subject the menu does not list).
  # sort and dir (Anfs::Sort over the declared columns) and per (Anfs::Pager's bounds) ride along;
  # page does not: a changed filter starts at page 1.
  #
  # A subclass adds its own: what else admits a row (admitted?: Events' time), what else its links
  # keep (link_order and a <name>_pairs method per part: Events' time and view, Items' project and
  # grouping), what Clear clears (cleared).
  class Facets
    # key: the param; value: ->(row) { a value or a list }; fixed: the values offered first, always
    # (state's, priority's), in their order; order: :name (every value the rows have, by name, none
    # last) or :count (the most frequent of what the others match first); open: any value taken
    Facet = Data.define(:key, :label, :value, :fixed, :order, :open)

    NONE = "none"
    QUERY_MAX = 200
    NOT_KEY = "not"
    QUERY_KEY = "q"
    ORDERS = %i[name count].freeze

    class << self
      # The declared facets, a subclass's after its parent's
      def facets = @facets ||= superclass.respond_to?(:facets) ? superclass.facets.dup : []

      def facet(key, label, value: ->(row) { row.public_send(key) }, fixed: nil, order: :name, open: false) # rubocop:disable Metrics/ParameterLists
        raise ArgumentError, "facet order #{order}" unless ORDERS.include?(order)

        facets << Facet.new(key:, label:, value:, fixed:, order:, open:)
        @by_key = nil
      end

      # A declared facet by its key (KeyError if none)
      def [](key) = (@by_key ||= facets.to_h { [it.key, it] }).fetch(key)

      def key?(key) = facets.any? { it.key == key }

      # The columns a header sorts by (Anfs::Sort), and the order when none is asked (nil: as given)
      def sorts(columns, default: nil)
        @sort_columns = columns
        @sort_default = default
      end

      def sort_columns = @sort_columns || (superclass.respond_to?(:sort_columns) ? superclass.sort_columns : [])
      def sort_default = @sort_default || (superclass.respond_to?(:sort_default) ? superclass.sort_default : nil)

      # The parts of a link's query, in order: each a <part>_pairs(changes) method
      def link_order = %i[facets query order per]

      # The view a query string asks for (one it cannot parse: no filter)
      def parse(query_string, records, **)
        raw = begin
          Rack::Utils.parse_query(query_string.to_s)
        rescue StandardError
          {}
        end
        new(records, raw, **)
      end

      # The page size asked for (?per=), within Anfs::Pager's bounds; nil: the default
      def per(params)
        Array(params[Pager::PER_KEY]).last.to_s[/\A\d{1,3}\z/]&.then { it.to_i.clamp(1, Pager::PER_MAX).to_s }
      end

      # A row's values for a facet: its own, or none
      def values(row, facet)
        values = Array(facet.value.call(row)).map(&:to_s).reject(&:empty?)
        values.empty? ? [NONE] : values
      end

      # path with the query pairs
      def link(path, pairs) = pairs.empty? ? path : "#{path}?#{URI.encode_www_form(pairs)}"
    end

    attr_reader :records, :selected, :negated, :query, :sort, :per, :params

    # records: the list's rows; params: the page's query (string keys)
    def initialize(records, params = {})
      @records = records
      @params = params.to_h.transform_keys(&:to_s)
      @known = {}
      @selected = {}
      @negated = []
      not_keys = words(NOT_KEY)
      facets.each { pick(it, words(it.key), not_keys) }
      read_view
    end

    def facets = self.class.facets

    # The rows the facets and the search match, in the list's order
    def apply = @apply ||= records.select { matches?(it) }

    # What the list shows (a subclass may leave some out: Items' history); its count's
    def shown = apply

    def matches?(row) = admitted?(row) && refused(row).empty?

    # The facets in use, in their declared order: [[facet, values]]
    def active = facets.filter_map { [it, @selected[it.key]] if @selected.key?(it.key) }

    # How many filters are in use (the Filters button's count): the facets, the search
    def in_use = active.size + (query.empty? ? 0 : 1)
    def any? = in_use.positive?
    def negated?(key) = @negated.include?(key)
    def selected?(key, value) = Array(@selected[key]).include?(value)

    private

    # The search, the order and the page size asked for
    def read_view
      @query = last(QUERY_KEY).to_s.strip[0, QUERY_MAX]
      @sort = Sort.new(self.class.sort_columns, params: @params, default: self.class.sort_default)
      @per = self.class.per(@params)
    end

    # What admits a row besides the facets: the search (a subclass adds its own: a time)
    def admitted?(row) = searched?(row)

    # What q's words are looked for in, lower case
    def text(row) = (row.respond_to?(:values) ? row.values.join(" ") : row.to_s).downcase

    def searched?(row)
      return true if query.empty?

      haystack = text(row)
      (@words ||= query.downcase.split).all? { haystack.include?(it) }
    end

    # The keys of the chosen facets a row does not match
    def refused(row)
      @selected.filter_map do |key, values|
        hit = self.class.values(row, self.class[key]).intersect?(values)
        key if negated?(key) ? hit : !hit
      end
    end

    # A param's values: repeated, or comma lists
    def words(key) = Array(@params[key]).flat_map { it.to_s.split(",") }.map(&:strip).reject(&:empty?)

    def last(key) = Array(@params[key]).last&.to_s

    # What of a facet was asked for (a leading ^, or not=<key>: none of them)
    def pick(facet, asked, not_keys)
      caret = asked.first&.start_with?("^")
      asked = accepted(facet, asked.map { it.delete_prefix("^") })
      return if asked.empty?

      @selected[facet.key] = asked
      @negated << facet.key if caret || not_keys.include?(facet.key)
    end

    # The values of a facet taken: an open one's as asked; else those the rows have (without case,
    # as the rows write them, in their order)
    def accepted(facet, asked)
      return asked.uniq if facet.open

      asked = asked.map(&:downcase)
      known(facet).select { asked.include?(it.downcase) }
    end
  end

  # A list inside a place (anfs-ucuop: routing is the path's)
  class Facets
    # The model inside a place whose path fixes some of its facets: those facets and their sort
    # columns gone, so no link sets them. An organisation's Spaces: SpaceFilters.except("source").
    # One class per set of keys.
    def self.except(*keys)
      keys = keys.map(&:to_s).sort
      (@except ||= {})[keys] ||= placed(keys)
    end

    def self.placed(keys)
      parent = self
      default = sort_default unless keys.include?(sort_default&.first.to_s)
      Class.new(self) do
        @facets = parent.facets.reject { keys.include?(it.key) }
        @sort_columns = parent.sort_columns.reject { keys.include?(it.key) }
        define_singleton_method(:sort_default) { default }
      end
    end
    private_class_method :placed
  end

  # Its choices and their counts
  class Facets
    # Every value the rows have for a facet: the fixed first, then by name, none last
    def known(facet)
      @known[facet.key] ||= begin
        seen = records.flat_map { self.class.values(it, facet) }.uniq
        order = facet.fixed ? facet.fixed | seen : seen.sort
        (order - [NONE]) + (order.include?(NONE) ? [NONE] : [])
      end
    end

    # A facet's choices with how many each would show, the others held: [[value, count]]. By name:
    # every value the rows have. By count: the most frequent of what the others match first, at
    # most max (nil: all), those chosen always. counted: false counts nothing (a page that shows no
    # counts: dsm's Items): [[value, nil]], every value the rows have in its known order, at most max
    # of a by-count facet's, those chosen always.
    def choices(facet, max: nil, counted: true)
      return uncounted(facet, max) unless counted

      counts = counts(facet)
      return known(facet).map { [it, counts.fetch(it, 0)] } if facet.order == :name

      top = counts.sort_by { |value, n| [-n, value] }.first(max || counts.size)
      top + chosen_beyond(facet, top.map(&:first)).map { [it, counts.fetch(it, 0)] }
    end

    # The chosen values of a facet not among those listed
    def chosen_beyond(facet, listed) = Array(@selected[facet.key]) - listed

    # Its choices with no count: no pass over the rows but the one that knows their values
    def uncounted(facet, max)
      listed = facet.order == :name || max.nil? ? known(facet) : known(facet).first(max)
      (listed + chosen_beyond(facet, listed)).map { [it, nil] }
    end

    # How many rows each value of a facet would show, the other facets (and the search) held:
    # {value => n}. One pass for every facet: a row every facet matches counts for each, one only
    # one facet refuses counts for that one.
    def counts(facet) = (@counts ||= tallies).fetch(facet.key)

    private

    def tallies
      tallies = facets.to_h { [it.key, Hash.new(0)] }
      records.each do |row|
        next unless admitted?(row)

        counted(row).each { |facet| self.class.values(row, facet).each { tallies[facet.key][it] += 1 } }
      end
      tallies
    end

    def counted(row)
      refused = refused(row)
      return facets if refused.empty?

      refused.size == 1 ? [self.class[refused.first]] : []
    end
  end

  # Its links: this view's path with the query changed, the rest of it kept
  class Facets
    def href(path, **) = self.class.link(path, pairs(**))

    # Only this value of a facet (a cell's link): the others kept
    def only(path, key, value) = href(path, selected: @selected.merge(key => [value]), negated: @negated - [key])

    def without(path, key) = href(path, selected: @selected.except(key))

    def toggled(path, key) = href(path, negated: negated?(key) ? @negated - [key] : @negated + [key])

    # A header's link: the order by key, its next direction
    def sorted(path, key) = href(path, order: [key, sort.next_dir(key)])

    # Every facet and the search cleared; the order and the view kept
    def cleared(path, **) = href(path, selected: {}, query: "", **)

    # This view's query as [name, value] pairs, any of it changed (selected:, negated:, query:,
    # order: [key, dir], and a subclass's own)
    def pairs(**changes) = self.class.link_order.flat_map { send(:"#{it}_pairs", changes) }

    private

    # The facets' values, then not= for the negated
    def facets_pairs(changes)
      selected = changes.fetch(:selected, @selected)
      negated = changes.fetch(:negated, @negated)
      facets.flat_map { |facet| Array(selected[facet.key]).map { [facet.key, it] } } +
        (negated & selected.keys).map { [NOT_KEY, it] }
    end

    def query_pairs(changes)
      query = changes.fetch(:query, @query).to_s
      query.empty? ? [] : [[QUERY_KEY, query]]
    end

    def order_pairs(changes) = sort.pairs(*changes.fetch(:order, [sort.key, sort.dir]))

    # The page size, when not the default
    def per_pairs(_changes) = per && per != Pager::PER.to_s ? [[Pager::PER_KEY, per]] : []
  end
end
