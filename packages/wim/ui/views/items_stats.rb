# frozen_string_literal: true

module Views
  module Items
    # The store's statistics (/<org>/<space>/items/stats; elk, anfs-m8uj0, Q8, Q11, Q15; dill's phase
    # 2b): wim stats show --json's figures, counted by wim, drawn by the ui-kit's charts (each in a
    # ChartFrame with its table). Two views (?view=), Backlog.md's: Pulse, the items now as tiles
    # (each a link to the list filtered), the window's figures with the states' bar and the weekly
    # pace, the weeks' flow; Bottlenecks, what unblocks most (a bar each), what waits on the person,
    # the times and their histograms. The window is ?since= (14, 30 or 90 days).
    class Stats < Phlex::HTML
      include Parts

      WINDOWS = %w[14d 30d 90d].freeze
      VIEWS = { "pulse" => "Pulse", "bottlenecks" => "Bottlenecks" }.freeze
      CELL = "px-2 py-1 text-right tabular-nums"
      STATE_SWATCHES = { "ready" => "state-ready", "active" => "state-active", "blocked" => "state-blocked",
                         "done" => "state-done" }.freeze

      # result: wim stats show's; since, unit and view: the ?since=, ?unit= and ?view= asked; admin:
      # no store's page (Admin's: every store's), which has none
      def initialize(result:, since: nil, unit: nil, admin: false, view: nil)
        @result = result
        @admin = admin
        @since = since
        @unit = unit
        @view = VIEWS.key?(view.to_s) ? view.to_s : "pulse"
      end

      def view_template
        section(class: "items-stats", data: { since: @since || "14d", view: @view }) do
          next one_store if @admin
          next failed unless @result&.ok?

          @stats = @result.rows
          bar
          @view == "pulse" ? pulse : bottlenecks
        end
      end

      private

      def failed = render(Views::Empty.new(title: "wim could not count", description: @result&.error.to_s))

      def one_store
        render Views::Empty.new(title: "Statistics are one store's",
                                description: "Open a space's Items: its statistics are its store's.")
      end

      # The views, then the window's: its dates and 14d, 30d, 90d
      def bar
        div(class: "items-stats-bar mb-4 flex flex-wrap items-center gap-x-4 gap-y-2") do
          render Views::Segmented.new(segments: VIEWS.map { |key, label| [label, href(view: key)] },
                                      current: href(view: @view), label: "Statistics")
          span(class: "text-sm font-semibold") { "Statistics of #{@unit}" } if @unit
          nav(class: "items-stats-windows ml-auto flex flex-wrap items-center gap-1 text-sm", aria_label: "Window") do
            window = @stats.window
            span(class: "mr-2 font-mono text-xs text-muted-foreground") do
              "#{window.since} to #{window.until} (#{window.days} days)"
            end
            WINDOWS.each do |w|
              current = (@since || "14d") == w
              a(href: href(since: w), aria_current: (current ? "page" : nil),
                class: "stats-window rounded-md px-2 py-0.5 font-mono text-xs hover:bg-accent hover:no-underline " \
                       "aria-[current=page]:bg-primary aria-[current=page]:text-primary-foreground") { w }
            end
          end
        end
      end

      # Pulse ---------------------------------------------------------------------------------------

      def pulse
        now
        period
        div(class: "items-stats-panel") do
          weeks = Array(@stats.weeks)
          created = weeks.sum(&:created)
          done = weeks.sum(&:done)
          render Views::ChartFrame.new(caption: "Throughput and open scope", note: "+#{created} / -#{done}",
                                       legend: [%w[series-2 Created], %w[series-3 Done], ["line", "Open scope"]],
                                       head: %w[Week Created Done Dropped Open],
                                       rows: weeks.map { [it.week, it.created, it.done, it.dropped, it.open] }) do
            render Views::Charts::Trend.new(weeks: weeks.map do |w|
              Views::Charts::Trend::Week.new(label: w.week.to_s.split("-").last, created: w.created, done: w.done,
                                             open: w.open)
            end, label: "Weeks")
          end
        end
      end

      # The items now: four tiles, each a link to the list where a filter says the same
      def now
        n = @stats.now
        section(class: "items-stats-now mb-5", aria_label: "Now") do
          p(class: "caption mb-2") { "Now" }
          div(class: "grid gap-3 sm:grid-cols-2 lg:grid-cols-4") do
            tile("Waiting on you", n.waiting, list_href(needs: "person"), "#{n.questions} questions open",
                 tone: "warning")
            tile("Blocked", n.blocked, list_href(blocked: "yes"), "waiting on an open item", tone: "destructive")
            tile("Ready now", n.ready_now, list_href(state: "ready"), "#{n.active} active (git)", tone: "success")
            tile("Open", n.open, list_href, Hash(n.states).map { |s, c| "#{c} #{s}" }.join(" · "))
          end
        end
      end

      def tile(label, value, link, note, tone: nil)
        a(href: link, class: "stats-tile flex flex-col gap-1 rounded-lg border border-border bg-card px-4 py-3 " \
                             "hover:border-ring hover:no-underline", data: { figure: label.downcase.tr(" ", "-") }) do
          span(class: "flex items-baseline justify-between gap-2") do
            span(class: "text-sm text-foreground") { label }
            span(class: "font-mono text-2xl font-semibold tabular-nums #{tone ? "text-#{tone}" : "text-foreground"}") do
              value.to_s
            end
          end
          span(class: "truncate font-mono text-xs text-muted-foreground") { note }
        end
      end

      # The window's figures, the weekly pace beside its sparkline, then the open items by state
      def period
        weeks = Array(@stats.weeks)
        done = weeks.sum(&:done)
        pace = weeks.empty? ? 0 : (done.to_f / weeks.size).round(1)
        section(class: "items-stats-period mb-5 border-y border-border py-4", aria_label: "The window") do
          p(class: "caption mb-2") { "Selected period (#{@stats.window.days} days)" }
          dl(class: "m-0 flex flex-wrap items-end gap-x-8 gap-y-3") do
            figure("Created", weeks.sum(&:created))
            figure("Done", done)
            figure("Dropped", weeks.sum(&:dropped))
            figure("Weekly pace", "#{pace}/wk") do
              render Views::Charts::Sparkline.new(values: weeks.map(&:done), label: "Done each week")
            end
            figure("Median lead time", days(@stats.lead_time.median_days))
          end
          states_bar
        end
      end

      def figure(label, value)
        div(class: "items-stats-figure flex items-end gap-2", data: { figure: label.downcase.tr(" ", "-") }) do
          div do
            dd(class: "m-0 font-mono text-xl font-semibold tabular-nums") { value.to_s }
            dt(class: "text-xs text-muted-foreground") { label }
          end
          yield if block_given?
        end
      end

      def states_bar
        parts = Hash(@stats.now.states).map do |state, count|
          Views::Charts::StackedBar::Part.new(label: state.to_s.capitalize, value: count.to_i,
                                              swatch: STATE_SWATCHES.fetch(state.to_s, "none"))
        end
        total = parts.sum(&:value)
        return if total.zero?

        div(class: "mt-4") do
          render Views::Charts::StackedBar.new(parts:, label: "Open items by state")
          ul(class: "chart-legend mt-2") do
            parts.each do |part|
              li do
                span(class: "chart-swatch", data: { swatch: part.swatch }, aria_hidden: "true")
                plain "#{part.label} "
                span(class: "font-mono text-xs") { "#{part.value} · #{(100.0 * part.value / total).round}%" }
              end
            end
          end
        end
      end

      # Bottlenecks ---------------------------------------------------------------------------------

      def bottlenecks
        div(class: "grid gap-5 lg:grid-cols-2") do
          unblockers
          waiting
          histogram("Lead time", @stats.lead_time, "series-1",
                    "median #{days(@stats.lead_time.median_days)}, p85 #{days(@stats.lead_time.p85_days)}")
          histogram("Work in progress, its age", @stats.wip_age, "series-2",
                    "median #{days(@stats.wip_age.median_days)}, p85 #{days(@stats.wip_age.p85_days)}")
        end
        times
      end

      # What unblocks the most: a bar each, its length its count of the most's
      def unblockers
        rows = Array(@stats.unblockers)
        section(class: "items-stats-unblockers") do
          render Views::ChartFrame.new(caption: "Unblock the most", note: "open items each frees") do
            next p(class: "muted m-0 text-sm") { "No open item unblocks another." } if rows.empty?

            top = [rows.map { it.unblocks_count.to_i }.max, 1].max
            ol(class: "m-0 list-none space-y-2 p-0 text-sm") { rows.each { unblocker(it, top) } }
          end
        end
      end

      def unblocker(row, top)
        li(class: "grid grid-cols-[minmax(0,1fr)_8rem_auto] items-center gap-x-3", data: { id: row.id }) do
          span(class: "flex min-w-0 items-baseline gap-2") do
            a(href: item_href(row.id), class: "shrink-0 font-mono text-xs") { row.id }
            span(class: "min-w-0 truncate", title: row.title) { row.title.to_s }
          end
          svg(viewBox: "0 0 100 8", preserveAspectRatio: "none", class: "h-2 w-full", aria_hidden: "true") do |s|
            s.rect(x: 0, y: 0, width: (100.0 * row.unblocks_count.to_i / top).round(2), height: 8, rx: 2,
                   class: "chart-mark", data: { swatch: "series-1" })
          end
          span(class: "shrink-0 font-mono text-xs text-muted-foreground tabular-nums") do
            "unblocks #{row.unblocks_count}, #{Array(row.ready_next_ids).size} ready next"
          end
        end
      end

      # What waits on the person: the items and questions, and how fast questions are answered
      def waiting
        n = @stats.now
        answer = @stats.answer_time
        section(class: "items-stats-waiting") do
          render Views::ChartFrame.new(caption: "Waiting on human input") do
            dl(class: "m-0 grid grid-cols-3 gap-3") do
              figure("Items waiting", n.waiting)
              figure("Questions open", n.questions)
              figure("Answer time", answer.median_hours.nil? ? "–" : "#{answer.median_hours}h")
            end
            p(class: "m-0 mt-2 text-xs text-muted-foreground") do
              plain "p85 #{answer.p85_hours.nil? ? "–" : "#{answer.p85_hours}h"} over #{answer.count} answers. "
              a(href: paths.waiting_path) { "Waiting on you" }
            end
          end
        end
      end

      def histogram(caption, time, swatch, note)
        buckets = Array(time.buckets).map { [it.bucket, it.count] }
        section(class: "items-stats-histogram") do
          render Views::ChartFrame.new(caption:, note:, head: %w[Bucket Items], rows: buckets) do
            render Views::Charts::Histogram.new(buckets:, label: caption, swatch:)
          end
        end
      end

      def times
        section(class: "items-stats-times mt-5") do
          p(class: "caption mb-2") { "Times" }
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

      # A table's head: the first column the row's label, the others its figures
      def head_row(heads)
        thead { tr { heads.each_with_index { |h, i| th(class: i.zero? ? "px-2 text-left" : CELL) { h } } } }
      end

      def time_row(label, median, p85, count, note: nil)
        tr do
          td(class: "px-2 py-1", title: note) { label }
          [median, p85].each { |n| td(class: CELL) { n.nil? ? "–" : n.to_s } }
          td(class: CELL) { count.to_s }
        end
      end

      def days(value) = value.nil? ? "–" : "#{value}d"

      # This page with a window or a view (the others kept)
      def href(since: @since, view: @view)
        paths.stats_path(**{ since:, unit: @unit, view: (view unless view == "pulse") }.compact)
      end

      # The list filtered (the unit kept)
      def list_href(**filters) = paths.items_path(**{ unit: @unit }.compact, **filters)
    end
  end
end
