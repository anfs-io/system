# frozen_string_literal: true

module WimUi
  # What waits on the person, in every project, from the one call that counts it (wim count:
  # anfs-tfja3, anfs-rp3dk): for each store the count of the items that wait on the person and
  # their first rows (Home's lines). The rail's count and Home's list read this, in place of every
  # store's whole list (wim list), and one call serves them both (the plugin's read, kept a few
  # seconds). The questions and the notices are dsm count's (dsm's plugin's); a store's version
  # (what its records may have changed with: Lists) is dsm count's too, read with no rows.
  module Counts
    # The rows of each list a store gives: Home shows the first three of them across the stores
    # (the ui's Overview::SHOWN), so no store need give more
    LIMIT = 3
    HOME = 3
    KEYS = %w[waiting].freeze

    module_function

    # [[project, entry]] for the projects (the request's, else every one dsm and wsm know), each entry
    # wim count's Hash for it; a store that could not be counted has none. Empty when the call failed
    # (an older wim).
    # org: an organisation's stores only (its Home)
    def read(plugin, projects = nil, org: nil)
      projects ||= WimUi.projects(plugin, org).first
      entries = projects.empty? ? [] : call(plugin, projects)
      projects.filter_map { |project| (entry = entries[project.repo]) && [project, entry] }
    end

    # wim count's entry of each store it counted: {repo => entry}; none when the call failed
    def call(plugin, projects) = entries(plugin.read("wim.count", store: projects.map(&:repo), limit: LIMIT.to_s))

    def entries(result)
      return {} unless result.ok? && result.rows.is_a?(Array)

      result.rows.reject { it.key?("error") }.to_h { [it["repo"], it] }
    end

    # How many in every project (key: waiting); nil when none could be counted
    def total(plugin, key, org: nil)
      entries = read(plugin, org:)
      entries.sum { |_, entry| entry.dig(key, "count").to_i } unless entries.empty?
    end

    # The first rows of every project's list, as [[project, row]] in the order each list is read in
    def rows(plugin, key, org: nil)
      pairs = read(plugin, org:).flat_map { |project, entry| Array(entry.dig(key, "rows")).map { [project, it] } }
      pairs.sort_by { |_, row| ORDER.fetch(key).call(row) }
    end

    # Home's lines of one list (waiting): the first HOME of the stores' first rows, each the block's
    # Line. Home's card counts its lines and says how many more than it shows, so the rest are
    # empty ones, one for each of the stores' rows not read: its count is the true one
    # org: an organisation's (its Home: its stores, every link under /<org>)
    def lines(plugin, key, path, org: nil, &)
      shown = rows(plugin, key, org:).first(HOME).map(&)
      rest = (total(plugin, key, org:) || 0) - shown.size
      shown + Array.new([rest, 0].max) { Anfs::Plugin::Line.new(text: "", href: path) }
    end

    # The version of a project's store (what its records may have changed with: dsm count's, its
    # index's), nil when not counted
    def version(plugin, project)
      entries(plugin.read("dsm.count", store: [project.repo], limit: "0"))[project.repo]&.dig("version")
    end

    ORDER = {
      "waiting" => lambda { |row|
        [WimUi.date(row["created_at"]), row["priority"].to_s.match?(/\A\d\z/) ? row["priority"].to_i : 9]
      }
    }.freeze
  end
end
