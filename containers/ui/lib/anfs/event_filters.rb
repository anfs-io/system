# frozen_string_literal: true

require_relative "facets"
require_relative "event_log"

module Anfs
  # Events' filters over the event log (anfs-krb5q), an Anfs::Facets (anfs-8fdma: the base the
  # Items list's ChorusUi::Filters shares): each filter declared once, its choices taken from the
  # events, every filter in the GET query string, so a filtered view is a link.
  #
  #   /events?severity=warn+&domain=package&since=1d&not=host&host=sapphire&q=core&sort=type&dir=asc
  #
  # Its own, beside the facets': severity's values are levels, a level with + is it and every level
  # above (warn+: warn and error), anything else dropped; the other filters take any value (a
  # subject the menu does not list is a cell's link). since is a preset (1h, 1d, 3d, 7d, 14d, 30d);
  # from and to a custom range (a date, the whole day, or an ISO 8601 time; the sidebar's script
  # sends the viewer's own zone), which wins over since. q is words, each in the type, subject,
  # actor, space, host or the data. The view's own (anfs-wcnh2): group=1 folds the events of one
  # type and subject into a row (Fold), col= adds an optional column (host, space, actor).
  class EventFilters < Facets
    # The levels as a menu lists them, the highest first
    SEVERITIES_DESC = EventLog::SEVERITIES.reverse.freeze

    facet "severity", "Severity", value: :severity.to_proc, fixed: SEVERITIES_DESC
    facet "domain", "Domain", value: :domain.to_proc, order: :count, open: true
    facet "type", "Type", value: :type.to_proc, order: :count, open: true
    facet "subject", "Subject", value: :subject.to_proc, order: :count, open: true
    facet "host", "Host", value: :host.to_proc, order: :count, open: true
    facet "source", "Source", value: :source.to_proc, order: :count, open: true
    facet "space", "Space", value: :space.to_proc, order: :count, open: true
    facet "actor", "Actor", value: :actor.to_proc, order: :count, open: true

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
    # The most choices a filter's menu lists (the most frequent); a cell's link reaches any other
    MENU_MAX = 40
    # Every key a view reads: the event stream renders with them too (Views::Layout::STREAMED)
    KEYS = [*facets.map(&:key), "not", "since", "from", "to", "q", "group", "col"].freeze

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
    sorts COLUMNS

    def self.link_order = %i[facets time query order view per]

    attr_reader :since, :from, :to, :range, :columns

    # events: Anfs::EventLog's entries, newest first; params: the page's query (string keys)
    def initialize(events, params = {}, now: Time.now)
      @now = now
      super(events, params)
      read_time
      @group = last("group") == "1"
      @columns = OPTIONAL & words("col")
    end

    def events = records

    # The events the filters match, in the order asked for
    def apply = @apply ||= sort.apply(super)

    def custom? = !(@from.nil? && @to.nil?)
    def in_use = super + (since || custom? ? 1 : 0)

    # The table's rows: the events, or folded (group=1), each a Fold, in the order asked for; a fold
    # sits where its first event in that order does
    def rows
      @rows ||= group? ? folded(apply) : apply.map { Fold.new(entry: it, count: 1, first: it.time, last: it.time) }
    end

    def group? = @group

    private

    def admitted?(entry) = in_time?(entry) && super

    def text(entry) = entry.text

    # Levels, highest first: warn+ is warn and error
    def accepted(facet, asked)
      return super unless facet.key == "severity"

      levels = asked.flat_map do |value|
        level = value.downcase.delete_suffix("+")
        next [] unless (rank = EventLog::SEVERITIES.index(level))

        value.end_with?("+") ? EventLog::SEVERITIES[rank..] : [level]
      end
      SEVERITIES_DESC & levels
    end

    def read_time
      @from = moment(last("from"))
      @to = moment(last("to"), ending: true)
      @range = [(last("from") if @from), (last("to") if @to)]
      @since = SINCE.key?(last("since")) && !custom? ? last("since") : nil
    end

    def in_time?(entry)
      return in_range?(entry.time) if custom?
      return true unless @since

      entry.time && entry.time >= @now - SINCE.fetch(@since)[1]
    end

    def in_range?(time) = time && (@from.nil? || time >= @from) && (@to.nil? || time <= @to)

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

  # Its links: the time and the view kept, a preset, a level's toggle, folded or not
  class EventFilters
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

    # The time cleared too
    def cleared(path) = super(path, since: nil, range: [nil, nil])

    private

    def time_pairs(changes)
      since = changes.fetch(:since, @since)
      range = changes.fetch(:range, @range)
      [["since", since], ["from", range[0]], ["to", range[1]]].reject { it.last.to_s.empty? }
    end

    # Folded, and the optional columns
    def view_pairs(changes) = (changes.fetch(:group, @group) ? [%w[group 1]] : []) + @columns.map { ["col", it] }
  end
end
