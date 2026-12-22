# frozen_string_literal: true

# The Agents plugin's list models (anfs/ui's Anfs::Facets): each filter declared once, its choices
# the rows' own, every choice in the query string (?space=anfs/marketing&state=crashed).
module AgmUi
  def self.column(key, label, type: nil, &value) = Anfs::Sort::Column.new(key:, label:, type:, value:)

  # A space's long-running agents (agm status)
  class AgentFilters < Anfs::Facets
    facet "space", "Space"
    facet "state", "State", value: :state.to_proc
    facet "session", "Session", fixed: %w[interactive headless]
    facet "harness", "Harness"
    sorts [AgmUi.column("agent", "Agent", &:agent), AgmUi.column("state", "State", &:state),
           AgmUi.column("spent", "Spent", type: "number", &:spend),
           AgmUi.column("since", "Since", type: "time", &:since)], default: %w[agent asc]
  end

  # The agents the sources define (agm list)
  class DefinitionFilters < Anfs::Facets
    facet "status", "Status", fixed: %w[ok invalid refused]
    facet "run", "Runs", fixed: %w[always event]
    facet "harness", "Harness"
    facet "organization", "Organisation"
    sorts [AgmUi.column("agent", "Agent", &:agent), AgmUi.column("status", "Status", &:status),
           AgmUi.column("harness", "Harness", &:harness)], default: %w[agent asc]
  end

  # The harnesses (agm harness list)
  class HarnessFilters < Anfs::Facets
    facet "status", "Status"
    sorts [AgmUi.column("harness", "Harness", &:harness), AgmUi.column("status", "Status", &:status),
           AgmUi.column("version", "Version", type: "version", &:version)], default: %w[harness asc]
  end

  # The session hosts (agm host list)
  class HostFilters < Anfs::Facets
    facet "status", "Status"
    sorts [AgmUi.column("host", "Host", &:host), AgmUi.column("status", "Status", &:status)], default: %w[host asc]
  end

  # What is declared against what each harness has (agm check)
  class DriftFilters < Anfs::Facets
    facet "status", "Status", fixed: %w[ok missing partial replaced skipped]
    facet "harness", "Harness"
    facet "part", "Part"
    facet "scope", "Scope"
    sorts [AgmUi.column("harness", "Harness", &:harness), AgmUi.column("part", "Part", &:part),
           AgmUi.column("scope", "Scope", &:scope), AgmUi.column("status", "Status", &:status)]
  end
end
