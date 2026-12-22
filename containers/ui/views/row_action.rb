# frozen_string_literal: true

module Views
  # A kind's row action (Kind#action): the one verb that moves the row out of its state, as a
  # form the verb on the row (Kind#action_request: DELETE /<kind>/<subject>, POST
  # /<kind>/<subject>/<verb>), which Turbo sends with the page's CSRF token; while its command
  # runs, a link to it; after it failed, the failure beside the button. A kind's panel (Panel)
  # and a list page of its own (Skills) render it; Reason is the failure's last line, under the
  # row's first cell. RowAction.for is the one place a row's action is decided: a kind's panel, a
  # list page, a show page and a space's repositories all ask it.
  #
  #   render Views::RowAction.new(kind:, verb: "install", subject: "anfs/pmm-images", job:, back: "q=pmm")
  #   render Views::RowAction.for(kind:, row:, jobs:, back:)   # nil: nothing to offer
  class RowAction < Phlex::HTML
    # The actions that ask first: a removal, and a push (it leaves the machine); a fix asks too
    CONFIRM = %w[remove push].freeze

    # The row's action (Kind#action), or its fix (fix: true, Kind#fix: labelled as the kind says, and
    # confirmed), with its subject's latest job; nil when it offers none, or jobs is nil (a viewer who
    # may not act)
    # refresh: the page that shows it is refreshed whole after (App#acted), not a kind's panel
    def self.for(kind:, row:, jobs:, back: "", fix: false, refresh: false) # rubocop:disable Metrics/ParameterLists
      decide = fix ? kind.fix : kind.action
      return unless row && jobs && decide

      verb, subject, label = decide[row]
      new(kind:, verb:, subject:, job: jobs[subject], back:, label:, confirm: fix, refresh:) if verb
    end

    # A command that needs a terminal did not fail, but did not happen either: say what to run.
    def self.failed?(job) = ["failed", Anfs::Jobs::NEEDS_TERMINAL_STATUS].include?(job&.status)

    # job: the subject's latest (Anfs::Jobs#latest's), or nil; back: the page's query, which the
    # answer renders the same page with
    # label: the button's word (the verb's, capitalised, when nil); confirm: ask first, whatever
    # the verb
    def initialize(kind:, verb:, subject:, job: nil, back: "", label: nil, confirm: false, refresh: false) # rubocop:disable Metrics/ParameterLists
      @kind = kind
      @verb = verb
      @subject = subject
      @job = job
      @back = back.to_s
      @label = label || verb.capitalize
      @confirm = confirm
      @refresh = refresh
    end

    def view_template
      return a(href: "/commands/#{@job.id}", class: "busy") { "#{@job.verb}…" } if @job&.running?

      if self.class.failed?(@job)
        a(href: "/commands/#{@job.id}", class: "tone-bad", title: @job.output.last) { "#{@job.verb} #{@job.status}" }
      end
      method, path = request_of
      form(method:, action: path, data: confirmation) do
        input(type: "hidden", name: "back", value: @back) unless @back.empty?
        input(type: "hidden", name: "refresh", value: "1") if @refresh
        render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm,
                                  class: "h-7 min-w-17 px-2.5 #{"text-destructive" if @verb == "remove"}") do
          @label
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

    # Where it posts: the app's (App#row_request: a space of the page's organisation at its own
    # path, anfs-r569a), else the kind's (rendered outside an app: a test's)
    def request_of
      app = context[:app]
      app.respond_to?(:row_request) ? app.row_request(@kind, @verb, @subject) : @kind.action_request(@verb, @subject)
    end

    def confirmation = @confirm || CONFIRM.include?(@verb) ? { turbo_confirm: "#{@label} #{@subject}?" } : {}
  end
end
