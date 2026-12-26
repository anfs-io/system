# frozen_string_literal: true

module Views
  module Docs
    # The answer panel (anfs-nvjor; dsm FORMAT.md 2.10), here a notice's (Views::Register::Notice:
    # its questions to the spaces it addresses, their responses posted to /register/<id>/responses,
    # dsm notice respond as a job; anfs-zil8n). Each question a form of its own (a partial save: what
    # is answered is saved, the rest stays open); the page is drawn again when it ends. wim's plugin
    # draws the same panel for an item's questions (its own copy: a plugin requires none of
    # another's files; anfs-rp3dk). bool a checkbox, select a
    # select, multi checkboxes, text a textarea; every one a note, and Discuss (back to a
    # conversation). What is answered says by whom and when, and can be changed. A viewer who may
    # not act reads the answers only.
    class Answers < Phlex::HTML
      include Parts

      FIELD = "w-full rounded-md border border-input bg-background px-2 py-1.5 text-sm"

      # action: where a form posts (a notice's responses: the path names the store), title: the heading
      def initialize(result:, id:, action:, may_act: true, title: "Questions")
        @result = result
        @id = id
        @may_act = may_act
        @action = action
        @title = title
      end

      def view_template
        # quietly: every item's page reads its questions, and an older dsm has no such verb
        unless @result.nil? || @result.ok?
          return p(class: "items-qa-failed muted text-xs", title: @result.error.to_s) do
            "Its questions could not be read."
          end
        end

        rows = Array(@result&.rows)
        return if rows.empty?

        open = rows.count { DsmUi::Questions::OPEN.include?(it["state"]) }
        section(id: "qa", class: "items-qa", aria_label: @title) do
          header(class: "items-qa-head flex items-baseline gap-2") do
            h2(class: "m-0 text-[15px] font-semibold") { @title }
            span(class: "items-qa-count text-xs text-muted-foreground tabular-nums") do
              open.zero? ? "all answered" : "#{open} of #{rows.size} open"
            end
          end
          p(class: "items-qa-readonly muted text-xs") { "Read-only here." } unless @may_act
          rows.each { question(it) }
        end
      end

      private

      def question(row)
        article(id: DsmUi::Questions.anchor(row), class: "items-qa-q", data: { state: row["state"] }) do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-xs text-muted-foreground") do
            span(class: "font-mono font-medium text-foreground") { row["id"] }
            span { row["type"] }
            badge(row["state"], DsmUi::Questions::STATE_TONES.fetch(row["state"], "mute"))
          end
          div(class: "items-qa-prompt mt-1 text-sm") { render Views::Markdown.new(row["prompt"].to_s) }
          editable?(row) ? form_of(row) : answered(row)
          said(row)
        end
      end

      def editable?(row) = @may_act && row["state"] != "withdrawn"

      # Read only: the answer and the note
      def answered(row)
        text = DsmUi::Questions.answer_text(row)
        p(class: "items-qa-answer m-0 mt-1 text-sm font-medium") { text } if text
        p(class: "items-qa-note m-0 mt-1 text-sm text-muted-foreground") { row["note"] } if row["note"]
      end

      # Who answered, and when; who asked
      def said(row)
        p(class: "items-qa-said m-0 mt-1 text-xs text-muted-foreground") do
          if row["answered_by"]
            plain "#{row["state"] == "answered" ? "Answered" : row["state"].capitalize} by #{row["answered_by"]}, "
            time(datetime: row["answered_at"]) { row["answered_at"].to_s.sub("T", " ")[0, 16] }
            plain ". "
          end
          plain "Asked by #{row["asked_by"]}" if row["asked_by"]
          plain ", round #{row["round"]}" if row["round"]
        end
      end

      def form_of(row)
        form(method: "post", action: @action,
             class: "items-qa-form mt-2 flex flex-col gap-2") do
          input(type: "hidden", name: "q", value: row["id"])
          field(row)
          label(class: "flex flex-col gap-1 text-xs text-muted-foreground") do
            span { "Note" }
            textarea(name: "note", rows: 2, maxlength: DsmUi::Questions::NOTE_MAX, class: FIELD,
                     aria_label: "#{row["id"]}: a note") { row["note"].to_s }
          end
          div(class: "flex flex-wrap gap-2") do
            render RubyUI::Button.new(type: :submit, size: :sm, name: "act", value: "answer",
                                      title: "dsm answer #{@id} #{row["id"]} ...") { "Save" }
            render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm, name: "act", value: "discuss",
                                      title: "dsm answer #{@id} #{row["id"]} --discuss") { "Discuss" }
          end
        end
      end

      def field(row)
        case row["type"]
        when "bool" then bool(row)
        when "select" then select_of(row)
        when "multi" then multi(row)
        else
          textarea(name: "value", rows: 3, maxlength: DsmUi::Questions::TEXT_MAX, class: FIELD,
                   aria_label: "#{row["id"]}: your answer") { row["value"].to_s }
        end
      end

      # Unticked is No: the hidden false goes when the box does not
      def bool(row)
        input(type: "hidden", name: "value", value: "false")
        label(class: "flex min-h-9 items-center gap-2 text-sm") do
          input(type: "checkbox", name: "value", value: "true", checked: row["value"] == true,
                class: "size-4 accent-[var(--accent)]")
          span { "Yes" }
        end
      end

      def select_of(row)
        render RubyUI::NativeSelect.new(name: "value", class: "h-9 bg-background",
                                        aria_label: "#{row["id"]}: choose") do
          option(value: "", selected: row["value"].nil?) { "Choose…" }
          Array(row["options"]).each { |choice| option(value: choice, selected: row["value"] == choice) { choice } }
        end
      end

      def multi(row)
        chosen = Array(row["value"])
        fieldset(class: "m-0 flex flex-col gap-1 border-0 p-0") do
          legend(class: "sr-only") { "#{row["id"]}: choose any" }
          Array(row["options"]).each do |option|
            label(class: "flex min-h-8 items-center gap-2 text-sm") do
              input(type: "checkbox", name: "value[]", value: option, checked: chosen.include?(option),
                    class: "size-4 accent-[var(--accent)]")
              span { option }
            end
          end
        end
      end
    end
  end
end
