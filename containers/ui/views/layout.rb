# frozen_string_literal: true

require "digest"
require "rack/utils"
require "uri"

module Views
  # The page shell. `show` names what this page displays ("overview", "events",
  # a kind key, or plugin:<name> for a plugin's page); the page updates send
  # updates for that and nothing else. A plugin's page is refreshed whole (Turbo
  # morphs it, keeping the scroll) when a command run from it ends.
  #
  # Four places (anfs-xhlj S1 B; anfs-kygen; anfs-pl69r: Commands is gone, commands are events): Home
  # (what needs you), Work (the plugins' pages: Items), System (every kind, from a menu) and Events
  # (the event log). On a desktop they are the rail (Views::Rail: an icon rail that opens into a
  # menu of sections, anfs-nqwgb); between a phone's width and the rail's (640-767 px) the top bar;
  # on a phone the top bar keeps the brand, the bus and the theme, and the places are a tab bar at
  # the bottom, under the thumb, so nothing is ever off the edge of the screen.
  #
  # Every page has the keyboard layer (public/controllers/keys_controller.js):
  # J/K move through a page's rows, Enter opens one, / goes to the filter, ?
  # lists the page's keys, Esc leaves a field or goes back; any element with
  # data-key="<key>" (data-key-label says what it does) is clicked by its key.
  class Layout < Phlex::HTML
    register_element :turbo_stream_source

    # What of a page's query its page updates render with: a list's filter, page (Anfs::Pager) and
    # order (Anfs::Sort), a detail page's way back (Anfs::Back)
    UPDATED = %w[q all page per sort dir back].freeze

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

    # Back, forward and reload (anfs-ch4yp): Chrome's installed app shows none of its own, so these
    # show only there (app.css, the display modes link_status.js's APP_MODES names); a tab has
    # Chrome's. The history controller does the going, and disables what has nowhere to go.
    HISTORY = [
      ["back", "Back (⌘[)", ["m12 19-7-7 7-7", "M19 12H5"]],
      ["forward", "Forward (⌘])", ["M5 12h14", "m12 5 7 7-7 7"]],
      ["reload", "Reload (⌘R)", ["M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8", "M21 3v5h-5"]]
    ].freeze

    Place = Data.define(:key, :label, :href, :icon)

    # nav: the plugins' places and assets (PluginNav); bus: the bus's state (its dot in the top bar);
    # query: the page's query string, which its page updates render with (a list's page and filter);
    # stale: the banner (StaleBanner: the code on disk is not what is running, its Restart), else nil; updates:
    # false, no page updates (a page nothing changes: Help's); hub: Help's
    # sections (the rail's children of it); org: the organisation the page is in (its rail and
    # places, anfs-ky0g6), nil for Admin's and Help's; switcher: the top bar's organisation switcher
    # (Org::Switcher), or nil; space: the space under the organisation's root the page is in
    # (anfs/technical, anfs-r569a), whose pages its work's places are, or nil; catalog: the kinds the
    # organisation's catalog lists (OrganizationRoutes#org_catalog_keys), its rail's Catalog
    def initialize(title:, show:, nonce:, content:, nav: PluginNav.new, bus: nil, query: "", stale: nil, updates: true, # rubocop:disable Metrics/ParameterLists
                   hub: [], org: nil, switcher: nil, space: nil, catalog: nil)
      @hub = hub
      @catalog = catalog
      @org = org
      @space = space
      @switcher = switcher
      @stale = stale
      @updates = updates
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
        body(data: { controller: "keys link-status" }, class: "md:pl-14") do
          a(href: "#main", class: "skip-link") { "Skip to content" }
          top_bar
          rail
          stale_banner
          main(id: "main", tabindex: "-1", class: "pb-[calc(5rem+env(safe-area-inset-bottom))] sm:pb-6") do
            render @content
          end
          tab_bar
          render KeysHelp.new
          updates_source if @updates
        end
      end
    end

    # Which of the four places a page is in: a command's output is Events' (anfs-pl69r); an
    # organisation's Home is its home, its events Events, its spaces Work and its catalog System's
    # place (Catalog)
    def self.place_of(show)
      case show.to_s
      when "overview", "org" then :home
      when /\Aplugin:/, "spaces", "space", "org-spaces", "org-space" then :work
      when "events", /\Ajob:/, "org-events" then :events
      else :system
      end
    end

    private

    # Where the page's work is: its space's (anfs/technical), else its organisation's
    def org_place = @space || @org.name

    def org_work = @nav.organization_home(org_place) || Anfs.place(org_place, "/spaces")

    # The page updates, with the page's query (a list's page, per and filter), so what they send is
    # this page's; a plugin's page is refreshed whole, at its own address. Its id names the query: a
    # Turbo morph to another query (the filter typed) puts a new element in, which connects again.
    def updates_source
      params = @show.start_with?("plugin:") ? [] : Rack::Utils.parse_query(@query).slice(*UPDATED).to_a
      src = "/updates?show=#{@show}#{"&#{URI.encode_www_form(params)}" unless params.empty?}"
      turbo_stream_source(src:, id: "updates-#{Digest::SHA1.hexdigest(src)[0, 12]}")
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
      link(rel: "stylesheet", href: Anfs::Assets.bundle("/styles.css", ["/app.css"], @nav.asset_roots),
           data: { turbo_track: "reload" })
      if (styles = Anfs::Styles.href)
        link(rel: "stylesheet", href: styles, data: { turbo_track: "reload" })
      end
      @nav.stylesheets.each { link(rel: "stylesheet", href: asset(it), data: { turbo_track: "reload" }) }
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
  end

  # The page as a web app
  class Layout
    private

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

    # The code on disk is not what is running (Anfs::Stale): the restart it needs (StaleBanner)
    def stale_banner
      render @stale if @stale
    end

    def places
      @places ||= @org ? org_places : admin_places
    end

    def admin_places
      [Place.new(key: :home, label: "Admin", href: Anfs::ADMIN, icon: :home),
       (Place.new(key: :work, label: "Work", href: @nav.home, icon: :work) if @nav.home),
       Place.new(key: :system, label: "System", href: System::PATH, icon: :system),
       Place.new(key: :events, label: "Events", href: Events::PATH, icon: :events)].compact
    end

    # An organisation's: its Home, its work (Items when a plugin has them, else its spaces), its
    # catalog, its events; the work and events the page's space's (org_place)
    def org_places
      [Place.new(key: :home, label: "Home", href: @org.path, icon: :home),
       Place.new(key: :work, label: "Work", href: org_work, icon: :work),
       Place.new(key: :system, label: "Catalog", href: @org.path(Anfs::CatalogFilters::KINDS.first), icon: :packages),
       Place.new(key: :events, label: "Events", href: Anfs.place(org_place, "/events"), icon: :events)]
    end

    def here = self.class.place_of(@show)

    def current(place) = place.key == here ? { aria_current: "page" } : {}

    # Sticky: About anfs (the logo: in the corner above the rail on a desktop, first on a phone), the
    # installed app's back, forward and reload, the brand, the places (a desktop's), the bus and the
    # theme
    def top_bar
      header(class: "site-nav sticky top-0 z-30 border-b border-border bg-background/90 backdrop-blur " \
                    "pt-[env(safe-area-inset-top)]") do
        div(class: "mx-auto flex h-12 max-w-[1400px] items-center gap-1 px-4 sm:px-6") do
          render About::Logo.new
          history_buttons
          a(href: @org ? @org.path : "/", class: "brand mr-3 text-base font-bold tracking-tight hover:no-underline") do
            "anfs"
          end
          render @switcher if @switcher
          # From a phone's width to the rail's: the rail has them all beside
          nav(aria_label: "Places", class: "ml-3 hidden items-center gap-1 sm:flex md:hidden") do
            places.each { it.key == :system && !@org ? system_menu(it) : top_link(it) }
          end
          div(class: "ml-auto flex items-center gap-1") do
            search_box
            bus_dot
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
          render(RubyUI::DropdownMenuItem.new(href: System::PATH, class: "font-medium")) { "All of System" }
          render RubyUI::DropdownMenuSeparator.new
          Anfs::KINDS.each_value do |kind|
            render(RubyUI::DropdownMenuItem.new(href: kind.path, **current_kind(kind))) { kind.label }
          end
          render RubyUI::DropdownMenuSeparator.new
          render(RubyUI::DropdownMenuItem.new(href: "#{System::PATH}#phone")) { "Open on your phone" }
          render(RubyUI::DropdownMenuItem.new(href: Telemetry::PATH, **current_telemetry)) { "Telemetry" }
          render(RubyUI::DropdownMenuItem.new(href: Anfs::Help.path, **current_help)) { HelpPages::TITLE }
        end
      end
    end

    def current_kind(kind) = @show == kind.key ? { aria_current: "page" } : {}
    def current_help = @show == "help" ? { aria_current: "page" } : {}
    def current_telemetry = @show == "telemetry" ? { aria_current: "page" } : {}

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
    # reading and answering); in an organisation, its own work
    def tab_href(place) = place.key == :work && !@org ? (@nav.counted || place.href) : place.href

    def icon(name)
      svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", class: "size-5", aria_hidden: "true") do |s|
        Rail::ICONS.fetch(name).each { s.path(d: it) }
      end
    end

    # Work's count: what waits on you, from the plugins (PluginNav#count); none in an organisation
    # (the counts are every organisation's)
    def count(place, tab: false)
      return unless place.key == :work && !@org && (n = @nav.count).positive?

      span(class: tab ? TAB_COUNT : COUNT, aria_label: "#{n} waiting on you") { n.to_s }
    end
  end

  # The top bar's history buttons (the installed app's) and search box
  class Layout
    private

    def history_buttons
      div(class: "app-history", role: "group", aria_label: "History", data: { controller: "history" }) do
        HISTORY.each do |name, tip, paths|
          button(type: "button", class: "app-history-button", aria_label: tip[/\A\w+/], title: tip,
                 data: { action: "history##{name}", history_target: name, controller: "tip" }) do
            svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
                stroke_linejoin: "round", class: "size-4", aria_hidden: "true") { |s| paths.each { s.path(d: it) } }
          end
        end
      end
    end

    # A plugin's search (Anfs::Plugin#search: dsm's, over its stores), from a phone's width up: a
    # GET of the words to its page, which has a box of its own (a phone's place to search)
    def search_box
      return unless (search = @org ? @nav.organization_search(org_place) : @nav.search)

      form(action: search.path, method: "get", role: "search", class: "top-search mr-1 hidden sm:block") do
        label(class: "sr-only", for: "top-search-q") { search.label }
        render SearchClear.new do
          input(id: "top-search-q", type: "search", name: "q", placeholder: "Search…", autocomplete: "off",
                maxlength: 200, aria_label: search.label, title: search.label,
                class: "h-8 w-40 rounded-md border border-input bg-background pr-8 pl-2 text-sm lg:w-56 " \
                       "focus-visible:outline-2 focus-visible:outline-ring")
        end
      end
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
        a(href: Events::PATH, class: "text-primary") { "See the events" }
      end
    end
  end

  # The rail (Views::Rail), and the theme's switch
  class Layout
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

    # The rail: the places in sections, a menu on hover or focus (Views::Rail)
    def rail
      menu = Rail::Menu.new(nav: @nav, show: @show, hub: @hub, org: @org, space: @space, catalog: @catalog)
      render(Rail.new(menu:))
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
