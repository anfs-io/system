# frozen_string_literal: true

module Views
  # Home's notice (Anfs::Notice), at the top in the middle: an icon, one line, a primary button and
  # a dismiss. Every notice is rendered, in order, and all but the one to show are hidden (the
  # attribute, and [&[hidden]]:hidden: app.css is the lowest layer, so flex would win over it): the
  # notice controller (public/notice.js) hides what this browser dismissed in its session and shows
  # the next, also when the event stream renders Home again.
  class Notice < Phlex::HTML
    # Lucide's (ISC) outlines, 24x24, stroke currentColor
    ICONS = {
      alert: ["M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z", "M12 9v4",
              "M12 17h.01"],
      inbox: ["M22 12h-6l-2 3h-4l-2-3H2", "M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 " \
                                          "0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z"],
      update: ["M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20z", "M16 12l-4-4-4 4", "M12 16V8"],
      info: ["M9 18h6", "M10 22h4", "M15.09 14c.18-.98.65-1.74 1.41-2.5A4.65 4.65 0 0 0 18 8 6 6 0 0 0 6 8c0 " \
                                    "1 .23 2.23 1.5 3.5A4.61 4.61 0 0 1 8.91 14"]
    }.freeze

    TONE = { bad: "bg-destructive/10 text-destructive", warn: "bg-warning/15 text-warning",
             info: "bg-primary/10 text-primary" }.freeze

    # notices: Anfs::Notices.ordered; dismissed: the ids this browser dismissed (the cookie)
    def initialize(notices:, dismissed: [])
      @notices = notices
      @shown = Anfs::Notices.pick(notices, dismissed)
    end

    def view_template
      return if @notices.empty?

      div(id: "notice", class: "notices [&[hidden]]:hidden", hidden: @shown.nil?,
          data: { controller: "notice", notice_cookie_value: Anfs::Notices::COOKIE }) do
        @notices.each { notice(it) }
      end
    end

    private

    def notice(notice)
      div(role: "status", hidden: !notice.equal?(@shown),
          class: "notice flex items-center gap-3 rounded-lg border border-border bg-card px-3 py-2.5 text-sm " \
                 "text-card-foreground shadow-xs sm:px-4 [&[hidden]]:hidden",
          data: { notice_target: "item", notice_id: notice.id, notice_tone: notice.tone }) do
        icon(notice)
        p(class: "notice-text m-0 min-w-0 flex-1 leading-snug") { notice.text }
        a(href: notice.href, class: "notice-button #{RubyUI::Button.new(size: :sm).attrs[:class]} shrink-0") do
          notice.button
        end
        button(type: "button", aria_label: "Dismiss", title: "Dismiss",
               class: "notice-dismiss inline-flex size-9 shrink-0 cursor-pointer items-center justify-center " \
                      "rounded-md border-0 bg-transparent text-lg text-muted-foreground hover:bg-accent " \
                      "focus-visible:outline-2 focus-visible:outline-ring",
               data: { action: "notice#dismiss" }) { "×" }
      end
    end

    def icon(notice)
      span(class: "inline-flex size-8 shrink-0 items-center justify-center rounded-full #{TONE.fetch(notice.tone)}",
           aria_hidden: "true") do
        svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 24 24", width: 18, height: 18, fill: "none",
            stroke: "currentColor", stroke_width: 2, stroke_linecap: "round", stroke_linejoin: "round") do |s|
          ICONS.fetch(notice.icon).each { s.path(d: it) }
        end
      end
    end
  end
end
