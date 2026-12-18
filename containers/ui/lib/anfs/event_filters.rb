# frozen_string_literal: true

require "rack/utils"
require "uri"
require_relative "sort"
require_relative "pager"
require_relative "event_log"

module Anfs
  # Activity's filters over the event log (anfs-krb5q), the pattern of the Items list's filter bar
  # (stack/chorus's ChorusUi::Filters): each filter declared once, its choices taken from the events,
  # only declared params read, every filter in the GET query string, so a filtered view is a link.
  #
  #   /events?severity=warn+&domain=package&since=1d&not=host&host=sapphire&q=core&sort=type&dir=asc
  #
  # A filter's values are any of (repeated, or a comma list); not=<key> (or a leading ^) negates that
  # filter; filters AND. severity's values are levels, a level with + is it and every level above
  # (warn+: warn and error). since is a preset (1h, 1d, 3d, 7d, 14d, 30d); from and to a custom range
  # (a date, the whole day, or an ISO 8601 time; the sidebar's script sends the viewer's own zone),
  # which wins over since. q is words, each in the type, subject, actor, space, host or the data.
  # none is the choice of an event with no value (no subject, no host). The view's own (anfs-wcnh2):
  # group=1 folds the events of one type and subject into a row (Fold), col= adds an optional
  # column (host, space, actor). sort, dir (Anfs::Sort over COLUMNS) and per (Anfs::Pager) ride
  # along; page does not: a changed filter starts at page 1.
  class EventFilters
    Filter = Data.define(:key, :label, :value)

    NONE = "none"
    DECLARED = [
      Filter.new(key: "severity", label: "Severity", value: :severity.to_proc),
      Filter.new(key: "domain", label: "Domain", value: :domain.to_proc),
      Filter.new(key: "type", label: "Type", value: :type.to_proc),
      Filter.new(key: "subject", label: "Subject", value: :subject.to_proc),
      Filter.new(key: "host", label: "Host", value: :host.to_proc),
      Filter.new(key: "source", label: "Source", value: :source.to_proc),
      Filter.new(key: "space", label: "Space", value: :space.to_proc),
      Filter.new(key: "actor", label: "Actor", value: :actor.to_proc)
    ].freeze
    BY_KEY = DECLARED.to_h { [it.key, it] }.freeze
    DAY = 86_400
    # The time presets: label, seconds, and whether the sidebar offers it (1h is the summary's)
    SINCE = { "1h" => ["Last hour", 3600, false], "1d" => ["1D", DAY, true], "3d" => ["3D", 3 * DAY, true],
              "7d" => ["1W", 7 * DAY, true], "14d" => ["2W", 14 * DAY, true],
              "30d" => ["1M", 30 * DAY, true] }.freeze
    # The columns a page may add (col=), beside domain, event, description, severity and time
    OPTIONAL = %w[host space actor].freeze
    # A row of the table: an event, or the events of one type and subject folded (count > 1), from
    # the first to the last time
    Fold = Data.define(:entry, :count, :first, :last)
    QUERY_MAX = 200
    # The levels as a menu lists them, the highest first
    SEVERITIES_DESC = EventLog::SEVERITIES.reverse.freeze
    # The most choices a filter's menu lists (the most frequent); a cell's link reaches any other
    MENU_MAX = 40
    # Every key a view reads: the event stream renders with them too (Views::Layout::STREAMED)
    KEYS = [*DECLARED.map(&:key), "not", "since", "from", "to", "q", "group", "col"].freeze

    # The columns a header sorts by (Anfs::Sort over the whole filtered log, then paged); none chosen,
    # the newest first
    COLUMNS = [
      Sort::Column.new(key: "time", label: "Time", type: "time", value: :time.to_proc),
      Sort::Column.new(key: "severity", label: "Severity", type: "number", value: :rank.to_proc),
      Sort::Column.new(key: "domain", label: "Domain", value: :domain.to_proc),
      Sort::Column.new(key: "type", label: "Event", value: :type.to_proc),
      Sort::Column.new(key: "subject", label: "Subject", value: :subject.to_proc),
      Sort::Column.new(key: "host", label: "Host", value: :host.to_proc),
      Sort::Column.new(key: "space", label: "Space", value: :space.to_proc),
      Sort::Column.new(key: "actor", label: "Actor", value: :by.to_proc)
    ].freeze

    attr_reader :events, :selected, :negated, :since, :from, :to, :range, :query, :sort, :params, :columns

    # events: Anfs::EventLog's entries, newest first; params: the page's query (string keys)
    def initialize(events, params = {}, now: Time.now)
      @events = events
      @params = params.to_h.transform_keys(&:to_s)
      @now = now
      @selected = {}
      @negated = []
      not_keys = words("not")
      DECLARED.each { pick(it, words(it.key), not_keys) }
      read_view
    end

    # The events the filters match, in the order asked for
    def apply = @apply ||= sort.apply(events.select { matches?(it) })

    def any? = !@selected.empty? || !@since.nil? || custom? || !@query.empty?
    def custom? = !(@from.nil? && @to.nil?)
    def negated?(key) = @negated.include?(key)
    def selected?(key, value) = Array(@selected[key]).include?(value)

    # The filters in use, in their declared order: [[filter, values]]
    def active = DECLARED.filter_map { [it, @selected[it.key]] if @selected.key?(it.key) }

    # An entry's values for a filter: its own, or none
    def self.value(entry, filter)
      value = filter.value.call(entry).to_s
      value.empty? ? NONE : value
    end

    def matches?(entry) = in_time?(entry) && searched?(entry) && refused(entry).empty?

    private

    # The time, the search, the order and the view asked for
    def read_view
      read_time
      @query = last("q").to_s.strip[0, QUERY_MAX]
      @sort = Sort.new(COLUMNS, params: @params)
      @group = last("group") == "1"
      @columns = OPTIONAL & words("col")
    end

    # The keys of the selected filters an event does not match
    def refused(entry)
      @selected.filter_map do |key, values|
        hit = values.include?(self.class.value(entry, BY_KEY.fetch(key)))
        key if negated?(key) ? hit : !hit
      end
    end

    def words(key) = Array(@params[key]).flat_map { it.to_s.split(",") }.map(&:strip).reject(&:empty?)

    def last(key) = Array(@params[key]).last&.to_s

    # What of a filter was asked for (a leading ^, or not=<key>: none of them). Any value is taken
    # (a subject the menu does not list is a cell's link), severity's only as levels: warn+ becomes
    # warn and error.
    def pick(filter, asked, not_keys)
      caret = asked.first&.start_with?("^")
      asked = asked.map { it.delete_prefix("^") }
      asked = severities(asked) if filter.key == "severity"
      return if asked.empty?

      @selected[filter.key] = asked.uniq
      @negated << filter.key if caret || not_keys.include?(filter.key)
    end

    # Levels, highest first: warn+ is warn and error
    def severities(asked)
      levels = asked.flat_map do |value|
        level = value.downcase.delete_suffix("+")
        next [] unless (rank = EventLog::SEVERITIES.index(level))

        value.end_with?("+") ? EventLog::SEVERITIES[rank..] : [level]
      end
      SEVERITIES_DESC & levels
    end

    def in_time?(entry)
      return in_range?(entry.time) if custom?
      return true unless @since

      entry.time && entry.time >= @now - SINCE.fetch(@since)[1]
    end

    def in_range?(time) = time && (@from.nil? || time >= @from) && (@to.nil? || time <= @to)

    def searched?(entry)
      return true if @query.empty?

      (@words ||= @query.downcase.split).all? { entry.text.include?(it) }
    end
  end

  # Its facets: each filter's choices, with how many each would show
  class EventFilters
    # A filter's choices, the most frequent first (severity: its levels, highest first), at most max
    # (nil: all), those selected always: [[value, count]] of what the other filters (and time, q) match
    def choices(filter, max: MENU_MAX)
      counts = counts(filter)
      return SEVERITIES_DESC.map { [it, counts.fetch(it, 0)] } if filter.key == "severity"

      top = counts.sort_by { |value, n| [-n, value] }
      top = top.first(max) if max
      shown = top.map(&:first)
      top + (Array(@selected[filter.key]) - shown).map { [it, counts.fetch(it, 0)] }
    end

    # How many events each choice of a filter would show, the other filters held: {value => n}. One
    # pass for every filter: an event every filter matches counts for each, one that only one filter
    # refuses counts for that one.
    def counts(filter) = (@counts ||= tallies).fetch(filter.key)

    private

    def tallies
      tallies = DECLARED.to_h { [it.key, Hash.new(0)] }
      events.each do |entry|
        next unless in_time?(entry) && searched?(entry)

        counted(entry).each { tallies[it.key][self.class.value(entry, it)] += 1 }
      end
      tallies
    end

    # The filters an event counts for: every one when it matches them all, the one that refuses it
    # when only one does
    def counted(entry)
      refused = refused(entry)
      return DECLARED if refused.empty?

      refused.size == 1 ? [BY_KEY.fetch(refused.first)] : []
    end
  end

  # Its links (a chip's, a cell's, the bar's), the view's query kept
  class EventFilters
    # Links: this view's path with the query changed
    def href(path, **)
      pairs = self.pairs(**)
      pairs.empty? ? path : "#{path}?#{URI.encode_www_form(pairs)}"
    end

    # Only this filter's value (a cell's link): the others kept
    def only(path, key, value) = href(path, selected: @selected.merge(key => [value]), negated: @negated - [key])

    def without(path, key) = href(path, selected: @selected.except(key))

    def toggled(path, key) = href(path, negated: negated?(key) ? @negated - [key] : @negated + [key])

    # A time preset (nil: all time), the custom range dropped
    def within(path, since) = href(path, since:, range: [nil, nil])

    # A severity's toggle: it added to or taken from those chosen; every level, or none, is no filter
    def toggled_level(path, level)
      levels = negated?("severity") ? [] : Array(@selected["severity"])
      levels = levels.include?(level) ? levels - [level] : levels + [level]
      every = levels.empty? || levels.size == SEVERITIES_DESC.size
      chosen = every ? @selected.except("severity") : @selected.merge("severity" => SEVERITIES_DESC & levels)
      href(path, selected: chosen, negated: @negated - ["severity"])
    end

    # Folded or not
    def grouped(path, on) = href(path, group: on)

    # Every filter, the time and the search cleared; the order and the view kept
    def cleared(path) = href(path, selected: {}, since: nil, range: [nil, nil], query: "")

    # This view's query as [name, value] pairs, any of it changed
    def pairs(selected: @selected, negated: @negated, since: @since, range: @range, query: @query, # rubocop:disable Metrics/ParameterLists
              order: [sort.key, sort.dir], group: @group)
      filter_pairs(selected, negated) +
        [["since", since], ["from", range[0]], ["to", range[1]], ["q", query]].reject { it.last.to_s.empty? } +
        sort.pairs(*order) + view_pairs(group) + per_pair
    end

    private

    # The filters' values, then not= for the negated
    def filter_pairs(selected, negated)
      DECLARED.flat_map { |filter| Array(selected[filter.key]).map { [filter.key, it] } } +
        (negated & selected.keys).map { ["not", it] }
    end

    # Folded, and the optional columns
    def view_pairs(group) = (group ? [%w[group 1]] : []) + @columns.map { ["col", it] }

    # The page size, when not the default
    def per_pair
      per = last(Pager::PER_KEY)
      per && per != Pager::PER.to_s ? [[Pager::PER_KEY, per]] : []
    end
  end

  # Its time (a preset, or a custom range) and its folds (anfs-wcnh2)
  class EventFilters
    # The table's rows: the events, or folded (group=1), each a Fold, in the order asked for; a fold
    # sits where its first event in that order does
    def rows
      @rows ||= group? ? folded(apply) : apply.map { Fold.new(entry: it, count: 1, first: it.time, last: it.time) }
    end

    def group? = @group

    private

    def read_time
      @from = moment(last("from"))
      @to = moment(last("to"), ending: true)
      @range = [(last("from") if @from), (last("to") if @to)]
      @since = SINCE.key?(last("since")) && !custom? ? last("since") : nil
    end

    # A date (the whole day in UTC: the end of it when ending) or an ISO 8601 time, else nil
    def moment(value, ending: false)
      return if value.to_s.empty?

      if value.match?(/\A\d{4}-\d{2}-\d{2}\z/)
        day = Time.iso8601("#{value}T00:00:00Z")
        ending ? day + DAY - 0.001 : day
      else
        Time.iso8601(value).utc
      end
    rescue ArgumentError
      nil
    end

    # One row per type and subject, where its first event is, with how many and their times
    def folded(list)
      list.group_by { [it.type, it.subject] }.map do |_, same|
        times = same.filter_map(&:time)
        Fold.new(entry: same.first, count: same.size, first: times.min, last: times.max)
      end
    end
  end
end
