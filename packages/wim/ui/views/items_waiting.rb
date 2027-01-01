# frozen_string_literal: true

module Views
  module Items
    # What waits on the person (anfs-xhlj S3 C, 15): every project's items with needs: person (not
    # done or dropped), the longest waiting first, each with its whole ask; then the messages for the
    # person (agm message ls --to person), each with its buttons, the answers its kind takes
    # (agm message answer, as a job: WimUi::Messages; a writer's only). On a desktop the items are a
    # list (J/K, Enter); on a phone one at a time (?at=), with Previous and Next, as a queue is
    # worked through.
    class Waiting < Phlex::HTML
      include Parts

      # results: [[project, wim list's result]]; at: the phone's card (from 0); multi: several
      # projects (each card names its own); may_act: the viewer may answer; answered: each message's
      # latest answer (Anfs::Jobs#latest: {id => job}); decisions: the proposed ones
      # (WimUi.proposed_decisions); drafts: the old ones (WimUi.old_drafts); overlap: agm job
      # overlap's result (by name), the files two or more jobs change
      def initialize(results:, messages:, at: 0, multi: false, may_act: false, answered: {}, decisions: [],
                     drafts: [], overlap: nil)
        @results = results
        @messages = messages
        @at = at
        @multi = multi
        @may_act = may_act
        @answered = answered || {}
        @decisions = decisions
        @drafts = drafts
        @overlap = overlap
      end

      def view_template
        @results.map(&:last).each { failure(it) unless it&.ok? }
        waiting = @results.flat_map do |project, result|
          result&.ok? ? WimUi.waiting(Array(result.rows)).map { [project, it] } : []
        end
        @waiting = waiting.sort_by { |_, item| WimUi.date(item.created_at) }
        @at = @at.clamp(0, [@waiting.size - 1, 0].max)
        here = WimUi.at(paths, "/items/waiting")
        @back = @at.zero? ? here : "#{here}?at=#{@at}" # an item's way back here
        section(class: "items-waiting-list max-w-3xl", aria_label: "Items waiting on you") do
          if @waiting.empty?
            next render(Views::Empty.new(title: "Nothing waits on you.", compact: true,
                                         description: "An item that needs you (needs: person) shows here."))
          end

          stepper
          @waiting.each_with_index { |(project, item), index| card(project, item, index) }
        end
        render WaitingMore.new(decisions: @decisions, drafts: @drafts, overlap: @overlap, multi: @multi)
        messages
      end

      private

      # The phone's: which of how many, Previous and Next
      def stepper
        div(class: "mb-3 flex items-center gap-2 sm:hidden") do
          step("Previous", @at - 1) if @at.positive?
          span(class: "flex-1 text-center text-sm text-muted-foreground tabular-nums") do
            "#{@at + 1} of #{@waiting.size}"
          end
          step("Next", @at + 1) if @at < @waiting.size - 1
        end
      end

      def step(label, at)
        render RubyUI::Link.new(href: "#{WimUi.at(paths, "/items/waiting")}?at=#{at}", variant: :outline, class: "min-h-11 px-4") { label }
      end

      def card(project, item, index)
        repo = project.repo
        render RubyUI::Card.new(class: "items-waiting mb-3 rounded-lg p-4 shadow-xs " \
                                       "#{"max-sm:hidden" unless index == @at}",
                                data: row_data(item, repo:)) do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-xs text-muted-foreground") do
            span(class: "font-mono") { item.id }
            span(class: "items-alias font-medium text-foreground") { item.name } if item.name
            span { "·" }
            span { item.unit_id.to_s }
            if @multi
              span { "·" }
              span { project.label }
            end
            span(class: "ml-auto tabular-nums", title: "created #{item.created_at}") do
              WimUi.age(item.created_at).then { it == "today" ? "today" : "#{it} ago" }
            end
          end
          a(href: item_href(item.id, repo), class: "mt-1 block text-base font-semibold leading-snug") do
            item.title
          end
          div(class: "mt-2 rounded-r-md border-l-4 border-warning bg-muted px-3 py-2") do
            render Views::Markdown.new(WimUi.ask(item))
          end
        end
      end

      # The messages for the person: agm's rows by name (no typed result), each a Hash
      def messages
        unless @messages&.ok?
          return p(class: "mt-6 text-sm text-muted-foreground") do
            "The messages could not be read: #{@messages.error}"
          end
        end

        rows = Array(@messages.rows)
        return render(Views::Empty.new(title: "No message waits on you.", compact: true, class: "mt-6")) if rows.empty?

        # its id the installed app's Messages shortcut's (anfs/ui's manifest: /admin/items/waiting#messages)
        section(class: "items-messages-list mt-6 max-w-3xl", aria_labelledby: "messages") do
          h2(id: "messages", class: "text-base font-semibold") { "Messages for you" }
          read_only unless @may_act
          ul(class: "items-messages m-0 mt-2 flex list-none flex-col gap-2 p-0") { rows.each { message(it) } }
        end
      end

      # A viewer who may not answer: whose answers count, and the command at a terminal
      def read_only
        p(class: "items-messages-readonly muted text-xs") do
          plain "Read-only here: this computer or a tailnet login in the writers list answers. At a terminal: "
          code { "agm message answer <id>" }
        end
      end

      def message(row)
        id = WimUi::Messages.field(row, "message")
        li(id: "message-#{id}", class: "items-message rounded-lg border border-border bg-card px-3 py-2.5",
           data: { kind: WimUi::Messages.field(row, "kind") }) do
          div(class: "flex flex-wrap items-start gap-x-3 gap-y-2") do
            div(class: "min-w-0 flex-1 basis-64") do
              p(class: "m-0 flex flex-wrap items-center gap-x-2 text-xs text-muted-foreground") do
                badge(WimUi::Messages.field(row, "kind"))
                span { WimUi::Messages.field(row, "space") }
                span { "·" }
                span(class: "tabular-nums") { "#{WimUi::Messages.field(row, "age")} ago" }
                span { "·" }
                span { WimUi::Messages.field(row, "status") }
                span(class: "font-mono") { id }
              end
              p(class: "m-0 mt-1 text-sm font-medium break-words") { WimUi::Messages.field(row, "what") }
            end
            buttons(id, row)
          end
          outcome(@answered[id])
        end
      end

      # One button per answer its kind takes: enabled for a writer while none of its answers runs
      def buttons(id, row)
        answers = WimUi::Messages.answers(row)
        return if answers.empty?

        job = @answered[id]
        div(class: "flex flex-wrap gap-2", role: "group", aria_label: "Answer #{id}") do
          answers.each_with_index { |answer, index| button_for(id, row, answer, primary: index.zero?, job:) }
        end
      end

      def button_for(id, row, answer, primary:, job:)
        confirm = WimUi::Messages.confirm(answer, row)
        form(method: "post", action: paths.message_answers_path(id), class: "m-0",
             data: confirm ? { turbo_confirm: confirm } : {}) do
          input(type: "hidden", name: "answer", value: answer)
          render RubyUI::Button.new(type: :submit, size: :sm, variant: primary ? :primary : :outline,
                                    disabled: !@may_act || job&.running?,
                                    class: "min-h-9 min-w-24 max-sm:min-h-11 " \
                                           "#{"text-destructive" if !primary && %w[refuse dismiss].include?(answer)}",
                                    title: WimUi::Messages.command(id, answer)) { answer.capitalize }
        end
      end

      # The last answer's: running (a link to it), or why it was not given (its last line: agm's
      # refusal, or the command to run at a terminal)
      def outcome(job)
        return unless job

        if job.running?
          p(class: "items-message-busy m-0 mt-2 text-xs text-muted-foreground", role: "status") do
            plain "Running "
            a(href: "/commands/#{job.id}") { code { job.title } }
            plain "…"
          end
        elsif Views::RowAction.failed?(job)
          p(class: "items-message-error m-0 mt-2 text-xs text-destructive", role: "alert") do
            a(href: "/commands/#{job.id}", class: "text-destructive underline") do
              job.output.last.to_s.empty? ? "#{job.title}: #{job.status}" : job.output.last
            end
          end
        end
      end
    end

    # What else waits on the person (elk step 7, 8): the decisions proposed (to accept or not), the
    # drafts made over a week ago (to make ready or drop), and a warning when two jobs change the
    # same files (agm job overlap: the later merges after the other). None of them: nothing said
    class WaitingMore < Phlex::HTML
      include Parts

      SHOWN = 5

      def initialize(decisions:, drafts:, overlap:, multi: false)
        @decisions = decisions
        @drafts = drafts
        @overlap = Array(overlap&.ok? ? overlap.rows : [])
        @multi = multi
      end

      def view_template
        overlap if @overlap.any?
        decisions if @decisions.any?
        drafts if @drafts.any?
      end

      private

      def overlap
        jobs = @overlap.flat_map { WimUi.fields(it)["jobs"] }.uniq
        p(class: "items-overlap mt-6 max-w-3xl rounded-md border-l-4 border-warning bg-muted px-3 py-2 text-sm") do
          plain "#{@overlap.size} files are changed by two or more of #{jobs.size} jobs: " \
                "they may conflict as they merge. "
          a(href: "/admin/jobs") { "Jobs" }
        end
      end

      def decisions
        href = WimUi.at(paths, "/docs/decisions?status=proposed")
        group("decisions", "Decisions proposed", href, @decisions) do |_, row|
          span(class: "font-mono text-xs text-muted-foreground") { row["id"].to_s }
          span(class: "min-w-0 flex-1 truncate") { row["title"].to_s }
          span(class: "text-xs text-muted-foreground") { [row["unit_id"], row["date"]].compact.join(" · ") }
        end
      end

      def drafts
        group("drafts", "Drafts over a week old", WimUi.at(paths, "/items?state=draft"), @drafts) do |project, item|
          span(class: "font-mono text-xs text-muted-foreground") { item.id }
          a(href: paths.item_path(item.id, repo: project.repo), class: "min-w-0 flex-1 truncate") { item.title }
          span(class: "text-xs tabular-nums text-muted-foreground") { "#{WimUi.age(item.created_at)} ago" }
        end
      end

      def group(id, title, href, rows, &line)
        section(class: "items-waiting-#{id} mt-6 max-w-3xl", aria_labelledby: "waiting-#{id}") do
          h2(id: "waiting-#{id}", class: "flex items-baseline gap-2 text-base font-semibold") do
            a(href:) { title }
            span(class: "text-sm font-normal tabular-nums text-muted-foreground") { rows.size.to_s }
          end
          ul(class: "m-0 mt-2 flex list-none flex-col gap-1 p-0") do
            rows.first(SHOWN).each { |row| li(class: "flex items-baseline gap-2 text-sm") { line.call(*row) } }
          end
          a(href:, class: "mt-1 block text-xs") { "and #{rows.size - SHOWN} more" } if rows.size > SHOWN
        end
      end
    end
  end
end
