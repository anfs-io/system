# frozen_string_literal: true

require "digest"
require "rack/utils"
require "uri"

module Views
  # The page shell. `show` names what this page displays ("overview", "events",
  # a kind key, or plugin:<name> for a plugin's page); the event stream sends
  # updates for that and nothing else. A plugin's page is refreshed whole (Turbo
  # morphs it, keeping the scroll) when a command run from it ends.
  #
  # Five places (anfs-xhlj S1 B; anfs-kygen: Activity's two tabs became places of their own): Home
  # (what needs you), Work (the plugins' pages: Items), System (every kind, from a menu), Events (the
  # event log) and Commands (the commands run from here). On a desktop they are the top bar; on a
  # phone the top bar keeps the brand, the bus and the theme, and the places are a tab bar at the
  # bottom, under the thumb, so nothing is ever off the edge of the screen.
  #
  # The icon rail (anfs-wcnh2, a trial): the places (each plugin's own, System's page) as icons down
  # the far left with tooltips, beside the top bar, switched per browser by the top bar's rail
  # button (rail_controller.js, or ?rail=on|off in any address); never on a phone.
  #
  # Every page has the keyboard layer (public/controllers/keys_controller.js):
  # J/K move through a page's rows, Enter opens one, / goes to the filter, ?
  # lists the page's keys, Esc leaves a field or goes back; any element with
  # data-key="<key>" (data-key-label says what it does) is clicked by its key.
  class Layout < Phlex::HTML
    register_element :turbo_stream_source

    # What of a page's query its event stream renders with: a list's filter, page (Anfs::Pager) and
    # order (Anfs::Sort), a detail page's way back (Anfs::Back)
    STREAMED = %w[q all page per sort dir back].freeze

    # A place in the top bar
    LINK = "inline-flex h-9 items-center gap-1.5 rounded-md px-3 text-sm text-muted-foreground hover:bg-accent " \
           "hover:text-foreground hover:no-underline aria-[current=page]:bg-selected " \
           "aria-[current=page]:font-medium aria-[current=page]:text-primary focus-visible:outline-2 " \
           "focus-visible:outline-ring"
    # A place in the phone's tab bar: a 56px target, icon over label
    TAB = "relative flex min-h-14 flex-1 flex-col items-center justify-center gap-0.5 text-[11px] font-medium " \
          "text-muted-foreground hover:no-underline aria-[current=page]:text-primary focus-visible:outline-2 " \
          "focus-visible:-outline-offset-2 focus-visible:outline-ring"

    COUNT = "count rounded-full bg-warning px-1.5 text-xs font-semibold text-warning-foreground"
    TAB_COUNT = "count absolute top-1.5 left-1/2 ml-2 min-w-4 rounded-full bg-warning px-1 text-center text-[10px] " \
                "leading-4 font-semibold text-warning-foreground"

    MENU_BUTTON = "cursor-pointer border-0 bg-transparent data-[current=true]:bg-selected " \
                  "data-[current=true]:font-medium data-[current=true]:text-primary"

    Place = Data.define(:key, :label, :href, :icon)

    # Lucide's (ISC) outlines, 24x24, stroke currentColor
    ICONS = {
      home: ["M3 10.5 12 3l9 7.5", "M5 9.5V20a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9.5"],
      work: ["M9 11l3 3 8-8", "M20 12v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h9"],
      system: ["M4 4h16v6H4z", "M4 14h16v6H4z", "M8 7h.01", "M8 17h.01"],
      events: ["M22 12h-4l-3 9L9 3l-3 9H2"],
      commands: ["M4 17l6-6-6-6", "M12 19h8"]
    }.freeze

    # nav: the plugins' places and assets (PluginNav); bus: the bus's state (its dot in the top bar);
    # query: the page's query string, which its event stream renders with (a list's page and filter);
    # stale: what to say when the code on disk is not what is running (Anfs::Stale), else nil
    def initialize(title:, show:, nonce:, content:, nav: PluginNav.new, bus: nil, query: "", stale: nil) # rubocop:disable Metrics/ParameterLists
      @stale = stale
      @title = title
      @show = show
      @nonce = nonce
      @content = content
      @nav = nav
      @bus = bus
      @query = query.to_s
    end

    def view_template
      doctype
      html(lang: "en") do
        head { head_tags }
        body(data: { controller: "keys" }, class: "md:rail-on:pl-14") do
          a(href: "#main", class: "skip-link") { "Skip to content" }
          top_bar
          rail
          stale_banner
          main(id: "main", tabindex: "-1", class: "pb-[calc(5rem+env(safe-area-inset-bottom))] sm:pb-6") do
            render @content
          end
          tab_bar
          render KeysHelp.new
          stream_source
        end
      end
    end

    # Which of the five places a page is in
    def self.place_of(show)
      case show.to_s
      when "overview" then :home
      when /\Aplugin:/ then :work
      when "events" then :events
      when "jobs", /\Ajob:/ then :commands
      else :system
      end
    end

    private

    # The event stream, with the page's query (a list's page, per and filter), so what it sends is
    # this page's; a plugin's page is refreshed whole, at its own address. Its id names the query: a
    # Turbo morph to another query (the filter typed) puts a new element in, which connects again.
    def stream_source
      params = @show.start_with?("plugin:") ? [] : Rack::Utils.parse_query(@query).slice(*STREAMED).to_a
      src = "/stream?show=#{@show}#{"&#{URI.encode_www_form(params)}" unless params.empty?}"
      turbo_stream_source(src:, id: "stream-#{Digest::SHA1.hexdigest(src)[0, 12]}")
    end

    def head_tags
      meta(charset: "utf-8")
      meta(name: "viewport", content: "width=device-width, initial-scale=1, viewport-fit=cover")
      # Turbo styles its progress bar with an inline <style>; this lets it past the CSP.
      meta(name: "csp-nonce", content: @nonce)
      # A plugin's page is refreshed in place (morphed), not reloaded to the top.
      meta(name: "turbo-refresh-method", content: "morph")
      meta(name: "turbo-refresh-scroll", content: "preserve")
      # The session's CSRF token: Turbo sends it as X-CSRF-Token with every write it submits (a
      # plugin's PATCH; route_csrf). Rendered by the app (its context), never elsewhere.
      meta(name: "csrf-token", content: context[:app].csrf_token) if context[:app]
      title { "#{@title} · anfs" }
      web_app
      script(src: asset("/theme.js"))
      # app.css under Tailwind's layers (public/styles.css), Tailwind (tracked: a new build is a
      # reload on the next Turbo visit), then the plugins' own
      link(rel: "stylesheet", href: asset("/styles.css"))
      if (styles = Anfs::Styles.href)
        link(rel: "stylesheet", href: styles, data: { turbo_track: "reload" })
      end
      @nav.stylesheets.each { link(rel: "stylesheet", href: asset(it)) }
      modules
    end

    # The modules by their content (Anfs::Assets, anfs-oyg9s): the import map first (every import
    # to its versioned URL; tracked: a changed module is a reload on the next Turbo visit), then
    # app.js and the plugins' index.js at those same URLs, so a plugin's "/app.js" is the page's
    def modules
      script(type: "importmap", nonce: @nonce, data: { turbo_track: "reload" }) do
        raw(safe(Anfs::Assets.importmap(@nav.asset_roots)))
      end
      script(type: "module", src: asset("/app.js"))
      @nav.scripts.each { script(type: "module", src: asset(it)) }
    end

    def asset(url) = Anfs::Assets.path(url, @nav.asset_roots)

    # Installed on a phone's home screen: its name, icons, a standalone window, the bar's colour
    def web_app
      link(rel: "icon", href: "/favicon.svg", type: "image/svg+xml")
      link(rel: "manifest", href: "/manifest.webmanifest")
      link(rel: "apple-touch-icon", href: "/apple-touch-icon.png")
      meta(name: "apple-mobile-web-app-title", content: "anfs")
      meta(name: "mobile-web-app-capable", content: "yes")
      meta(name: "apple-mobile-web-app-capable", content: "yes")
      meta(name: "theme-color", content: "#ffffff", media: "(prefers-color-scheme: light)")
      meta(name: "theme-color", content: "#1f2125", media: "(prefers-color-scheme: dark)")
    end
  end

  # The layout's places: the top bar's, the System menu, the phone's tab bar
  class Layout
    private

    # The code on disk is not what is running (Anfs::Stale): the restart it needs
    def stale_banner
      return unless @stale

      div(role: "status", class: "stale bg-warning text-warning-foreground") do
        p(class: "mx-auto max-w-[1400px] px-4 py-2 text-sm font-medium sm:px-6") { @stale }
      end
    end

    def places
      @places ||= [
        Place.new(key: :home, label: "Home", href: "/", icon: :home),
        (Place.new(key: :work, label: "Work", href: @nav.home, icon: :work) if @nav.home),
        Place.new(key: :system, label: "System", href: "/system", icon: :system),
        Place.new(key: :events, label: "Events", href: "/events", icon: :events),
        Place.new(key: :commands, label: "Commands", href: "/commands", icon: :commands)
      ].compact
    end

    def here = self.class.place_of(@show)

    def current(place) = place.key == here ? { aria_current: "page" } : {}

    # Sticky: the brand, the places (a desktop's), the bus and the theme
    def top_bar
      header(class: "site-nav sticky top-0 z-30 border-b border-border bg-background/90 backdrop-blur " \
                    "pt-[env(safe-area-inset-top)]") do
        div(class: "mx-auto flex h-12 max-w-[1400px] items-center gap-1 px-4 sm:px-6") do
          a(href: "/", class: "brand mr-4 text-base font-bold tracking-tight hover:no-underline") { "anfs" }
          nav(aria_label: "Places", class: "hidden items-center gap-1 sm:flex") do
            places.each { it.key == :system ? system_menu(it) : top_link(it) }
          end
          div(class: "ml-auto flex items-center gap-1") do
            bus_dot
            rail_toggle
            theme_toggle
          end
        end
      end
    end

    def top_link(place)
      a(href: place.href, class: LINK, **current(place)) do
        plain place.label
        count(place)
      end
    end

    # System on a desktop: a menu of every kind (ruby_ui's DropdownMenu), the System page first
    def system_menu(place)
      render RubyUI::DropdownMenu.new(class: "system-menu relative", options: { placement: "bottom-start" }) do
        render RubyUI::DropdownMenuTrigger.new do
          button(type: "button", class: "#{LINK} #{MENU_BUTTON}",
                 aria_haspopup: "menu", data: { current: (here == :system).to_s }) do
            plain place.label
            chevron
          end
        end
        render MenuContent.new(class: "w-52") do
          render(RubyUI::DropdownMenuItem.new(href: "/system", class: "font-medium")) { "All of System" }
          render RubyUI::DropdownMenuSeparator.new
          Anfs::KINDS.each_value do |kind|
            render(RubyUI::DropdownMenuItem.new(href: "/#{kind.key}", **current_kind(kind))) { kind.label }
          end
          render RubyUI::DropdownMenuSeparator.new
          render(RubyUI::DropdownMenuItem.new(href: "/system#phone")) { "Open on your phone" }
        end
      end
    end

    def current_kind(kind) = @show == kind.key ? { aria_current: "page" } : {}

    def chevron
      svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", class: "size-3.5",
          aria_hidden: "true") { |s| s.path(d: "m6 9 6 6 6-6") }
    end

    # The phone's places, fixed at the bottom, clear of the home indicator
    def tab_bar
      nav(aria_label: "Places", class: "tab-bar fixed inset-x-0 bottom-0 z-30 flex border-t border-border " \
                                       "bg-background/95 pb-[env(safe-area-inset-bottom)] backdrop-blur sm:hidden") do
        places.each do |place|
          a(href: tab_href(place), class: TAB, **current(place)) do
            icon(place.icon)
            span { place.label }
            count(place, tab: true)
          end
        end
      end
    end

    # On a phone Work opens what waits on you, when something does (anfs-xhlj 4: the phone is for
    # reading and answering)
    def tab_href(place) = place.key == :work ? (@nav.counted || place.href) : place.href

    def icon(name)
      svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", class: "size-5", aria_hidden: "true") do |s|
        ICONS.fetch(name).each { s.path(d: it) }
      end
    end

    # Work's count: what waits on you, from the plugins (PluginNav#count)
    def count(place, tab: false)
      return unless place.key == :work && (n = @nav.count).positive?

      span(class: tab ? TAB_COUNT : COUNT, aria_label: "#{n} waiting on you") { n.to_s }
    end
  end

  # The bus's dot in the top bar, and its popover
  class Layout
    private

    # The bus as a dot (anfs-kygen: the line that said more is gone from the pages): its state and
    # since when as the dot's title (hover), and in a popover the dot opens (a click, a tap on a
    # phone); in words only when it is down
    def bus_dot
      return unless @bus

      down = %i[unreachable broken].include?(@bus.state)
      button(type: "button", popovertarget: BusDot::ID, title: BusDot.title(@bus), aria_label: BusDot.title(@bus),
             data: { controller: "help", action: "help#place" },
             class: "bus-dot inline-flex h-9 min-w-9 cursor-pointer items-center justify-center gap-1.5 rounded-md " \
                    "border-0 bg-transparent px-2 text-xs text-muted-foreground hover:bg-accent " \
                    "pointer-coarse:min-w-11") do
        span(class: "inline-block size-2 rounded-full #{BusLine::TONES.fetch(@bus.state, "bg-ring animate-pulse")}",
             aria_hidden: "true")
        span(class: "font-medium text-destructive") { "Bus down" } if down
      end
      bus_pop
    end

    def bus_pop
      div(id: BusDot::ID, popover: true, class: "help-pop bus-pop text-sm", role: "dialog", aria_label: "The bus") do
        render BusLine.new(bus: @bus)
        a(href: "/events", class: "text-primary") { "See the events" }
      end
    end
  end

  # The icon rail and its switch (anfs-wcnh2, a trial), and the theme's switch
  class Layout
    RAIL = "rail fixed bottom-0 left-0 top-[calc(3rem+env(safe-area-inset-top))] z-20 flex w-14 flex-col " \
           "items-center gap-1 border-r border-border bg-background py-3 max-md:hidden rail-off:hidden"

    private

    # ruby_ui's ThemeToggle: dark or light, kept in the browser (public/theme.js applies it early)
    def theme_toggle
      render RubyUI::ThemeToggle.new(class: "theme-toggle inline-flex size-9 items-center justify-center " \
                                            "text-muted-foreground", title: "Dark or light") do
        svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 24 24", fill: "none", stroke: "currentColor",
            stroke_width: "2", stroke_linecap: "round", stroke_linejoin: "round", class: "size-4",
            aria_hidden: "true") do |s|
          s.path(d: "M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z")
        end
      end
    end

    # The icon rail's switch (a desktop's): on or off in this browser
    def rail_toggle
      button(type: "button", class: "rail-toggle hidden size-9 cursor-pointer items-center justify-center rounded-md " \
                                    "border-0 bg-transparent text-muted-foreground hover:bg-accent " \
                                    "aria-pressed:text-primary md:inline-flex",
             title: "Icons down the left (a trial)", aria_label: "Icons down the left (a trial)", aria_pressed: "false",
             data: { controller: "rail", action: "rail#toggle" }) do
        svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 24 24", fill: "none", stroke: "currentColor",
            stroke_width: "2", stroke_linecap: "round", stroke_linejoin: "round", class: "size-4",
            aria_hidden: "true") do |s|
          s.path(d: "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Z")
          s.path(d: "M9 3v18")
        end
      end
    end

    # The rail: Home, each plugin's pages (Work's), System, Events, Commands; a tooltip each (tip_controller)
    def rail
      nav(aria_label: "Places (rail)", class: RAIL) do
        rail_places.each do |place, label, current|
          a(href: place.href, title: label, aria_label: label, aria_current: ("page" if current),
            data: { controller: "tip" },
            class: "relative inline-flex size-10 items-center justify-center rounded-lg text-muted-foreground " \
                   "hover:bg-accent hover:text-foreground hover:no-underline aria-[current=page]:bg-selected " \
                   "aria-[current=page]:text-primary focus-visible:outline-2 focus-visible:outline-ring") do
            icon(place.icon)
            count(place, tab: true) if place.key == :work
          end
        end
      end
    end

    # [[place, its tooltip, current]]: Work as a place per plugin (Work: Items), the others as the bar's
    def rail_places
      places.flat_map do |place|
        next [[place, place.label, place.key == here]] unless place.key == :work

        @nav.plugins.map do |plugin|
          [Place.new(key: :work, label: plugin.label, href: plugin.home, icon: :work), "Work: #{plugin.label}",
           @show == "plugin:#{plugin.name}"]
        end
      end
    end
  end

  # ruby_ui's DropdownMenuContent without its style attribute (the CSP allows no inline style; the
  # controller places it through the CSSOM, which the CSP allows): its width and corner as classes
  class MenuContent < RubyUI::DropdownMenuContent
    private

    def wrapper_attrs = super.except(:style).merge(class: [*super[:class], "w-max top-0 left-0"])
  end

  # What the bus dot says, in words (its title): the state, since when (UTC: the popover's line has
  # the viewer's time) and what it means for the lists
  module BusDot
    ID = "bus-pop"
    WORDS = { connected: "Bus connected", unreachable: "Bus unreachable", broken: "Bus broken" }.freeze

    def self.title(bus, now: Time.now)
      words = WORDS[bus.state]
      return "Bus connecting…" unless words

      since = bus.since ? " since #{Clock.text(bus.since.getutc, now.getutc, :day)}" : ""
      return "#{words}#{since} (#{bus.detail}): lists change as events come." if bus.state == :connected

      "#{words}#{since}: #{bus.detail}. Lists are re-read every #{Anfs::RECONCILE / 60} minutes meanwhile."
    end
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
