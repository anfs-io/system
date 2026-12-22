# frozen_string_literal: true

module Views
  # Home's banner (Anfs::Banner), at the top in the middle: an icon, one line, a primary button and
  # a dismiss. Every banner is rendered, in order, and all but the one to show are hidden (the
  # attribute, and [&[hidden]]:hidden: app.css is the lowest layer, so flex would win over it): the
  # banner controller (public/banner.js) hides what this browser dismissed in its session and shows
  # the next, also when the event stream renders Home again.
  class Banner < Phlex::HTML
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

    # banners: Anfs::Banners.ordered; dismissed: the ids this browser dismissed (the cookie)
    def initialize(banners:, dismissed: [])
      @banners = banners
      @shown = Anfs::Banners.pick(banners, dismissed)
    end

    def view_template
      return if @banners.empty?

      div(id: "banner", class: "banners [&[hidden]]:hidden", hidden: @shown.nil?,
          data: { controller: "banner", banner_cookie_value: Anfs::Banners::COOKIE }) do
        @banners.each { banner(it) }
      end
    end

    private

    def banner(banner)
      div(role: "status", hidden: !banner.equal?(@shown),
          class: "banner flex items-center gap-3 rounded-lg border border-border bg-card px-3 py-2.5 text-sm " \
                 "text-card-foreground shadow-xs sm:px-4 [&[hidden]]:hidden",
          data: { banner_target: "item", banner_id: banner.id, banner_tone: banner.tone }) do
        icon(banner)
        p(class: "banner-text m-0 min-w-0 flex-1 leading-snug") { banner.text }
        a(href: banner.href, class: "banner-button #{RubyUI::Button.new(size: :sm).attrs[:class]} shrink-0") do
          banner.button
        end
        button(type: "button", aria_label: "Dismiss", title: "Dismiss",
               class: "banner-dismiss inline-flex size-9 shrink-0 cursor-pointer items-center justify-center " \
                      "rounded-md border-0 bg-transparent text-lg text-muted-foreground hover:bg-accent " \
                      "focus-visible:outline-2 focus-visible:outline-ring",
               data: { action: "banner#dismiss" }) { "×" }
      end
    end

    def icon(banner)
      span(class: "inline-flex size-8 shrink-0 items-center justify-center rounded-full #{TONE.fetch(banner.tone)}",
           aria_hidden: "true") do
        svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 24 24", width: 18, height: 18, fill: "none",
            stroke: "currentColor", stroke_width: 2, stroke_linecap: "round", stroke_linejoin: "round") do |s|
          ICONS.fetch(banner.icon).each { s.path(d: it) }
        end
      end
    end
  end
end
