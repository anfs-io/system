# frozen_string_literal: true

module DsmUi
  # What waits on the person, in every project, from the one call that counts them (dsm counts:
  # anfs-tfja3): for each store the count of what waits on the person, of its open questions and of
  # the notices its space owes a response to, the first rows of each (Home's lines) and the store's
  # version. The rail's three counts and Home's three lists read this, in place of every store's
  # whole list (dsm list, questions, notice list), and one call serves them all (the plugin's
  # read, kept a few seconds).
  module Counts
    # The rows of each list a store gives: Home shows the first three of them across the stores
    # (the ui's Overview::SHOWN), so no store need give more
    LIMIT = 3
    HOME = 3
    KEYS = %w[waiting questions notices].freeze

    module_function

    # [[project, entry]] for the projects (the request's, else every one dsm and wsm know), each entry
    # dsm counts' Hash for it; a store that could not be counted has none. Empty when the call failed
    # (an older dsm).
    # org: an organisation's stores only (its Home)
    def read(plugin, projects = nil, org: nil)
      projects ||= DsmUi.projects(plugin, org).first
      entries = projects.empty? ? [] : call(plugin, projects)
      projects.filter_map { |project| (entry = entries[project.repo]) && [project, entry] }
    end

    # dsm counts' entry of each store it counted: {repo => entry}; none when the call failed
    def call(plugin, projects)
      result = plugin.read("dsm.counts", repo: projects.map(&:repo), limit: LIMIT.to_s)
      return {} unless result.ok? && result.rows.is_a?(Array)

      result.rows.reject { it.key?("error") }.to_h { [it["repo"], it] }
    end

    # How many in every project (key: waiting, questions or notices); nil when none could be counted
    def total(plugin, key, org: nil)
      entries = read(plugin, org:)
      entries.sum { |_, entry| entry.dig(key, "count").to_i } unless entries.empty?
    end

    # The first rows of every project's list, as [[project, row]] in the order each list is read in
    def rows(plugin, key, org: nil)
      pairs = read(plugin, org:).flat_map { |project, entry| Array(entry.dig(key, "rows")).map { [project, it] } }
      pairs.sort_by { |_, row| ORDER.fetch(key).call(row) }
    end

    # Home's lines of one list (waiting, questions or notices): the first HOME of the stores' first rows,
    # each the block's Line. Home's card counts its lines and says how many more than it shows, so the
    # rest are empty ones, one for each of the stores' rows not read: its count is the true one
    # org: an organisation's (its Home: its stores, every link under /<org>)
    def lines(plugin, key, path, org: nil, &)
      shown = rows(plugin, key, org:).first(HOME).map(&)
      rest = (total(plugin, key, org:) || 0) - shown.size
      shown + Array.new([rest, 0].max) { Anfs::Plugin::Line.new(text: "", href: path) }
    end

    # The version of a project's store (what its records may have changed with), nil when not counted
    def version(plugin, project)
      read(plugin).find { |counted, _| counted.repo == project.repo }&.last&.dig("version")
    end

    ORDER = {
      "waiting" => lambda { |row|
        [DsmUi.date(row["created"]), row["priority"].to_s.match?(/\A\d\z/) ? row["priority"].to_i : 9]
      },
      "questions" => ->(row) { [row["asked_at"].to_s, row["item"].to_s, Questions.number(row)] },
      "notices" => ->(row) { [row["posted_at"].to_s] }
    }.freeze
  end
end
