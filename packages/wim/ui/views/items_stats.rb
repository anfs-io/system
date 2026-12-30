# frozen_string_literal: true

module Views
  module Items
    # The store's statistics (/<org>/<space>/items/stats; elk, anfs-m8uj0, Q8, Q15; dill's phase 1,
    # the plain page): wim stats show --json's figures as they are, counted by wim: the items now
    # (each a link to the list filtered, where a filter says it), the window (14, 30 and 90 days,
    # ?since=), its ISO weeks as a table, the three times as median, p85 and count, the items that
    # unblock most. No chart: phase 2b draws them.
    class Stats < Phlex::HTML
      include Parts

      WINDOWS = %w[14d 30d 90d].freeze
      CELL = "px-2 py-1 text-right tabular-nums"

      # result: wim stats show's; since and unit: the ?since= and ?unit= asked; admin: no store's
      # page (Admin's: every store's), which has none
      def initialize(result:, since: nil, unit: nil, admin: false)
        @result = result
        @admin = admin
        @since = since
        @unit = unit
      end

      def view_template
        section(class: "items-stats", data: { since: @since || "14d" }) do
          h2(class: "items-section-title") { @unit ? "Statistics of #{@unit}" : "Statistics" }
          next one_store if @admin
          next failed unless @result&.ok?

          @stats = @result.rows
          windows
          now
          weeks
          times
          unblockers
        end
      end

      private

      def failed = render(Views::Empty.new(title: "wim could not count", description: @result&.error.to_s))

      def one_store
        render Views::Empty.new(title: "Statistics are one store's",
                                description: "Open a space's Items: its statistics are its store's.")
      end

      def windows
        nav(class: "items-stats-windows mb-3 flex flex-wrap gap-2 text-sm", aria_label: "Window") do
          WINDOWS.each do |w|
            current = (@since || "14d") == w
            a(href: href(since: w), class: ["rounded-md px-2 py-0.5", ("bg-muted font-semibold" if current)],
              aria_current: (current ? "page" : nil)) { w }
          end
          window = @stats.window
          span(class: "text-muted-foreground") { "#{window.since} to #{window.until} (#{window.days} days)" }
        end
      end

      # The items now: each figure, a link to the list where a filter says the same
      def now
        n = @stats.now
        section(class: "items-stats-now mb-4") do
          h3(class: "m-0 mb-1 text-sm font-semibold") { "Now" }
          dl(class: "m-0 grid grid-cols-2 gap-x-4 gap-y-1 text-sm sm:grid-cols-4") do
            figure("Open", n.open, list_href)
            Hash(n.states).each { |state, count| figure(state.to_s.capitalize, count, list_href(state: state.to_s)) }
            figure("Waiting on you", n.waiting, list_href(needs: "person"))
            figure("Questions open", n.questions)
            figure("Blocked", n.blocked, list_href(blocked: "yes"))
            figure("Ready now", n.ready_now)
            figure("Active", n.active)
          end
        end
      end

      def figure(label, value, link = nil)
        div(class: "items-stats-figure", data: { figure: label.downcase.tr(" ", "-") }) do
          dt(class: "text-xs text-muted-foreground") { label }
          dd(class: "m-0 text-lg font-semibold tabular-nums") do
            link ? a(href: link) { value.to_s } : plain(value.to_s)
          end
        end
      end

      def weeks
        section(class: "items-stats-weeks mb-4") do
          h3(class: "m-0 mb-1 text-sm font-semibold") { "Weeks" }
          table(class: "text-sm") do
            head_row(%w[Week Created Done Dropped Open])
            tbody do
              Array(@stats.weeks).each do |w|
                tr(data: { week: w.week }) do
                  td(class: "px-2 py-1 font-mono text-xs", title: "From #{w.start}") { w.week }
                  [w.created, w.done, w.dropped, w.open].each { |n| td(class: CELL) { n.to_s } }
                end
              end
            end
          end
        end
      end

      # A table's head: the first column the row's label, the others its figures
      def head_row(heads)
        thead { tr { heads.each_with_index { |h, i| th(class: i.zero? ? "px-2 text-left" : CELL) { h } } } }
      end

      def times
        section(class: "items-stats-times mb-4") do
          h3(class: "m-0 mb-1 text-sm font-semibold") { "Times" }
          table(class: "text-sm") do
            head_row(["", "Median", "p85", "Count"])
            tbody do
              lead = @stats.lead_time
              wip = @stats.wip_age
              time_row("Lead time (days)", lead.median_days, lead.p85_days, lead.count,
                       note: "#{lead.without_commits} done without a commit")
              time_row("Work in progress (days)", wip.median_days, wip.p85_days, wip.count)
              time_row("Answer time (hours)", @stats.answer_time.median_hours, @stats.answer_time.p85_hours,
                       @stats.answer_time.count)
            end
          end
        end
      end

      def time_row(label, median, p85, count, note: nil)
        tr do
          td(class: "px-2 py-1", title: note) { label }
          [median, p85].each { |n| td(class: CELL) { n.nil? ? "–" : n.to_s } }
          td(class: CELL) { count.to_s }
        end
      end

      def unblockers
        rows = Array(@stats.unblockers)
        section(class: "items-stats-unblockers") do
          h3(class: "m-0 mb-1 text-sm font-semibold") { "Unblock the most" }
          next p(class: "muted m-0 text-sm") { "No open item unblocks another." } if rows.empty?

          ol(class: "m-0 list-none space-y-1 p-0 text-sm") do
            rows.each do |row|
              li(class: "flex min-w-0 flex-wrap items-baseline gap-x-2", data: { id: row.id }) do
                a(href: item_href(row.id), class: "shrink-0 font-mono text-xs") { row.id }
                span(class: "min-w-0 truncate", title: row.title) { row.title.to_s }
                span(class: "shrink-0 text-xs text-muted-foreground tabular-nums") do
                  "unblocks #{row.unblocks_count}, #{Array(row.ready_next_ids).size} ready next"
                end
              end
            end
          end
        end
      end

      # This page with a window (the unit kept)
      def href(since:) = paths.stats_path(**{ since:, unit: @unit }.compact)

      # The list filtered (the unit kept)
      def list_href(**filters) = paths.items_path(**{ unit: @unit }.compact, **filters)
    end
  end
end
