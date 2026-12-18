# frozen_string_literal: true

require_relative "facets"
require_relative "kinds"

module Anfs
  # Spaces' filters (anfs-iaonu), an Anfs::Facets over `wsm list`'s rows (core AGENTS.md's keys
  # table) with the ui's coordinator (Anfs::Coordinators: holder, "claude:5a52b1c0 (listening)"):
  # the status (null: not installed), the source (the id's first segment), what the note says is
  # wrong (each part of it, its count dropped: missing, leftover, coordinator outdated, no id; an
  # invalid space's note is its space.yml's first error, not one of these) and the coordinator's
  # lease (listening, working, expired; none). q is words, each in the id, the directory, the note,
  # the holder, or a token Home's lines link with (status:partial, source:lgat).
  #
  #   /spaces?status=partial&source=cnfs&note=coordinator+outdated&q=apps&sort=space&dir=asc
  class SpaceFilters < Facets
    KIND = KINDS.fetch("spaces")
    COUNTED = /\A\d+\s+(.+?)s?\z/

    def self.status(row) = KIND.status[row].to_s

    def self.source(row) = KIND.source[row].to_s

    # The note's parts as kinds of trouble: "2 missing, 1 leftover, duplicate id (also x)" is
    # missing, leftover, duplicate id
    def self.troubles(row)
      return [] if status(row) == "invalid"

      row["note"].to_s.split(", ").map(&:strip).reject(&:empty?).map do |part|
        part = part.sub(/\s*\(.*\)\z/, "")
        part[COUNTED, 1] || part
      end
    end

    # The coordinator lease's state, from the holder ("claude:5a52b1c0 (listening)"); none: free
    def self.lease(row) = row["holder"].to_s[/\(([^)]+)\)\z/, 1] || NONE

    def self.attention(row)
      status = status(row)
      (TONE_RANK.index(Anfs.tone(status)) * 100) + (KIND.meanings.keys.index(status) || 99)
    end

    TONE_RANK = %i[bad warn good mute].freeze

    facet "status", "Status", value: ->(row) { status(row) }, order: :count
    facet "source", "Source", value: ->(row) { source(row) }
    facet "note", "Note", value: ->(row) { troubles(row) }, order: :count
    facet "coordinator", "Coordinator", value: ->(row) { lease(row) }, order: :count

    COLUMNS = [
      Sort::Column.new(key: "space", label: "Space", value: ->(row) { row["space"] }),
      Sort::Column.new(key: "source", label: "Source", value: ->(row) { source(row) }),
      Sort::Column.new(key: "coordinator", label: "Coordinator", value: ->(row) { row["holder"].to_s }),
      Sort::Column.new(key: "note", label: "Note", value: ->(row) { row["note"].to_s }),
      Sort::Column.new(key: "status", label: "Status", value: ->(row) { attention(row) }, type: "number")
    ].freeze
    # None chosen, as the kinds' pages: what needs attention first; by id within a status
    sorts COLUMNS, default: %w[status asc]

    # The rows the facets and the search match, in the order asked for (ties by id)
    def apply = @apply ||= sort.apply(super.sort_by { it["space"].to_s })

    private

    def text(row)
      tokens = ["source:#{self.class.source(row)}", "status:#{self.class.status(row).tr(" ", "-")}"]
      [*row.values_at("space", "dir", "note", "holder", "id"), *tokens].compact.join(" ").downcase
    end
  end
end
