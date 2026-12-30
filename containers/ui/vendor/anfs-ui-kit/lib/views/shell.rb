# frozen_string_literal: true

require "digest"
require "rack/utils"
require "uri"

module Views
  # The page shell every app on the toolkit draws its pages in (anfs's ui: Views::Layout; the
  # fleet's: Views::FleetLayout): the head (the CSP nonce, the CSRF token, the web app's icons, the
  # theme, the styles and the modules by their content), a sticky top bar (the brand, the places
  # between a phone's width and the rail's, a plugin's search, the app's indicators, the theme's
  # switch), the rail (Views::Rail, from the app's menu), the stale banner, the page, the phone's tab
  # bar under the thumb, the keys' help, and the page updates (the SSE connection that keeps it
  # current: Anfs::PageUpdates). `show` names what the page displays (a kind's key, plugin:<name>,
  # one of the app's): the page updates send updates for that and nothing else; a plugin's page is
  # refreshed whole (a Turbo morph, the scroll kept) when a command run from it ends.
  #
  # An app subclasses it and overrides the hooks (private): places (Place: the top bar's and the tab
  # bar's), rail_menu (a Rail::Menu, nil for none), logo, after_brand, indicators, top_place,
  # count, tab_href, brand_href, badge_count, and the class's place_of (which place a show is in).
  #
  # The installed web app (anfs-k8nhl): <body>'s badge controller puts badge_count on the app's icon
  # (the Badging API) on every render; its reload controller reloads the page at a quiet moment
  # when another process serves the app (Views::Served, Anfs::UIKit.boot); the service worker
  # (public/sw.js, registered by app.js) keeps the assets by content and the offline page.
  #
  # Every page has the keyboard layer (public/controllers/keys_controller.js): J/K move through a
  # page's rows, Enter opens one, / goes to the filter, ? lists the page's keys, Esc leaves a field
  # or goes back; any element with data-key="<key>" (data-key-label says what it does) is clicked by
  # its key.
  class Shell < Phlex::HTML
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

    # nav: the plugins' places and assets (PluginNav); query: the page's query string, which its
    # page updates render with (a list's page and filter); stale: the banner (StaleBanner: the code
    # on disk is not what is running, its Restart), else nil; updates: false, no page updates (a page
    # nothing changes)
    def initialize(title:, show:, nonce:, content:, nav: PluginNav.new, query: "", stale: nil, updates: true) # rubocop:disable Metrics/ParameterLists
      @title = title
      @show = show
      @nonce = nonce
      @content = content
      @nav = nav
      @query = query.to_s
      @stale = stale
      @updates = updates
    end

    def view_template
      doctype
      html(lang: "en") do
        head { head_tags }
        body(data: { controller: "keys link-status badge reload", badge_count_value: badge_count.to_i,
                     reload_served_value: Anfs::UIKit.boot }, class: rail_menu ? "md:pl-14" : nil) do
          a(href: "#main", class: "skip-link") { "Skip to content" }
          top_bar
          rail
          render @stale if @stale
          main(id: "main", tabindex: "-1", class: "pb-[calc(5rem+env(safe-area-inset-bottom))] sm:pb-6") do
            render @content
          end
          tab_bar
          render Jump.new(search:)
          render KeysHelp.new
          render Served.new(Anfs::UIKit.boot)
          updates_source if @updates
        end
      end
    end

    # Which place a page is in (a Place's key): the app's
    def self.place_of(_show) = :home

    private

    # The hooks -----------------------------------------------------------------------------------

    # The top bar's and the phone's places
    def places = []

    # The rail's menu (Rail::Menu), nil for no rail
    def rail_menu = nil

    # Before the history buttons (anfs's About logo)
    def logo; end

    # After the brand (anfs's organisation switcher)
    def after_brand; end

    # Beside the theme's switch (anfs's bus dot)
    def indicators; end

    # A place in the top bar (anfs's System menu is a dropdown)
    def top_place(place) = top_link(place)

    # A place's count in the top bar or the tab bar, or nil
    def place_count(_place) = nil

    # Where a place's tab goes on a phone
    def tab_href(place) = place.href

    # The number on the installed app's icon (what waits on the person), or nil for none
    def badge_count = nil

    def brand_href = "/"

    # The search box's: a plugin's (Anfs::Plugin#search), or nil
    def search = @nav.search

    # ----------------------------------------------------------------------------------------------

    # The page updates, with the page's query (a list's page, per and filter), so what they send is
    # this page's; a plugin's page is refreshed whole, at its own address. Its id names the query: a
    # Turbo morph to another query (the filter typed) puts a new element in, which connects again.
    def updates_source
      params = @show.to_s.start_with?("plugin:") ? [] : Rack::Utils.parse_query(@query).slice(*UPDATED).to_a
      src = "/updates/#{Rack::Utils.escape_path(@show.to_s)}#{"?#{URI.encode_www_form(params)}" unless params.empty?}"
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
      title { "#{@title} · #{Anfs::UIKit.brand}" }
      web_app
      script(src: asset("/theme.js"))
      # app.css under Tailwind's layers (public/styles.css), Tailwind (tracked: a new build is a
      # reload on the next Turbo visit), then the plugins' own
      link(rel: "stylesheet", href: Anfs::Assets.bundle("/styles.css", Anfs::UIKit::STYLE_IMPORTS, @nav.asset_roots),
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

    # Installed on a phone's home screen: its name, icons, a standalone window, the bar's colour (the
    # app's public/ has the icons and the manifest)
    def web_app
      link(rel: "icon", href: "/favicon.svg", type: "image/svg+xml")
      link(rel: "manifest", href: "/manifest.webmanifest")
      link(rel: "apple-touch-icon", href: "/apple-touch-icon.png")
      meta(name: "apple-mobile-web-app-title", content: Anfs::UIKit.brand)
      meta(name: "mobile-web-app-capable", content: "yes")
      meta(name: "apple-mobile-web-app-capable", content: "yes")
      meta(name: "theme-color", content: "#ffffff", media: "(prefers-color-scheme: light)")
      meta(name: "theme-color", content: "#1f2125", media: "(prefers-color-scheme: dark)")
    end

    def here = self.class.place_of(@show)

    def current(place) = place.key == here ? { aria_current: "page" } : {}

    # Sticky: the logo, the installed app's back, forward and reload, the brand, the places (a
    # desktop's), the search, the indicators and the theme
    def top_bar
      header(class: "site-nav sticky top-0 z-30 border-b border-border bg-background/90 backdrop-blur " \
                    "pt-[env(safe-area-inset-top)]") do
        div(class: "mx-auto flex h-12 max-w-[1400px] items-center gap-1 px-4 sm:px-6") do
          logo
          history_buttons
          a(href: brand_href, class: "brand mr-3 text-base font-bold tracking-tight hover:no-underline") do
            Anfs::UIKit.brand
          end
          after_brand
          # From a phone's width to the rail's: the rail has them all beside
          nav(aria_label: "Places", class: "ml-3 hidden items-center gap-1 sm:flex #{"md:hidden" if rail_menu}") do
            places.each { top_place(it) }
          end
          div(class: "ml-auto flex items-center gap-1") do
            search_box
            indicators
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

    def icon(name)
      svg(viewbox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", class: "size-5", aria_hidden: "true") do |s|
        Rail::ICONS.fetch(name, Rail::ICONS[:dot]).each { s.path(d: it) }
      end
    end

    def count(place, tab: false)
      return unless (n = place_count(place)).to_i.positive?

      span(class: tab ? TAB_COUNT : COUNT, aria_label: "#{n} waiting on you") { n.to_s }
    end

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
      return unless (found = search)

      form(action: found.path, method: "get", role: "search", class: "top-search mr-1 hidden sm:block") do
        label(class: "sr-only", for: "top-search-q") { found.label }
        render SearchClear.new do
          input(id: "top-search-q", type: "search", name: "q", placeholder: "Search…", autocomplete: "off",
                maxlength: 200, aria_label: found.label, title: found.label,
                class: "h-8 w-40 rounded-md border border-input bg-background pr-8 pl-2 text-sm lg:w-56 " \
                       "focus-visible:outline-2 focus-visible:outline-ring")
        end
      end
    end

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
      menu = rail_menu
      render(Rail.new(menu:)) if menu
    end
  end

  # ruby_ui's DropdownMenuContent without its style attribute (the CSP allows no inline style; the
  # controller places it through the CSSOM, which the CSP allows): its width and corner as classes
  class MenuContent < RubyUI::DropdownMenuContent
    private

    def wrapper_attrs = super.except(:style).merge(class: [*super[:class], "w-max top-0 left-0"])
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
