# frozen_string_literal: true

require "json"
require "time"

module Anfs
  # The event log, newest first, for Events (anfs-krb5q): what the log's files held when the ui
  # started (load: _ANFS_UI_EVENTS_DIR, the host's ~/.local/state/anfs/events mounted read-only),
  # then what the bus delivers. Deduplicated by id (an event read from the files is delivered by the
  # bus too, at least once), at most KEEP, the oldest dropped. In memory: `anfs event ls` reads the
  # complete record.
  class EventLog
    # The most kept: about a month's on a busy host
    KEEP = 50_000

    # The severity extension's levels (the event spec 0.50.0, OpenTelemetry's names), lowest first
    SEVERITIES = %w[debug info warn error].freeze
    # An event with no severity is its verb's: these are an error, any other info
    ERROR_VERBS = %w[failed refused denied].freeze
    # A month file of the log: the spool's, or the recorder's (.bus.jsonl)
    MONTH_FILE = /\A\d{4}-\d{2}(\.bus)?\.jsonl\z/

    # type: the short type (the event spec, anfs-io/events: io.anfs. dropped from anfs's types,
    # io. from another layer's: cnfs.partitia.report.filed); domain: the short type without its verb
    # (package, cnfs.partitia.report); severity: the event's, else its verb's; space: the space's
    # path when the event has one, else its scope (a space id, or machine), from any layer's source;
    # by: the actor and its role; event: the event as read, for its page; text: what Events' search
    # looks in (the type, subject, actor, space, host and the data's values), lower case.
    Entry = Data.define(:id, :time, :type, :domain, :severity, :subject, :source, :host, :space, :by, :actor,
                        :event, :text) do
      # Its severity's rank: 0 (debug) to 3 (error)
      def rank = SEVERITIES.index(severity) || 1
    end

    # :empty (nothing read yet), :loading, :loaded, or :unmounted (no log to read: only what the bus
    # brings from the ui's start)
    attr_reader :state

    def initialize(keep: KEEP)
      @keep = keep
      @mutex = Mutex.new
      @entries = []
      @ids = Set.new
      @state = :empty
    end

    # One event (a Hash, as parsed): kept unless its id is already here; the entry, or nil
    def add(event)
      entry = self.class.entry(event)
      @mutex.synchronize do
        next if entry.id && !@ids.add?(entry.id)

        insert(entry)
        trim
        entry
      end
    end

    def all = @mutex.synchronize { @entries.dup }

    def find(id) = @mutex.synchronize { @entries.find { it.id == id } }

    # The log's month files under dir (<scope>/<YYYY-MM>[.bus].jsonl), the newest months first until
    # KEEP events are read; then merged with what the bus brought meanwhile. A line that is not JSON
    # is skipped.
    def load(dir)
      return @state = :unmounted unless dir && File.directory?(dir)

      @state = :loading
      merge(read(dir))
      @state = :loaded
    end

    def self.entry(event)
      type = short(event["type"].to_s)
      space = space(event)
      by = by(event)
      Entry.new(id: event["id"], time: time(event["time"]), type:, domain: domain(type),
                severity: severity(event), subject: event["subject"], source: event["source"],
                host: event["host"], space:, by:, actor: event["actor"], event:,
                text: Search.text(type, event, by, space))
    end

    def self.time(value)
      Time.iso8601(value.to_s).utc
    rescue ArgumentError
      nil
    end

    def self.short(type) = type.start_with?("io.anfs.") ? type.delete_prefix("io.anfs.") : type.delete_prefix("io.")

    # The short type without its verb: package (package.failed), cnfs.partitia.report
    def self.domain(type) = type.include?(".") ? type[0...type.rindex(".")] : type

    # The event's severity when it is a level, else its verb's (spec 0.50.0)
    def self.severity(event)
      given = event["severity"]
      return given if SEVERITIES.include?(given)

      ERROR_VERBS.include?(event["type"].to_s.split(".").last) ? "error" : "info"
    end

    # /<layer>/machine (/<layer>/host before the spec's 0.51.0) or /<layer>/spaces/<id>, each with
    # segments of the layer's after it
    def self.space(event)
      return event["spacepath"] if event["spacepath"]

      m = event["source"].to_s.match(%r{\A/[a-z][a-z0-9-]*/(machine|host|spaces/([a-z0-9]{10}))(/|\z)})
      m && (m[2] || "machine")
    end

    # who acted: the actor (an older line's actorrole, retired in spec 0.52.0, is not shown)
    def self.by(event) = event["actor"].to_s

    private

    # Newest first: an event newer than the first goes first (the bus's, nearly always), another
    # where its time puts it
    def insert(entry)
      at = @entries.bsearch_index { newer?(entry, it) } || @entries.size
      @entries.insert(at, entry)
    end

    def newer?(entry, other) = (entry.time || Time.at(0)) >= (other.time || Time.at(0))

    def trim
      return if @entries.size <= @keep

      @entries.slice!(@keep..).each { @ids.delete(it.id) }
    end

    def merge(entries)
      @mutex.synchronize do
        entries.each { @ids.add(it.id) if it.id }
        @entries = (@entries + entries).uniq { it.id || it.object_id }
                                       .sort_by { -(it.time || Time.at(0)).to_r }
        trim
      end
    end

    # The month files of every scope, newest month first, until enough are read: their events
    def read(dir)
      files = Dir.glob(File.join(dir, "*", "*.jsonl")).select { File.basename(it).match?(MONTH_FILE) }
      entries = []
      files.group_by { File.basename(it)[0, 7] }.sort.reverse_each do |_month, month_files|
        month_files.each { |file| entries.concat(lines(file)) }
        break if entries.size >= @keep
      end
      entries
    end

    def lines(file)
      File.foreach(file).filter_map do |line|
        event = JSON.parse(line)
        self.class.entry(event) if event.is_a?(Hash) && !@ids.include?(event["id"])
      rescue JSON::ParserError
        nil
      end
    rescue SystemCallError
      []
    end
  end

  class EventLog
    # What Events' search looks in: the type, subject, actor, space, host and the data's values
    # (nested ones too), lower case, made once per event
    module Search
      module_function

      def text(type, event, by, space)
        [type, event["subject"], by, space, event["host"], *values(event["data"])].join(" ").downcase
      end

      def values(data)
        case data
        when Hash then data.values.flat_map { values(it) }
        when Array then data.flat_map { values(it) }
        when nil then []
        else [data.to_s]
        end
      end
    end
  end
end
