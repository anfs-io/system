# frozen_string_literal: true

module Views
  # A kind's row action (Kind#action): the one verb that moves the row out of its state, as a
  # form the verb on the row (Kind#action_request: DELETE /<kind>/<subject>, POST
  # /<kind>/<subject>/<verb>), which Turbo sends with the page's CSRF token; while its command
  # runs, a link to it; after it failed, the failure beside the button. A kind's panel (Panel)
  # and a list page of its own (Skills) render it; Reason is the failure's last line, under the
  # row's first cell.
  #
  #   render Views::RowAction.new(kind:, verb: "install", subject: "core/pmm-images", job:, back: "q=pmm")
  class RowAction < Phlex::HTML
    # The actions that ask first: a removal, and a push (it leaves the machine).
    CONFIRM = %w[remove push].freeze

    # A command that needs a terminal did not fail, but did not happen either: say what to run.
    def self.failed?(job) = ["failed", Anfs::Jobs::NEEDS_TERMINAL_STATUS].include?(job&.status)

    # job: the subject's latest (Anfs::Jobs#latest's), or nil; back: the page's query, which the
    # answer renders the same page with
    def initialize(kind:, verb:, subject:, job: nil, back: "")
      @kind = kind
      @verb = verb
      @subject = subject
      @job = job
      @back = back.to_s
    end

    def view_template
      return a(href: "/commands/#{@job.id}", class: "busy") { "#{@job.verb}…" } if @job&.running?

      if self.class.failed?(@job)
        a(href: "/commands/#{@job.id}", class: "tone-bad", title: @job.output.last) { "#{@job.verb} #{@job.status}" }
      end
      method, path = @kind.action_request(@verb, @subject)
      form(method:, action: path, data: confirmation) do
        input(type: "hidden", name: "back", value: @back) unless @back.empty?
        render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm,
                                  class: "h-7 min-w-17 px-2.5 #{"text-destructive" if @verb == "remove"}") do
          @verb.capitalize
        end
      end
    end

    # Why the last attempt on a row failed: its output's last line, a link to the command
    class Reason < Phlex::HTML
      def initialize(job:)
        @job = job
      end

      def view_template
        return unless RowAction.failed?(@job) && @job.output.any?

        a(href: "/commands/#{@job.id}", class: "reason") { @job.output.last }
      end
    end

    private

    def confirmation = CONFIRM.include?(@verb) ? { turbo_confirm: "#{@verb.capitalize} #{@subject}?" } : {}
  end
end
