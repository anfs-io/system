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
  # (warn+: warn and error). since is a preset (1h, 1d, 7d: the last hour, day, week). q is words,
  # each in the type, subject, actor or space. none is the choice of an event with no value (no
  # subject, no host). sort, dir (Anfs::Sort over COLUMNS) and per (Anfs::Pager) ride along; page
  # does not: a changed filter starts at page 1.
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
    # The time presets: label and seconds
    SINCE = { "1h" => ["Last hour", 3600], "1d" => ["Last day", 86_400], "7d" => ["Last week", 604_800] }.freeze
    QUERY_MAX = 200
    # The levels as a menu lists them, the highest first
    SEVERITIES_DESC = EventLog::SEVERITIES.reverse.freeze
    # The most choices a filter's menu lists (the most frequent); a cell's link reaches any other
    MENU_MAX = 40
    # Every key a view reads: the event stream renders with them too (Views::Layout::STREAMED)
    KEYS = [*DECLARED.map(&:key), "not", "since", "q"].freeze

    # The columns a header sorts by (Anfs::Sort over the whole filtered log, then paged); none chosen,
    # the newest first
    COLUMNS = [
      Sort::Column.new(key: "time", label: "Time", type: "time", value: :time.to_proc),
      Sort::Column.new(key: "severity", label: "Severity", type: "number", value: :rank.to_proc),
      Sort::Column.new(key: "domain", label: "Domain", value: :domain.to_proc),
      Sort::Column.new(key: "type", label: "Type", value: :type.to_proc),
      Sort::Column.new(key: "subject", label: "Subject", value: :subject.to_proc),
      Sort::Column.new(key: "host", label: "Host", value: :host.to_proc),
      Sort::Column.new(key: "space", label: "Space", value: :space.to_proc),
      Sort::Column.new(key: "actor", label: "Actor", value: :by.to_proc)
    ].freeze

    attr_reader :events, :selected, :negated, :since, :query, :sort, :params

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

    def any? = !@selected.empty? || !@since.nil? || !@query.empty?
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

    # The time, the search and the order asked for
    def read_view
      @since = SINCE.key?(last("since")) ? last("since") : nil
      @query = last("q").to_s.strip[0, QUERY_MAX]
      @sort = Sort.new(COLUMNS, params: @params)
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
      return true unless @since

      entry.time && entry.time >= @now - SINCE.fetch(@since).last
    end

    def searched?(entry)
      return true if @query.empty?

      text = "#{entry.type} #{entry.subject} #{entry.by} #{entry.space} #{entry.host}".downcase
      @query.downcase.split.all? { text.include?(it) }
    end
  end

  # Its facets: each filter's choices, with how many each would show
  class EventFilters
    # A filter's choices, the most frequent first (severity: its levels, highest first), at most
    # MENU_MAX, those selected always: [[value, count]] of what the other filters (and time, q) match
    def choices(filter)
      counts = counts(filter)
      return SEVERITIES_DESC.map { [it, counts.fetch(it, 0)] } if filter.key == "severity"

      top = counts.sort_by { |value, n| [-n, value] }.first(MENU_MAX)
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

    def within(path, since) = href(path, since:)

    # Every filter, the time and the search cleared; the order kept
    def cleared(path) = href(path, selected: {}, since: nil, query: "")

    # This view's query as [name, value] pairs, any of it changed
    def pairs(selected: @selected, negated: @negated, since: @since, query: @query, order: [sort.key, sort.dir])
      filter_pairs(selected, negated) + [["since", since], ["q", query]].reject { it.last.to_s.empty? } +
        sort.pairs(*order) + per_pair
    end

    private

    # The filters' values, then not= for the negated
    def filter_pairs(selected, negated)
      DECLARED.flat_map { |filter| Array(selected[filter.key]).map { [filter.key, it] } } +
        (negated & selected.keys).map { ["not", it] }
    end

    # The page size, when not the default
    def per_pair
      per = last(Pager::PER_KEY)
      per && per != Pager::PER.to_s ? [[Pager::PER_KEY, per]] : []
    end
  end
end
