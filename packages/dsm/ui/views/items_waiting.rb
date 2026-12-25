# frozen_string_literal: true

module Views
  module Items
    # What waits on the person (anfs-xhlj S3 C, 15): every project's items with needs: person (not
    # done or dropped), the longest waiting first, each with its whole ask; then the messages for the
    # person (agm message ls --to person; answered with agm message answer). On a desktop they are a
    # list (J/K, Enter); on a phone
    # one at a time (?at=), with Previous and Next, as a queue is worked through.
    class Waiting < Phlex::HTML
      include Parts

      # results: [[project, dsm list's result]]; at: the phone's card (from 0); multi: several
      # projects (each card names its own)
      def initialize(results:, messages:, at: 0, multi: false)
        @results = results
        @messages = messages
        @at = at
        @multi = multi
      end

      def view_template
        @results.map(&:last).each { failure(it) unless it&.ok? }
        waiting = @results.flat_map do |project, result|
          result&.ok? ? DsmUi.waiting(Array(result.rows)).map { [project, it] } : []
        end
        @waiting = waiting.sort_by { |_, item| DsmUi.date(item.created) }
        @at = @at.clamp(0, [@waiting.size - 1, 0].max)
        here = DsmUi.at(paths, "/items/waiting")
        @back = @at.zero? ? here : "#{here}?at=#{@at}" # an item's way back here
        section(class: "items-waiting-list max-w-3xl", aria_label: "Items waiting on you") do
          next p(class: "text-sm text-muted-foreground") { "Nothing waits on you." } if @waiting.empty?

          stepper
          @waiting.each_with_index { |(project, item), index| card(project, item, index) }
        end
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
        render RubyUI::Link.new(href: "#{DsmUi.at(paths, "/items/waiting")}?at=#{at}", variant: :outline, class: "min-h-11 px-4") { label }
      end

      def card(project, item, index)
        repo = project.repo
        render RubyUI::Card.new(class: "items-waiting mb-3 rounded-lg p-4 shadow-xs " \
                                       "#{"max-sm:hidden" unless index == @at}",
                                data: row_data(item, repo:)) do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-xs text-muted-foreground") do
            span(class: "font-mono") { item.id }
            span(class: "items-alias font-medium text-foreground") { item.alias } if item.alias
            span { "·" }
            span { item.unit.to_s }
            if @multi
              span { "·" }
              span { project.label }
            end
            span(class: "ml-auto tabular-nums", title: "created #{item.created}") do
              DsmUi.age(item.created).then { it == "today" ? "today" : "#{it} ago" }
            end
          end
          a(href: item_href(item.id, repo), class: "mt-1 block text-base font-semibold leading-snug") do
            item.title
          end
          div(class: "mt-2 rounded-r-md border-l-4 border-warning bg-muted px-3 py-2") do
            render Views::Markdown.new(DsmUi.ask(item))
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
        return p(class: "mt-6 text-sm text-muted-foreground") { "No message waits on you." } if rows.empty?

        # its id the installed app's Messages shortcut's (anfs/ui's manifest: /admin/items/waiting#messages)
        h2(id: "messages", class: "mt-6 text-base font-semibold") { "Messages for you" }
        p(class: "muted") do
          plain "Answered with "
          code { "agm message answer <id>" }
        end
        div(class: "scroll") do
          table(class: "items-messages") do
            rows.each do |row|
              tr do
                %i[message kind space what age status].each { |key| td { plain row.public_send(key).to_s } }
              end
            end
          end
        end
      end
    end
  end
end
