# frozen_string_literal: true

module WimUi
  # The messages for the person on Waiting on you (anfs-mhofg Q4): agm message ls --to person
  # --json's rows (agm.message.list by name: Hashes), each answered by its buttons, one per answer
  # its kind takes (agm message answer <id> <answer>: agm.message.answer, the write grant, as the
  # plugin's action "message", a job). agm decides: whether the answer fits the message, whether
  # it is given here or only at a terminal (a policy, a push under push: person), and what anfsd
  # then does; a refusal is the job's last line, beside the buttons. The page asks first (the
  # browser's confirm), so the call says -y.
  module Messages
    # A message's id as agm takes it: its last 8 characters or more (agm message ls's MESSAGE)
    ID_PATTERN = "[0-9a-f-]{8,36}"
    ID = /\A#{ID_PATTERN}\z/
    # The answers a kind takes, as agm message answer's verbs, first the one that moves it on
    ANSWERS = {
      "approval" => %w[approve refuse],
      "unhandled" => %w[redispatch dismiss],
      "note" => %w[done],
      "report" => %w[done]
    }.freeze
    VERBS = ANSWERS.values.flatten.uniq.freeze
    # What the browser asks before an answer (none: given at once), %s the message's what
    ASKS = {
      "approve" => "Approve %s? anfsd runs its steps (agm message show lists them).",
      "refuse" => "Refuse %s? Its run ends canceled; its job stays.",
      "redispatch" => "Redispatch %s? A headless session runs for it.",
      "dismiss" => "Dismiss %s? Nobody will handle it."
    }.freeze

    module_function

    # The answers a row's kind takes (none for a kind agm adds later: it is shown, not answered)
    def answers(row) = ANSWERS.fetch(field(row, "kind"), [])

    # A row's field: rows are Hashes by agm's JSON keys (or a typed row)
    def field(row, key) = (row.respond_to?(:to_h) ? row.to_h.transform_keys(&:to_s)[key] : nil).to_s

    def confirm(answer, row)
      ask = ASKS[answer]
      return unless ask

      what = [field(row, "what"), field(row, "space")].reject(&:empty?).join(" in ")
      format(ask, what.empty? ? field(row, "message") : what)
    end

    # The command a button runs, its title
    def command(id, answer) = "agm message answer #{id} #{answer}"

    # agm.message.answer, the typed call for a button (params: subject, the message's id; answer),
    # nil when it is not one: the id's shape and a verb agm has; agm checks the rest
    def answer(anfs, params)
      id, answer = params.values_at("subject", "answer")
      return unless ID.match?(id.to_s) && VERBS.include?(answer)

      anfs.agm.message.answer(id:, verb: answer, via: "ui", yes: true)
    end
  end
end
