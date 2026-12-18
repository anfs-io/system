# frozen_string_literal: true

require_relative "facets"
require_relative "kinds"

module Anfs
  # Skills' filters (anfs-ewljy), an Anfs::Facets over `psm list`'s rows (core AGENTS.md's keys
  # table): the status, the source (a linked skill's source alias, an npx skill's repo), how it
  # is installed (link, npx) and who asked (each claim of by:, a comma list: manual,
  # stack:<source>/<stack>). q is words, each in the address, the name, the
  # path, the claims, or a token Home's lines link with (status:missing-src, source:core).
  #
  #   /skills?status=partial&source=core&by=manual&q=ui&sort=skill&dir=asc
  class SkillFilters < Facets
    KIND = KINDS.fetch("skills")

    # A row's source: the alias before a linked skill's /, the repo before an npx skill's :
    def self.source(row)
      skill = row["skill"].to_s
      row["how"] == "npx" ? skill.split(":", 2).first : skill.split("/", 2).first
    end

    def self.claims(row) = row["by"].to_s.split(",").map(&:strip).reject(&:empty?)

    def self.status(row) = KIND.status[row].to_s

    # What sorts by status: the bad first, then the warnings, the good, the rest; each tone's
    # statuses in the kind's order
    def self.attention(row)
      status = status(row)
      (TONE_RANK.index(Anfs.tone(status)) * 100) + (KIND.meanings.keys.index(status) || 99)
    end

    TONE_RANK = %i[bad warn good mute].freeze

    # Only the statuses the rows have, the most frequent first
    facet "status", "Status", value: ->(row) { status(row) }, order: :count
    facet "source", "Source", value: ->(row) { source(row) }
    facet "how", "Installed by", value: ->(row) { row["how"] }
    facet "by", "Asked for by", value: ->(row) { claims(row) }, order: :count

    COLUMNS = [
      Sort::Column.new(key: "skill", label: "Skill", value: ->(row) { row["name"] || row["skill"] }),
      Sort::Column.new(key: "source", label: "Source", value: ->(row) { source(row) }),
      Sort::Column.new(key: "how", label: "How", value: ->(row) { row["how"] }),
      Sort::Column.new(key: "by", label: "Asked for by", value: ->(row) { claims(row).join(", ") }),
      Sort::Column.new(key: "status", label: "Status", value: ->(row) { attention(row) }, type: "number")
    ].freeze
    # None chosen, as the kinds' pages: what needs attention first; by name within a status
    sorts COLUMNS, default: %w[status asc]

    # The rows the facets and the search match, in the order asked for (ties by name)
    def apply = @apply ||= sort.apply(super.sort_by { [(it["name"] || it["skill"]).to_s.downcase, it["skill"].to_s] })

    private

    def text(row)
      tokens = ["source:#{self.class.source(row)}", "status:#{self.class.status(row).tr(" ", "-")}"]
      [*row.values_at("skill", "name", "how", "by", "path"), *tokens].compact.join(" ").downcase
    end
  end
end
