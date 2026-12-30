# frozen_string_literal: true

module WimUi
  # Questions beside an item (anfs-nvjor; dsm FORMAT.md 2.10): dsm question list <id> --json's
  # rows and the answer panel's write (dsm answer, the plugin's action "answer"). The questions are
  # dsm's records (dsm.question.list, dsm.record.answer: called through anfs rpc, as any
  # tool's; anfs-rp3dk), read from items/<id>.qa.yml by dsm, never by the ui; the inbox of every
  # store's is dsm's plugin's (/questions).
  module Questions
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

    # An item's questions (dsm question list <id>), its rows as the panel reads them: Hashes, by
    # the JSON's keys (the SDK's typed rows, ListResult, to_h), as dsm's plugin's panel on a
    # notice's page takes its responses. By name: the SDK's typed dsm.question comes with its
    # schema made again (anfs-ts6zw)
    def call(id, repo) = ->(anfs) { anfs.call("dsm.question.list", { id:, store: repo }) }

    # Each item's open questions in a store (dsm question list --state open), {item id => count};
    # none when it cannot be read (the board shows no counts)
    def open_counts(plugin, repo)
      result = plugin.read("dsm.question.list", store: repo, state: OPEN.join(","))
      return {} unless result&.ok? && result.rows.is_a?(Array)

      result.rows.map { (it.respond_to?(:to_h) ? it.to_h : it).transform_keys(&:to_s)["record_id"] }.compact.tally
    end

    def hashes(result)
      return result unless result&.ok? && result.rows.is_a?(Array)

      result.with(rows: result.rows.map { it.respond_to?(:to_h) ? it.to_h.transform_keys(&:to_s) : it })
    end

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

    # dsm.record.answer, the typed call for the panel's form (params: subject, repo, q, act, value, note), nil
    # when it is not one: dsm checks the value against the question's type and options
    def answer(anfs, params)
      return unless valid?(params) && (said = said(params))

      anfs.dsm.record.answer(id: params["subject"], question: params["q"], store: params["repo"],
                             note: note(params), **said)
    end

    # What the form says besides its note: discuss, a value, or nothing more (a note alone); nil
    # when it says nothing
    def said(params)
      return { discuss: true } if params["act"] == "discuss"

      value = value_of(params["value"])
      return if value.nil? || value.size > TEXT_MAX
      return ({} if params.key?("note")) if value.empty?

      { value: }
    end

    def valid?(params)
      WimUi::REF.match?(params["subject"].to_s) && ID.match?(params["q"].to_s) &&
        ACTS.include?(params["act"] || "answer") && WimUi::REPO.match?(params["repo"].to_s) &&
        params["note"].to_s.size <= NOTE_MAX
    end

    # The form's note: its text, - when it was emptied (dsm takes the note out)
    def note(params)
      return unless params.key?("note")

      note = params["note"].to_s.strip
      note.empty? ? "-" : note
    end

    # The form's value: a multi's checkboxes (a list, - for none), else the field's text
    def value_of(value)
      case value
      when Array then value.map(&:to_s).reject(&:empty?).then { it.empty? ? "-" : it.join(",") }
      when nil then "-"
      when String then value.strip
      end
    end
  end
end
