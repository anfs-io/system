# frozen_string_literal: true

# The Harnesses plugin's list models (anfs/ui's Anfs::Facets): each filter declared once, its
# choices the rows' own, every choice in the query string (?status=fail&harness=h1).
module AgmUi
  def self.column(key, label, type: nil, &value) = Anfs::Sort::Column.new(key:, label:, type:, value:)

  # The harnesses (agm harness list)
  class HarnessFilters < Anfs::Facets
    facet "status", "Status"
    sorts [AgmUi.column("harness", "Harness", &:harness), AgmUi.column("status", "Status", &:status),
           AgmUi.column("version", "Version", type: "version", &:version)], default: %w[harness asc]
  end

  # The jobs (agm job list): one piece of work in its worktrees each
  class JobFilters < Anfs::Facets
    facet "status", "Status", value: lambda(&:state), fixed: %w[missing dirty ahead clean merged]
    facet "repo", "Repo", value: lambda(&:repo_names), order: :count
    sorts [AgmUi.column("job", "Job", &:job), AgmUi.column("status", "Status", &:state),
           AgmUi.column("number", "Number", type: "number") { it.number.to_i }], default: %w[job asc]

    def text(row) = "#{row.job} #{row.branch} #{row.repo_names.join(" ")}".downcase
  end

  # What is declared against what each harness has (agm installation validate)
  class DriftFilters < Anfs::Facets
    facet "status", "Status", fixed: %w[ok warn fail skip]
    facet "harness", "Harness"
    facet "part", "Part"
    facet "scope", "Scope"
    sorts [AgmUi.column("harness", "Harness", &:harness), AgmUi.column("part", "Part", &:part),
           AgmUi.column("scope", "Scope", &:scope), AgmUi.column("status", "Status", &:status)]
  end
end
