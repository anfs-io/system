# frozen_string_literal: true

module Views
  # The register (anfs-zil8n; dsm FORMAT.md 2.12): every notice of the register the page's store's
  # space resolves to, as posted (/register: dsm notice list --store <store>, a list page of
  # anfs/ui's parts: DsmUi::NoticeFilters, a FilterSidebar, a ListTable in a ListPage), and one
  # notice (/register/<id>: dsm notice show): what it says, each addressed space's status (RACI),
  # what names it, and the answer panel (Views::Docs::Answers) for the Responsible and Consulted
  # spaces' responses, posted to /register/<id>/responses (dsm notice respond, as a job).
  module Register
    FRAME = "register-page"
    LINK = { turbo_frame: FRAME, turbo_action: "advance" }.freeze
    PATH = "/register"
    CELL = "px-3 py-1.5 align-top max-sm:border-0 max-sm:p-0"

    module Parts
      include Views::Docs::Parts

      def state_badge(state) = badge(state.to_s, DsmUi::Notices::STATE_TONES.fetch(state.to_s, "mute"))

      def status_badge(status)
        return span(class: "text-muted-foreground") { "-" } unless status

        badge(status, DsmUi::Notices::STATUS_TONES.fetch(status, "mute"))
      end

      def notice_link(id, repo: nil, &) = a(href: paths.notice_path(id, repo:), &)
    end

    class Sidebar < Views::FilterSidebar
      ID = "notice-filters"

      def initialize(filters:, path: PATH) = super(filters:, id: ID, path:, frame: FRAME)

      private

      def hidden_fields
        not_fields
        order_fields
      end

      def sections
        search(value: @filters.query, placeholder: "Search notices…", label: "Search the register",
               max: DsmUi::NoticeFilters::QUERY_MAX)
        DsmUi::NoticeFilters.facets.each do |facet|
          next if @filters.known(facet).empty?

          facet_list(facet, find: "Find a #{facet.label.downcase}…", find_over: 8)
        end
      end
    end

    class Table < Views::ListTable
      include Parts

      COLUMNS = [
        Column.new(key: "title", label: "Notice"),
        Column.new(key: "poster", label: "Posted by", width: "w-40 max-md:hidden"),
        Column.new(key: "role", label: "My role", width: "w-28 max-lg:hidden"),
        Column.new(key: "status", label: "Status", width: "w-28"),
        Column.new(key: "posted", label: "Posted", width: "w-28 max-sm:hidden")
      ].freeze

      def initialize(filters:, sidebar:, params: {})
        super(filters:, sidebar:, columns: COLUMNS, params:, name: "register", noun: "notices")
      end

      private

      def records = @filters.sort.apply(@filters.shown)

      def none_text = @filters.any? ? "No notice matches. " : "Nothing is posted in the register yet. "

      def row(notice)
        tr(class: "register-row border-b border-border text-sm hover:bg-accent max-sm:flex max-sm:flex-col " \
                  "max-sm:gap-0.5 max-sm:px-3 max-sm:py-2", data: { id: notice.id, state: notice.state }) do
          td(class: CELL) do
            notice_link(notice.id, repo: (notice.repo if notice.respond_to?(:repo))) do
              span(class: "mr-1 font-mono text-xs text-muted-foreground") { notice.id }
              span(class: "font-medium") { notice.title.to_s }
            end
            span(class: "ml-2") { state_badge(notice.state) } unless notice.state == "final"
            div(class: "line-clamp-2 text-xs text-muted-foreground") { notice.summary.to_s }
          end
          td(class: "#{CELL} text-muted-foreground max-md:hidden") { notice.poster_id.to_s }
          td(class: "#{CELL} text-muted-foreground max-lg:hidden") { DsmUi::Notices.role_label(notice.role) }
          td(class: CELL) { status_badge(notice.status) }
          td(class: "#{CELL} text-muted-foreground tabular-nums max-sm:hidden") { notice.date.to_s }
        end
      end
    end

    # The list page: the register's rows beside their filters, the store (its space reads) chosen above
    class Page < Phlex::HTML
      include Parts

      register_element :turbo_frame

      def initialize(project:, projects:, failed:, result:, filters:, params: {}, may_act: true)
        @project = project
        @projects = projects
        @failed = failed
        @result = result
        @filters = filters
        @params = params
        @may_act = may_act
        @here = PATH
      end

      def view_template
        @here = DsmUi.at(paths, PATH)
        section(id: "register") do
          turbo_frame(id: FRAME, target: "_top") do
            next empty_head { no_store } unless @project
            next empty_head { failure(@result) } unless @result&.ok?

            sidebar = Sidebar.new(filters: @filters, path: DsmUi.at(paths, PATH))
            render(Views::ListPage.new(filters: @filters, sidebar:, noun: "notices", name: "register",
                                       heading: -> { heading })) do
              render Table.new(filters: @filters, sidebar:, params: @params)
            end
          end
        end
      end

      private

      def heading
        h1(class: "m-0 text-lg font-semibold") { "Register" }
        span(class: "register-as text-xs text-muted-foreground") { "as #{@project.label}" } if @project.repo
        project_setting
      end

      def no_store
        return failure(@failed) if @failed

        p(class: "muted") do
          plain "No docs store whose repository wsm knows: a register is read for a store's space. "
          code { "dsm store list" }
          plain " lists the stores."
        end
      end

      def empty_head(&)
        header(class: "items-head mb-3 flex flex-wrap items-center gap-x-4 gap-y-2") do
          h1(class: "m-0 text-lg font-semibold") { "Register" }
          project_setting if @project
        end
        yield
      end
    end

    # One notice: what it says (self-contained), then RACI (each addressed space, its role and its
    # status, the response and the items acting on it), what names it; beside it the answer panel
    class Notice < Phlex::HTML
      include Parts

      def initialize(result:, id:, may_act: true)
        @result = result
        @id = id
        @may_act = may_act
      end

      def view_template
        render Views::Crumbs.new(trail: [["Work", nil], ["Register", paths.register_path], [@id, nil]])
        return failure(@result) unless @result&.ok?

        @notice = @result.rows
        # On a wide desktop the notice and its side panel are panes, each scrolling on its own (the
        # ui-kit's .pane-layout, anfs-0326r); under that the page scrolls as one, the side panel
        # under the heading, above the notice's text
        side = answers? ? "lg:grid-cols-[minmax(0,1fr)_22rem]" : "lg:grid-cols-[minmax(0,1fr)_17rem]"
        article(class: "register-notice pane-layout grid gap-x-6 gap-y-4 #{side}",
                data: { id: @notice["id"], state: @notice["state"] }) do
          div(class: "register-main min-w-0 max-lg:contents") do
            div(class: "max-lg:order-first") { heading }
            div(class: "min-w-0 max-w-3xl lg:mt-4") do
              div(class: "register-summary") { render Views::Markdown.new(@notice["summary"].to_s) }
              raci
              uptake
            end
          end
          div(class: "items-side flex min-w-0 flex-col gap-4 *:shrink-0 max-lg:order-first") do
            panel if answers?
            aside(class: "items-properties", aria_label: "Properties") { properties }
          end
        end
      end

      private

      # The responses as the panel reads questions: open ones a form, while the notice is in effect
      Answers = Data.define(:rows) do
        def ok? = true
      end

      def answers? = Array(@notice["questions"]).any?

      def panel
        render Views::Docs::Answers.new(result: answers, id: @notice["id"], may_act: @may_act,
                                        action: paths.responses_path(@notice["id"]), title: "Responses")
      end

      def answers
        rows = Array(@notice["questions"])
        rows = rows.map { it.merge("state" => "withdrawn") } unless %w[proposed final].include?(@notice["state"])
        Answers.new(rows:)
      end

      def heading
        header do
          p(class: "m-0 flex flex-wrap items-center gap-x-2 text-sm text-muted-foreground") do
            code(class: "font-mono text-xs") { @notice["id"] }
            span { "·" }
            state_badge(@notice["state"])
            if @notice["role"]
              span { "·" }
              span(class: "register-mine") do
                plain "#{@notice["asker"]}: #{DsmUi::Notices.role_label(@notice["role"])}"
                plain ", " if @notice["status"]
                status_badge(@notice["status"]) if @notice["status"]
              end
            end
          end
          h1(class: "m-0 mt-1 text-xl font-semibold leading-snug text-balance") { @notice["title"] }
        end
      end

      def raci
        section(class: "items-section register-raci") do
          h2(class: "items-section-title") { "RACI" }
          table(class: "w-full border-collapse text-sm") do
            thead do
              tr(class: "border-b border-border text-left text-xs text-muted-foreground") do
                %w[Space Role Status Response].each { |label| th(class: "px-2 py-1 font-medium") { label } }
              end
            end
            tbody { Array(@notice["statuses"]).each { entry(it) } }
          end
        end
      end

      def entry(row)
        tr(class: "border-b border-border align-top", data: { space: row["space"], role: row["role"] }) do
          td(class: "px-2 py-1.5 font-medium [overflow-wrap:anywhere]") { row["space"] }
          td(class: "px-2 py-1.5 text-muted-foreground") { DsmUi::Notices.role_label(row["role"]) }
          td(class: "px-2 py-1.5") { status_badge(row["status"]) }
          td(class: "px-2 py-1.5 text-muted-foreground") do
            note = row.dig("response", "note")
            p(class: "m-0") { note } if note
            Array(row["items"]).each do |item|
              div do
                a(href: item_href(item["id"], repo_of(item))) do
                  code(class: "font-mono text-xs") { item["id"] }
                end
                plain " #{item["title"]} (#{item["state"]})"
              end
            end
          end
        end
      end

      def uptake
        rows = Array(@notice["uptake"])
        return if rows.empty?

        section(class: "items-section register-uptake") do
          h2(class: "items-section-title") { "Named by" }
          ul(class: "m-0 list-none space-y-1 p-0") do
            rows.each do |ref|
              li(class: "text-sm") do
                a(href: ref_href(ref)) { code(class: "font-mono text-xs") { ref["id"] } }
                plain " #{ref["title"]}"
                span(class: "ml-2 text-xs text-muted-foreground") { ref["store"].to_s }
              end
            end
          end
        end
      end

      def properties
        dl(class: "items-facts m-0 grid grid-cols-[max-content_1fr] gap-x-4 gap-y-2 text-sm") do
          fact("Posted") { plain "#{@notice["date"]} by #{@notice["poster_id"]}" }
          fact("Audience") { plain Array(@notice["audience"]).join(", ") }
          if @notice["comments_due_on"]
            fact("Comments due") { plain "#{@notice["comments_due_on"]}#{" (open)" if @notice["comment_open"]}" }
          end
          fact("Expires") { plain @notice["expires_on"].to_s } if @notice["expires_on"]
          if (sup = @notice["superseded_id"])
            fact("Supersedes") { notice_link(sup) { sup } }
          end
          if Array(@notice["superseded_by"]).any?
            fact("Superseded by") { @notice["superseded_by"].each { |id| notice_link(id) { id } } }
          end
          if @notice["document"]
            fact("Document") { code(class: "text-xs [overflow-wrap:anywhere]") { @notice["document"] } }
          end
          fact("Register") { plain @notice["register"].to_s }
        end
      end

      def fact(term, &)
        dt(class: "text-muted-foreground") { term }
        dd(class: "m-0 min-w-0", &)
      end

      def ref_href(ref)
        repo = repo_of(ref)
        ref["type"] == "item" ? item_href(ref["id"], repo) : paths.doc_path(ref["id"], repo:)
      end

      # An item's or document's store: its repository when that is a wsm one (its space's page), else the page's
      def repo_of(ref) = ref["repo"].to_s.include?("/") ? ref["repo"] : nil
    end
  end
end
