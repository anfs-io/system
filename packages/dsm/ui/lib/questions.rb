# frozen_string_literal: true

module DsmUi
  # The questions asked of the person about a record (anfs-nvjor; dsm FORMAT.md 2.10): dsm question
  # list --json's rows, the inbox's filters, and what the answer panel (an item's page is wim's
  # plugin's; a notice's responses here) says of a question. The rows are read from each project's
  # <id>.qa.yml by dsm (files now; the index once anfs-adru2 lands), never by the ui.
  module Questions
    TYPES = %w[bool select multi text].freeze
    STATES = %w[open answered discuss withdrawn].freeze
    # What waits on the person: asked, not answered
    OPEN = %w[open].freeze
    # A question's id, as dsm numbers them
    ID = /\AQ[1-9][0-9]{0,3}\z/
    # What the panel's buttons do: answer (state answered), discuss (back to a conversation)
    ACTS = %w[answer discuss].freeze
    STATE_TONES = { "open" => "warn", "discuss" => "warn" }.freeze
    NOTE_MAX = 4000
    TEXT_MAX = 20_000

    module_function

    # Every project's questions: [[project, row]], the oldest asked first; a project whose read
    # failed gives none (the page says so: results)
    def everywhere(results)
      pairs = results.flat_map { |project, result| result&.ok? ? Array(result.rows).map { [project, it] } : [] }
      pairs.sort_by { |_, row| [row["asked_at"].to_s, row["record_id"].to_s, number(row)] }
    end

    # By name: the SDK's typed dsm.question comes with its schema made again (anfs-ts6zw)
    def results(plugin, projects)
      projects.map { |proj| [proj, plugin.read("dsm.question.list", store: proj.repo)] }
    end

    def number(row) = row["id"].to_s.delete_prefix("Q").to_i

    # A row with its project, for the inbox's facets and links: a Hash by the JSON's keys (the SDK's
    # typed row, ListResult, to_h), as the facets and the panel read it
    def with_project(project, row) = row_hash(row).merge("project" => project.name, "repo" => project.repo)

    def row_hash(row) = row.respond_to?(:to_h) ? row.to_h.transform_keys(&:to_s) : row

    # An answer as text: true/false as Yes/No, a list joined, nil none
    def answer_text(row)
      value = row["value"]
      case value
      when true then "Yes"
      when false then "No"
      when Array then value.empty? ? "None" : value.join(", ")
      when nil then nil
      else value.to_s
      end
    end

    # The anchor of a question on its item's page
    def anchor(row) = "qa-#{row["id"]}"

    # The day it was asked (asked_at's date), for DsmUi.age
    def asked_on(row) = row["asked_at"].to_s[0, 10]

    # The answer panel's note (a notice's response's comment: Notices.respond): its text, - when
    # it was emptied (dsm takes the note out). An item's answers are wim's plugin's write (its
    # action "answer", dsm.record.answer)
    def note(params)
      return unless params.key?("note")

      note = params["note"].to_s.strip
      note.empty? ? "-" : note
    end
  end

  # The inbox's filters (/questions): anfs/ui's Anfs::Facets over every project's rows. Open
  # questions only unless a state filter asks for more.
  class QuestionFilters < Anfs::Facets
    COLUMNS = [
      Anfs::Sort::Column.new(key: "prompt", label: "Question", value: ->(row) { row["prompt"] }),
      Anfs::Sort::Column.new(key: "item", label: "Item", value: ->(row) { row["record_id"] }),
      Anfs::Sort::Column.new(key: "type", label: "Type", value: ->(row) { row["kind"] }),
      Anfs::Sort::Column.new(key: "asked_by", label: "Asked by", value: ->(row) { row["asked_by"] }),
      Anfs::Sort::Column.new(key: "asked", label: "Asked", type: "time", value: ->(row) { row["asked_at"] })
    ].freeze

    # the rows as Questions.with_project makes them: Hashes by the JSON's keys, with the project added
    facet "state", "State", fixed: Questions::STATES, value: ->(row) { row["state"] }
    facet "project", "Project", value: ->(row) { row["project"] }
    facet "unit", "Unit", value: ->(row) { row["unit_id"] }
    facet "item", "Item", value: ->(row) { row["record_id"] }
    facet "type", "Type", fixed: Questions::TYPES, value: ->(row) { row["kind"] }
    facet "asked_by", "Asked by", value: ->(row) { row["asked_by"] }
    sorts COLUMNS, default: %w[asked asc]

    def self.link_order = %i[facets query order per]

    def href(path, **) = DsmUi.with_query(path, pairs(**))

    # Open only, unless a state filter is set
    def shown = @selected.key?("state") ? apply : apply.select { Questions::OPEN.include?(it["state"]) }

    private

    def text(row) = "#{row["record_id"]} #{row["id"]} #{row["prompt"]} #{row["title"]}".downcase
  end
end
