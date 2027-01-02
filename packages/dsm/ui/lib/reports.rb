# frozen_string_literal: true

require "time"

module DsmUi
  # The Reports pages' reading of a store's reports (beret, 1z8u88k7lm): a report is a document of
  # kind report (the schema anfs/report; a report skill writes it with dsm document create), read
  # through dsm alone: dsm document list --kind report --front-matter (every report and its front
  # matter, one call), dsm record show (its text) and dsm record list --type items --where id=...
  # (its items' titles and states, one call). Rows as Data, nothing of a report worked out here:
  # its counts, findings and scores are its front matter, as the skill wrote them; a page only
  # reads and draws them (its name is its title and the day it was written, as a list says it).
  module Reports
    # A report: its id, name (its title and the day it was written), title, definition and entry,
    # its window, when it was written, its items (every one it names, then those done, dropped and
    # added in its window), its findings' counts and coverage; fields, its front matter whole
    Report = Data.define(:id, :name, :title, :report_definition, :entry, :window_from_at, :window_to_at,
                         :generated_at, :item_ids, :done_item_ids, :dropped_item_ids, :added_item_ids,
                         :findings_count, :blocking_count, :minor_count, :coverage, :fields) do
      def definition = report_definition.to_s.empty? ? nil : report_definition
      def generated_day = Reports.day(generated_at)
      def window? = !window_from_at.to_s.empty? || !window_to_at.to_s.empty?
      def done = Array(done_item_ids).size
      def dropped = Array(dropped_item_ids).size
      def added = Array(added_item_ids).size
      def item_refs = [*done_item_ids, *dropped_item_ids, *added_item_ids, *item_ids].uniq
    end

    # What a report names of its items, each [its title, its state]
    Item = Data.define(:id, :title, :state)

    # The front matter's fields a Report reads as they are
    AS_WRITTEN = %i[report_definition entry window_from_at window_to_at item_ids done_item_ids dropped_item_ids
                    added_item_ids blocking_count minor_count coverage].freeze

    module_function

    # The store's reports (dsm document list --kind report --front-matter): an Anfs::Result, its rows
    # Reports
    def list(plugin, repo)
      result = plugin.read { it.call("dsm.document.list", kind: "report", front_matter: true, store: repo) }
      return result unless result&.ok?

      Anfs::Result.new(rows: Array(result.rows).filter_map { report(it) }, error: nil, exit_code: 0)
    end

    # A document row (dsm document list's) as a Report: its front matter's fields; nil when it has no id
    def report(row)
      fields = hash(DsmUi.field(row, :fields))
      return if fields["id"].to_s.empty?

      title = fields["title"] || DsmUi.field(row, :title)
      generated = generated_at(fields, row)
      Report.new(id: fields["id"].to_s, title:, name: name(title, generated), generated_at: generated,
                 findings_count: findings_count(fields), fields:, **AS_WRITTEN.to_h { [it, fields[it.to_s]] })
    end

    # When it was written: its generated.at, else when it was created
    def generated_at(fields, row)
      hash(fields["generated"])["at"] || fields["created_at"] || DsmUi.field(row, :created_at)
    end

    # Its name as a list says it: its title, then the day it was written (Release notes, 2026-12-29)
    def name(title, generated)
      name = [title, day(generated)].compact.reject { it.to_s.empty? }.join(", ")
      name.empty? ? nil : name
    end

    # Its findings' count, as it counted them (blocking and minor), nil when it counted none
    def findings_count(fields)
      counts = fields.values_at("blocking_count", "minor_count")
      counts.all?(&:nil?) ? nil : counts.sum(&:to_i)
    end

    # Its items' titles and states, by id (dsm record list --type items --where id=..., one call):
    # {} when it names none or the read failed
    def items(plugin, repo, ids)
      return {} if ids.empty?

      where = ["id=#{ids.join(",")}"]
      result = plugin.read { it.dsm.record.list(type: "items", where:, keys: "state", store: repo) }
      result&.ok? ? Array(result.rows).to_h { [it.id, item(it)] } : {}
    end

    def item(row) = Item.new(id: row.id, title: row.title.to_s, state: hash(DsmUi.field(row, :fields))["state"].to_s)

    # A value's fields as a Hash of string keys, {} when it is none
    def hash(value) = value.respond_to?(:to_h) ? value.to_h.transform_keys(&:to_s) : {}

    # A detail's (dsm record show) fields as a Hash of string keys, {} when it failed
    def detail(result) = result&.ok? ? hash(result.rows) : {}

    # The day of a time (2026-12-29T15:49:34+08:00, or a Time: 2026-12-29), nil when none
    def day(time) = time.is_a?(Time) ? time.strftime("%Y-%m-%d") : time.to_s[/\A\d{4}-\d{2}-\d{2}/]

    # A time as the page shows it: its day and its hour and minute, in its own offset
    def at(time)
      return time.strftime("%Y-%m-%d %H:%M") if time.is_a?(Time)
      return if time.to_s.empty?

      Time.iso8601(time.to_s).strftime("%Y-%m-%d %H:%M")
    rescue ArgumentError
      time.to_s
    end

    # A score (0..1) as a percentage, nil when none
    def percent(value) = value.is_a?(Numeric) ? "#{(value * 100).round}%" : nil

    # A child space's report a rollup names (child_report_ids: gid://<store>/Report/<id>, or an
    # id): [its store, its id]
    def child(value)
      value.to_s.match(%r{\Agid://([^/]+)/[^/]+/(.+)\z}) { [it[1], it[2]] } || [nil, value.to_s]
    end

    def column(key, label, type: nil, &value) = Anfs::Sort::Column.new(key:, label:, type:, value:)

    # The reports list's model (anfs/ui's Anfs::Facets): each filter declared once, its choices the
    # rows' own, every choice in the query string (?definition=anfs/release-notes&window=2026-12):
    # by their definition (none: written by hand) and the month their window ends in (none: no
    # window); newest first, by when each was written
    class Filters < Anfs::Facets
      facet "definition", "Definition", value: lambda(&:definition)
      facet "window", "Window", value: ->(row) { row.window_to_at.to_s[/\A\d{4}-\d{2}/] }
      sorts [Reports.column("name", "Report", &:name),
             Reports.column("definition", "Definition") { it.definition.to_s },
             Reports.column("window", "Window") { it.window_to_at.to_s },
             Reports.column("generated", "Written") { it.generated_at.to_s },
             Reports.column("done", "Done", type: "number", &:done),
             Reports.column("dropped", "Dropped", type: "number", &:dropped),
             Reports.column("added", "Added", type: "number", &:added),
             Reports.column("findings", "Findings", type: "number") { it.findings_count.to_i }],
            default: %w[generated desc]

      def text(row) = "#{row.id} #{row.name} #{row.definition} #{row.entry}".downcase
    end
  end
end
