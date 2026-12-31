# frozen_string_literal: true

require "json"

module Views
  # Recordings (stencil, anfs-60csf): where a person's attention goes in the ui, kept on this machine,
  # with their consent (Anfs::Recordings). The list (/admin/recordings): this browser's consent and
  # its switch, every recording (when, how long, its pages; its replay, Delete), and the pages
  # recorded, each to its heat map. A recording's page is its replay (rrweb's Replayer, vendored:
  # public/vendor/rrweb); a page's heat map is its clicks or its pointer's rests at a viewport width,
  # drawn over the latest visit's snapshot (the page as the person saw it, its inputs masked).
  class Recordings < Phlex::HTML
    include Clock

    PATH = "#{Anfs::ADMIN}/recordings".freeze
    TITLE = "Recordings"
    CONSENT = "#{PATH}/consent".freeze
    PAGES = "#{PATH}/pages".freeze
    COOKIE = "anfs_ui_recording"
    ASK = "Record this session to improve anfs: your mouse, clicks and scrolls stay on this computer."

    def self.path(id) = "#{PATH}/#{id}"
    def self.events_path(id) = "#{PATH}/#{id}/events"

    def self.page_path(path, width: nil, show: nil)
      query = { width:, show: }.compact
      "#{PAGES}#{path == "/" ? "/" : path}#{"?#{URI.encode_www_form(query)}" unless query.empty?}"
    end

    # A recording's length as a person says it: 42 s, 3 min 5 s, 1 h 2 min
    def self.length(millis)
      s = (millis / 1000.0).round
      return "#{s} s" if s < 60
      return "#{s / 60} min #{s % 60} s" if s < 3600

      "#{s / 3600} h #{(s % 3600) / 60} min"
    end

    def self.size(bytes)
      return "#{bytes} B" if bytes < 1024
      return "#{(bytes / 1024.0).round} KB" if bytes < 1024 * 1024

      "#{(bytes / 1024.0 / 1024).round(1)} MB"
    end

    # This browser's consent and what the page may offer: enabled (ANFS_UI_RECORDING), consent (the
    # cookie: "on", "off", or nil when it was never asked), may_act (the viewer: only one who may act
    # records), csrf (the forms' token), back (the page the switch goes back to)
    State = Data.define(:enabled, :consent, :may_act, :csrf, :back) do
      def on? = enabled && may_act && consent == "on"
      def ask? = enabled && may_act && consent.nil?
    end

    # recordings: Anfs::Recordings; state: this browser's (State); now: the clock
    def initialize(recordings:, state:, now: Time.now)
      @recordings = recordings
      @state = state
      @now = now
    end

    def view_template
      section(id: "recordings", class: "panel max-w-5xl") do
        header(class: "page-head") { h1 { TITLE } }
        p(class: "text-sm text-muted-foreground") do
          "Where your attention goes in anfs: a browser that says yes records its tab (the page, the pointer, " \
            "clicks and scrolls) to a file on this computer, never sent anywhere. Every text you type is masked, " \
            "and anything marked sensitive is left out. Delete a recording here at any time."
        end
        here
        list
        render Pages.new(rows: @recordings.pages)
      end
    end

    private

    def here
      div(class: "recording-here mt-4 flex flex-wrap items-center gap-3") do
        if !@state.may_act
          p(class: "m-0 text-sm") { "Only this computer, or a tailnet login the writers list, records." }
        elsif @state.on?
          p(class: "m-0 text-sm") { "This browser is recording." }
          render Switch.new(state: @state, on: false, label: "Stop recording", variant: :outline)
        else
          p(class: "m-0 text-sm") { "This browser is not recording." }
          render Switch.new(state: @state, on: true, label: "Record this browser", variant: :primary)
        end
      end
    end

    def list
      h2(class: "mt-6 text-base font-semibold") { "Recorded" }
      rows = @recordings.list
      return p(class: "text-sm text-muted-foreground") { "Nothing is recorded yet." } if rows.empty?

      div(class: "scroll") do
        table(class: "recordings-list") do
          thead do
            tr do
              %w[When Length Pages Size].each { |name| th { name } }
              th { span(class: "sr-only") { "Delete" } } if @state.may_act
            end
          end
          tbody { rows.each { row(it) } }
        end
      end
    end

    def row(rec)
      tr(id: "recording-#{rec.id}") do
        td { a(href: self.class.path(rec.id)) { clock(rec.started_at, style: :day, now: @now) } }
        td { self.class.length(rec.duration) }
        td(class: "max-w-md") { pages_of(rec) }
        td(class: "whitespace-nowrap") { self.class.size(rec.bytes) }
        td { render Delete.new(id: rec.id, csrf: @state.csrf) } if @state.may_act
      end
    end

    def pages_of(rec)
      paths = rec.pages
      span(class: "font-mono text-xs") { paths.first(3).join(", ") }
      span(class: "text-xs text-muted-foreground") { " and #{paths.size - 3} more" } if paths.size > 3
    end

    # The pages recorded, each to its heat map, at each width it was seen at
    class Pages < Phlex::HTML
      def initialize(rows:)
        @rows = rows
      end

      def view_template
        h2(class: "mt-6 text-base font-semibold") { "Heat maps" }
        rows = @rows
        return p(class: "text-sm text-muted-foreground") { "No page is recorded yet." } if rows.empty?

        div(class: "scroll") do
          table(class: "recordings-pages") do
            thead { tr { %w[Page Visits Widths].each { |name| th { name } } } }
            tbody do
              rows.each do |page|
                tr do
                  td { a(href: Recordings.page_path(page[:path]), class: "font-mono text-xs") { page[:path] } }
                  td { page[:visits].to_s }
                  td { widths(page) }
                end
              end
            end
          end
        end
      end

      def widths(page)
        div(class: "flex flex-wrap gap-2") do
          Anfs::Recordings::BUCKETS.select { page[:buckets].include?(it.key) }.each do |bucket|
            a(href: Recordings.page_path(page[:path], width: bucket.key), class: "text-xs text-primary") { bucket.key }
          end
        end
      end
    end

    # A recording's Delete, a Turbo DELETE with a confirm
    class Delete < Phlex::HTML
      def initialize(id:, csrf:)
        @id = id
        @csrf = csrf
      end

      def view_template
        form(method: "delete", action: Recordings.path(@id), class: "m-0",
             data: { turbo_confirm: "Delete this recording? It cannot be brought back." }) do
          input(type: "hidden", name: "_csrf", value: @csrf)
          render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm,
                                    class: "h-7 px-2.5 text-destructive") do
            "Delete"
          end
        end
      end
    end

    # A recording's replay: its player (the recording-replay controller over its events), its pages
    # (each a jump to where it was opened), Delete
    class Replay < Phlex::HTML
      include Clock

      def initialize(summary:, csrf:, may_act:, now: Time.now)
        @summary = summary
        @csrf = csrf
        @may_act = may_act
        @now = now
      end

      def view_template
        section(id: "recording", class: "panel max-w-6xl") do
          render Crumbs.new(trail: [[TITLE, PATH], [@summary.started_at.getutc.strftime("%b %-d %H:%M UTC"), nil]])
          header(class: "page-head flex flex-wrap items-center justify-between gap-3") do
            h1 do
              plain "A recording, "
              clock(@summary.started_at, style: :day, now: @now)
            end
            render Delete.new(id: @summary.id, csrf: @csrf) if @may_act
          end
          p(class: "text-sm text-muted-foreground") do
            "#{Recordings.length(@summary.duration)}, #{@summary.pages.size} " \
              "#{@summary.pages.size == 1 ? "page" : "pages"}, #{Recordings.size(@summary.bytes)}."
          end
          player
          visits
        end
      end

      private

      def player
        url = Recordings.events_path(@summary.id)
        div(class: "recording-player mt-4",
            data: { controller: "recording-replay", recording_replay_url_value: url }) do
          div(class: "recording-controls mb-3 flex flex-wrap items-center gap-2") do
            render RubyUI::Button.new(type: :button, size: :sm, data: { recording_replay_target: "play",
                                                                        action: "recording-replay#toggle" }) { "Play" }
            input(type: "range", min: 0, max: 0, value: 0, step: 100, aria_label: "Position",
                  class: "recording-scrub min-w-40 flex-1",
                  data: { recording_replay_target: "scrub", action: "input->recording-replay#seek" })
            span(class: "recording-time font-mono text-xs tabular-nums", data: { recording_replay_target: "time" }) do
              "0:00"
            end
            select(aria_label: "Speed", class: "recording-speed h-8 rounded-md border border-border bg-background " \
                                               "px-2 text-sm",
                   data: { action: "recording-replay#speed" }) do
              [1, 2, 4, 8].each { |speed| option(value: speed, selected: speed == 1) { "#{speed}×" } }
            end
          end
          div(class: "recording-stage relative overflow-hidden rounded-lg border border-border bg-muted " \
                     "[&_iframe]:border-0 [&_iframe]:bg-white",
              data: { recording_replay_target: "stage" }) do
            p(class: "p-4 text-sm text-muted-foreground", data: { recording_replay_target: "status" }) { "Loading…" }
          end
        end
      end

      def visits
        h2(class: "mt-6 text-base font-semibold") { "Pages, in order" }
        ol(class: "recording-visits m-0 list-none p-0") do
          @summary.visits.each do |visit|
            li(class: "flex flex-wrap items-baseline gap-x-3 py-1 text-sm") do
              button(type: "button", class: "font-mono text-xs tabular-nums text-primary",
                     data: { action: "recording-replay#jump",
                             recording_replay_offset_param: visit.start - @summary.start }) do
                clock_text(visit.start - @summary.start)
              end
              a(href: Recordings.page_path(visit.path, width: visit.bucket.key), class: "font-mono text-xs") do
                visit.path
              end
              span(class: "text-xs text-muted-foreground") { "#{visit.width} × #{visit.height}" }
            end
          end
        end
      end

      def clock_text(millis)
        s = (millis / 1000.0).floor
        format("%<m>d:%<s>02d", m: s / 60, s: s % 60)
      end
    end

    # A page's heat map at a width: the widths and what to show (links: each its own address), then
    # the map (the recording-heatmap controller: the cells over the latest visit's snapshot)
    class Heatmap < Phlex::HTML
      SHOWS = { "clicks" => "Clicks", "dwell" => "Where the pointer rested" }.freeze

      # What a map is asked to show (?show=): one of SHOWS, else clicks
      def self.show(key) = SHOWS.key?(key) ? key : "clicks"

      # path: the page; bucket: Anfs::Recordings::Bucket; show: clicks or dwell; map: Recordings#heatmap's
      def initialize(path:, bucket:, show:, map:)
        @path = path
        @bucket = bucket
        @show = show
        @map = map
      end

      def view_template
        section(id: "heatmap", class: "panel max-w-6xl") do
          render Crumbs.new(trail: [[TITLE, PATH], [@path, nil]])
          header(class: "page-head") { h1(class: "font-mono text-lg") { @path } }
          div(class: "mt-2 flex flex-wrap items-center gap-3") do
            render Segmented.new(label: "Width", current: here(width: @bucket.key),
                                 segments: Anfs::Recordings::BUCKETS.map { [it.key.capitalize, here(width: it.key)] })
            render Segmented.new(label: "Show", current: here(show: @show),
                                 segments: SHOWS.map { |key, label| [label, here(show: key)] })
          end
          p(class: "mt-2 text-sm text-muted-foreground") { summary }
          map
        end
      end

      private

      def here(width: @bucket.key, show: @show) = Recordings.page_path(@path, width:, show:)

      def summary
        clicks = @map[:cells].sum { it[2] }
        visit = @map.dig(:backdrop, :visit)
        text = "#{@bucket.label}: #{clicks} #{clicks == 1 ? "click" : "clicks"}"
        visit ? "#{text}, over the latest visit (#{visit.width} × #{visit.height})." : "#{text}."
      end

      def map
        backdrop = @map[:backdrop]
        unless backdrop
          return p(class: "heatmap-empty mt-4 text-sm") { "No visit of this page was recorded at this width." }
        end

        visit = backdrop[:visit]
        div(class: "recording-heatmap mt-4",
            data: { controller: "recording-heatmap",
                    recording_heatmap_url_value: "#{Recordings.events_path(backdrop[:id])}?visit=#{visit.index}",
                    recording_heatmap_cells_value: JSON.generate(@map[:cells]),
                    recording_heatmap_show_value: @show, recording_heatmap_cell_value: Anfs::Recordings::CELL }) do
          div(class: "recording-stage relative overflow-hidden rounded-lg border border-border bg-muted " \
                     "[&_iframe]:border-0 [&_iframe]:bg-white",
              data: { recording_heatmap_target: "stage" }) do
            p(class: "p-4 text-sm text-muted-foreground", data: { recording_heatmap_target: "status" }) { "Loading…" }
          end
          legend
        end
      end

      def legend
        div(class: "heatmap-legend mt-2 flex items-center gap-2 text-xs text-muted-foreground") do
          span { "Less" }
          span(class: "heatmap-ramp inline-block h-2 w-32 rounded-full bg-linear-to-r from-[#3b82f6] via-[#facc15] " \
                      "to-[#dc2626]", aria_hidden: "true")
          span { "More" }
        end
      end
    end
  end
end
