# frozen_string_literal: true

# The Reports plugin's reading of the store's reports, through the toolkit API (--grant read): the
# models' Report (lib/models.rb: rsm's view's rows, its front matter, its items), dsm record show
# for a report's text, dsm store show --space for the store a space reads (the SDK's Store: its
# rules). Rows as Data, nothing of rsm's worked out here: what a report says, its counts and its
# scores are rsm's; this only reads and draws them.
require "time"
require "uri"
require_relative "filters"
require_relative "models"

module RsmUi
  # A report (rsm report list's row): its name (its definition's title and the day it was
  # written), its definition and entry, its window, when it was written, its items (every one it
  # names, then those done, dropped and added in its window) and its findings
  Report = Data.define(:id, :name, :title, :report_definition, :entry, :window_from_at, :window_to_at,
                       :generated_at, :item_ids, :done_item_ids, :dropped_item_ids, :added_item_ids,
                       :findings_count, :blocking_count, :minor_count, :coverage) do
    def definition = report_definition.to_s.empty? ? nil : report_definition
    def generated_day = RsmUi.day(generated_at)
    def window? = !window_from_at.to_s.empty? || !window_to_at.to_s.empty?
    def done = Array(done_item_ids).size
    def dropped = Array(dropped_item_ids).size
    def added = Array(added_item_ids).size
  end

  # What the view derives (rsm's views.sql: its name, when it was written, its findings' count)
  DERIVED = %w[name generated_at findings_count].freeze

  module_function

  # A model's report as a Report: its fields, and what rsm's view derives
  def report(record)
    derived = record.derived
    Report.new(**Report.members.to_h do |key|
      name = key.to_s
      [key, DERIVED.include?(name) ? derived[name] : record.public_send(name)]
    end)
  end

  # A detail's (dsm record show, dsm store show) fields as a Hash of string keys, {} when it failed
  def detail(result)
    return {} unless result&.ok?

    hash(result.rows)
  end

  def hash(value) = value.respond_to?(:to_h) ? value.to_h.transform_keys(&:to_s) : {}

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

  # The organisation and space the request is in (anfs/ui's App#organization and #space,
  # anfs-r569a: /<org>/<space path>/reports), nil in Admin
  def org(scope) = scope.respond_to?(:organization) ? scope.organization : nil
  def space(scope) = org(scope) && scope.respond_to?(:space) ? (scope.space || org(scope).name) : nil

  # The store the page's space reads, as dsm store show --space says (its own, else the nearest
  # above it): the SDK's Store (anfs-model's Anfs::Model::Store, sagebrush: its rules dsm's
  # declarations, its ids' grammar among them), nil when it reads none (or in Admin, which is no
  # space's)
  def store(plugin, scope)
    space = space(scope) or return
    facts = detail(plugin.read { it.dsm.store.show(space:) })
    Anfs::Model::Store.load(facts) unless facts["id"].to_s.empty?
  end

  # A path of the plugin's, placed where the request is (anfs/ui's App#place_path:
  # /anfs/technical/reports/x), with its query
  def at_place(scope, path, query = {})
    query = query.compact.reject { |_, value| value.to_s.empty? }
    path = "#{path}?#{URI.encode_www_form(query)}" unless query.empty?
    scope.respond_to?(:place_path) ? scope.place_path(path) : path
  end

  # The blocks' values, read at once (the ui's Anfs::Concurrent: the page waits for the slowest)
  def concurrently(*blocks) = defined?(Anfs::Concurrent) ? Anfs::Concurrent.all(*blocks) : blocks.map(&:call)

  # A child space's report (child_report_ids, gid://<store>/Report/<id> as the models give it):
  # [its store, its id]
  def child(gid) = gid.respond_to?(:app) ? [gid.app, gid.model_id] : [nil, gid.to_s]
end
