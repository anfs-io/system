# frozen_string_literal: true

# The reports list's model (anfs/ui's Anfs::Facets): each filter declared once, its choices the
# rows' own, every choice in the query string (?definition=anfs/release-notes&window=2026-12).
module RsmUi
  def self.column(key, label, type: nil, &value) = Anfs::Sort::Column.new(key:, label:, type:, value:)

  # The reports (rsm report list): by their definition (none: written by hand) and the month their
  # window ends in (none: no window); newest first, by when each was written
  class Filters < Anfs::Facets
    facet "definition", "Definition", value: lambda(&:definition)
    facet "window", "Window", value: ->(row) { row.window_to_at.to_s[/\A\d{4}-\d{2}/] }
    sorts [RsmUi.column("name", "Report", &:name),
           RsmUi.column("definition", "Definition") { it.definition.to_s },
           RsmUi.column("window", "Window") { it.window_to_at.to_s },
           RsmUi.column("generated", "Written") { it.generated_at.to_s },
           RsmUi.column("done", "Done", type: "number", &:done),
           RsmUi.column("dropped", "Dropped", type: "number", &:dropped),
           RsmUi.column("added", "Added", type: "number", &:added),
           RsmUi.column("findings", "Findings", type: "number") { it.findings_count.to_i }],
          default: %w[generated desc]

    def text(row) = "#{row.id} #{row.name} #{row.definition} #{row.entry}".downcase
  end
end
