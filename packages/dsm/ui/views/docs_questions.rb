# frozen_string_literal: true

module Views
  # The inbox (/questions): every open question of every project, the oldest asked first, a list
  # page of anfs/ui's parts (DsmUi::QuestionFilters, a FilterSidebar, a ListTable in a ListPage). A
  # row's question opens it on its item's page (wim's plugin's), at its form. Reads the files
  # through dsm question list now; the index once anfs-adru2 lands.
  module Questions
    FRAME = "questions-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze
    PATH = "/questions"

    class Sidebar < Views::FilterSidebar
      ID = "question-filters"

      def initialize(filters:, path: PATH) = super(filters:, id: ID, path:, frame: FRAME)

      private

      def hidden_fields
        not_fields
        order_fields
      end

      def sections
        search(value: @filters.query, placeholder: "Search questions…", label: "Search the questions",
               max: DsmUi::QuestionFilters::QUERY_MAX)
        DsmUi::QuestionFilters.facets.each do |facet|
          next if @filters.known(facet).empty?

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: 8)
        end
      end
    end

    class Table < Views::ListTable
      include Views::Docs::Parts

      COLUMNS = [
        Column.new(key: "prompt", label: "Question"),
        Column.new(key: "item", label: "Item", width: "w-56 max-md:hidden"),
        Column.new(key: "type", label: "Type", width: "w-20 max-lg:hidden"),
        Column.new(key: "asked_by", label: "Asked by", width: "w-32 max-lg:hidden"),
        Column.new(key: "asked", label: "Asked", width: "w-24")
      ].freeze
      CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"

      def initialize(filters:, sidebar:, params: {})
        super(filters:, sidebar:, columns: COLUMNS, params:, name: "questions", noun: "questions")
      end

      private

      def records = @filters.sort.apply(@filters.shown)

      def none_text = @filters.any? ? "No question matches. " : "No question waits on you. "

      def row(question)
        href = "#{item_href(question["record_id"], question["repo"])}##{DsmUi::Questions.anchor(question)}"
        tr(class: "questions-row border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-col " \
                  "max-sm:gap-0.5 max-sm:px-3 max-sm:py-2") do
          td(class: CELL) do
            a(href:, class: "font-medium") do
              span(class: "mr-1 font-mono text-xs text-muted-foreground") { question["id"] }
              plain question["prompt"].to_s
            end
            span(class: "ml-2") { badge(question["state"]) } unless question["state"] == "open"
          end
          td(class: "#{CELL} max-md:hidden") do
            a(href: item_href(question["record_id"], question["repo"]), class: "font-mono text-xs") do
              question["record_id"]
            end
            div(class: "truncate text-xs text-muted-foreground") { question["title"].to_s }
          end
          td(class: "#{CELL} text-muted-foreground max-lg:hidden") { question["kind"] }
          td(class: "#{CELL} text-muted-foreground max-lg:hidden") { question["asked_by"].to_s }
          td(class: "#{CELL} text-muted-foreground tabular-nums") do
            age = DsmUi.age(DsmUi::Questions.asked_on(question))
            age.nil? || age == "today" ? plain(age.to_s) : plain("#{age} ago")
          end
        end
      end
    end

    # The page: its frame (the sidebar's form and links reload it), the list beside its filters, and
    # a project whose questions could not be read said above it
    class Page < Phlex::HTML
      include Views::Docs::Parts

      register_element :turbo_frame

      def initialize(filters:, failures: [], params: {})
        @filters = filters
        @failures = failures
        @params = params
      end

      def view_template
        sidebar = Sidebar.new(filters: @filters, path: DsmUi.at(paths, PATH))
        section(id: "questions") do
          turbo_frame(id: FRAME, target: "_top") do
            @failures.each { failure(it) }
            render(Views::ListPage.new(filters: @filters, sidebar:, noun: "questions", name: "questions",
                                       title: "Questions")) do
              render Table.new(filters: @filters, sidebar:, params: @params)
            end
          end
        end
      end
    end
  end
end
