# frozen_string_literal: true

module Views
  # The page shell. `show` names what this page displays ("overview", "events",
  # a kind key, or plugin:<name> for a plugin's page); the event stream sends
  # updates for that and nothing else. A plugin's page is refreshed whole (Turbo
  # morphs it, keeping the scroll) when a command run from it ends.
  #
  # Every page has the keyboard layer (public/controllers/keys_controller.js):
  # J/K move through a page's rows, Enter opens one, / goes to the filter, ?
  # lists the page's keys, Esc leaves a field or goes back; any element with
  # data-key="<key>" (data-key-label says what it does) is clicked by its key.
  class Layout < Phlex::HTML
    register_element :turbo_stream_source

    # The nav's links, a plugin's too (PluginNav)
    LINK = "rounded-md px-2.5 py-1.5 text-sm text-muted-foreground hover:bg-accent hover:text-foreground " \
           "hover:no-underline aria-[current=page]:bg-accent aria-[current=page]:font-medium " \
           "aria-[current=page]:text-foreground focus-visible:outline-2 focus-visible:outline-ring"

    # nav: the plugins' entries and assets (PluginNav)
    def initialize(title:, show:, nonce:, content:, nav: PluginNav.new)
      @title = title
      @show = show
      @nonce = nonce
      @content = content
      @nav = nav
    end

    def view_template
      doctype
      html(lang: "en") do
        head do
          meta(charset: "utf-8")
          meta(name: "viewport", content: "width=device-width, initial-scale=1")
          # Turbo styles its progress bar with an inline <style>; this lets it past the CSP.
          meta(name: "csp-nonce", content: @nonce)
          # A plugin's page is refreshed in place (morphed), not reloaded to the top.
          meta(name: "turbo-refresh-method", content: "morph")
          meta(name: "turbo-refresh-scroll", content: "preserve")
          title { "#{@title} · anfs" }
          link(rel: "icon", href: "/favicon.svg", type: "image/svg+xml")
          script(src: "/theme.js")
          # app.css under Tailwind's layers (public/styles.css), Tailwind (tracked: a new build is a
          # reload on the next Turbo visit), then the plugins' own
          link(rel: "stylesheet", href: "/styles.css")
          if (styles = Anfs::Styles.href)
            link(rel: "stylesheet", href: styles, data: { turbo_track: "reload" })
          end
          @nav.stylesheets.each { link(rel: "stylesheet", href: it) }
          script(type: "module", src: "/app.js")
          @nav.scripts.each { script(type: "module", src: it) }
        end
        body(data: { controller: "keys" }) do
          navigation
          main { render @content }
          render KeysHelp.new
          turbo_stream_source(src: "/stream?show=#{@show}")
        end
      end
    end

    private

    # One bar, sticky: the brand, the kinds, the plugins' pages, then Events, Activity and the theme.
    # A phone scrolls it sideways.
    def navigation
      nav(class: "site-nav sticky top-0 z-30 flex items-center gap-0.5 overflow-x-auto whitespace-nowrap border-b " \
                 "border-border bg-background/90 px-4 py-2 backdrop-blur") do
        a(href: "/", class: "brand mr-3 px-2 text-base font-bold tracking-tight", **current("overview")) { "anfs" }
        Anfs::KINDS.each_value do |kind|
          a(href: "/#{kind.key}", class: LINK, **current(kind.key)) { kind.label }
        end
        render @nav
        a(href: "/events", class: "activity ml-auto #{LINK}", **current("events")) { "Events" }
        a(href: "/jobs", class: LINK, **current("jobs")) { "Activity" }
        theme_toggle
      end
    end

    # ruby_ui's ThemeToggle: dark or light, kept in the browser (public/theme.js applies it early)
    def theme_toggle
      render RubyUI::ThemeToggle.new(class: "theme-toggle ml-1 text-muted-foreground", title: "Dark or light") do
        svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 24 24", fill: "none", stroke: "currentColor",
            stroke_width: "2", stroke_linecap: "round", stroke_linejoin: "round", class: "size-4",
            aria_hidden: "true") do |s|
          s.path(d: "M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z")
        end
      end
    end

    def current(key) = key == @show.split(":").first.sub(/\Ajob\z/, "jobs") ? { aria_current: "page" } : {}
  end

  # What ? opens: every key of this page, from its data-key elements and the ones every page has.
  # The keys controller fills the page's part when it opens.
  class KeysHelp < Phlex::HTML
    COMMON = [["J / K", "Next, previous row"], ["Enter", "Open the row"], ["/", "Filter"],
              ["?", "These keys"], ["Esc", "Leave a field, close, go back"]].freeze

    def view_template
      div(id: "keys-help", popover: true, class: "help-pop keys-help", role: "dialog", aria_label: "Keys",
          data: { keys_target: "help" }) do
        strong { "Keys" }
        dl(data: { keys_target: "list" }) do
          COMMON.each do |key, what|
            dt { kbd { key } }
            dd { what }
          end
        end
      end
    end
  end
end
