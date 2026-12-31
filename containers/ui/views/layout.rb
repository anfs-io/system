# frozen_string_literal: true

module Views
  # anfs's page shell, on the toolkit's (Views::Shell: the head, the top bar, the rail, the tab bar,
  # the keys, the page updates). What it adds: anfs's places and rail (Views::AnfsMenu), the About
  # logo, the organisation switcher, the bus's dot, the Toolkit menu of kinds.
  #
  # Four places (anfs-xhlj S1 B; anfs-kygen; anfs-pl69r: Commands is gone, commands are events): Home
  # (what needs you), Work (the plugins' pages: Items), Toolkit (every kind, from a menu) and Events
  # (the event log). On a desktop they are the rail (Views::Rail: an icon rail that opens into a
  # menu of sections, anfs-nqwgb); between a phone's width and the rail's (640-767 px) the top bar;
  # on a phone the top bar keeps the brand, the bus and the theme, and the places are a tab bar at
  # the bottom, under the thumb, so nothing is ever off the edge of the screen. System, the
  # machine's page, is the fleet ui's (anfs-k61py).
  class Layout < Shell
    # bus: the bus's state (its dot in the top bar); hub: Help's sections (the rail's children of
    # it); org: the organisation the page is in (its rail and places, anfs-ky0g6), nil for Admin's
    # and Help's; switcher: the top bar's organisation switcher (Org::Switcher), or nil; space: the
    # space under the organisation's root the page is in (anfs/technical, anfs-r569a), whose pages its
    # work's places are, or nil; catalog: the kinds the organisation's catalog lists
    # (OrganizationRoutes#org_catalog_keys), its rail's Catalog. The rest are the Shell's.
    # collections: Admin's menu's (Anfs::Collections; empty: its sections as before); update: the
    # host's updates (Anfs::Updates::State, nil when there is no Settings): a set ready is the logo's dot;
    # recording: this browser's consent to record (Recordings::State, nil for none): its indicator and
    # its recorder; reload: true, a Turbo visit to the page is a full load (a replay's, whose styles
    # need the page's own CSP)
    def initialize(bus: nil, hub: [], org: nil, switcher: nil, space: nil, catalog: nil, collections: nil, # rubocop:disable Metrics/ParameterLists
                   update: nil, recording: nil, reload: false, **)
      super(**)
      @recording = recording
      @reload = reload
      @collections = collections
      @update_ready = Anfs::Updates.ready?(update)
      @bus = bus
      @hub = hub
      @org = org
      @switcher = switcher
      @space = space
      @catalog = catalog
    end

    # Which of the four places a page is in: a command's output is Events' (anfs-pl69r); an
    # organisation's Home is its home, its events Events, its spaces Work and its catalog the
    # Toolkit's place (Catalog); core's Settings (the host's: anfs-x3638) is the Toolkit's too
    def self.place_of(show)
      return :system if show.to_s == "plugin:#{Anfs::Updates::PLUGIN}"

      case show.to_s
      when "overview", "org", /\Acollection-/ then :home
      when /\Aplugin:/, "spaces", "space", "org-spaces", "org-space" then :work
      when "events", /\Ajob:/, "org-events" then :events
      else :system
      end
    end

    private

    def rail_menu
      @rail_menu ||= AnfsMenu.new(nav: @nav, show: @show, hub: @hub, org: @org, space: @space, catalog: @catalog,
                                  collections: @collections, recordings: !@recording.nil?)
    end

    def logo = render(About::Logo.new(ready: @update_ready))
    def after_brand = (render @switcher if @switcher)
    def brand_href = @org ? @org.path : "/"

    def indicators
      render Recordings::Indicator.new(state: @recording) if @recording&.on?
      bus_dot
    end

    # The recording's (stencil, anfs-60csf): its state in the head, tracked (a change of consent is a
    # full load on the next Turbo visit, which starts or stops the recorder); rrweb and the recorder
    # only while this browser records (off, nothing is loaded); rrweb and the player on Recordings'
    # pages
    def head_tags
      super
      meta(name: "turbo-visit-control", content: "reload") if @reload
      return unless @recording&.enabled

      meta(name: "anfs-recording", content: @recording.on? ? "on" : "off", data: { turbo_track: "reload",
                                                                                   url: Recordings::PATH })
    end

    def modules
      super
      player = @show.to_s == "recordings"
      return unless player || @recording&.on?

      link(rel: "stylesheet", href: asset("/vendor/rrweb/rrweb.css")) if player
      script(src: asset("/vendor/rrweb/rrweb.min.js"), defer: true)
      script(type: "module", src: asset(player ? "/recording/player.js" : "/recording/recorder.js"))
    end

    def search = @org ? @nav.organization_search(org_place) : @nav.search

    # Where the page's work is: its space's (anfs/technical), else its organisation's
    def org_place = @space || @org.name

    def org_work = @nav.organization_home(org_place) || Anfs.place(org_place, "/spaces")

    def places
      @places ||= @org ? org_places : admin_places
    end

    # Toolkit's place: its first kind's page, as the rail orders them (Packages)
    def toolkit_href = Rail.kind_entries(Anfs::KINDS.keys - AnfsMenu::WORK).first&.href || Telemetry.path

    def admin_places
      [Place.new(key: :home, label: "Admin", href: Anfs::ADMIN, icon: :home),
       (Place.new(key: :work, label: "Work", href: @nav.home, icon: :work) if @nav.home),
       Place.new(key: :system, label: "Toolkit", href: toolkit_href, icon: :system),
       Place.new(key: :events, label: "Events", href: Events::PATH, icon: :events)].compact
    end

    # An organisation's: its Home, its work (Items when a plugin has them, else its spaces), its
    # catalog, its events; the work and events the page's space's (org_place)
    def org_places
      [Place.new(key: :home, label: "Home", href: @org.path, icon: :home),
       Place.new(key: :work, label: "Work", href: org_work, icon: :work),
       Place.new(key: :system, label: "Catalog", href: @org.path(Anfs::CatalogFilters.kinds.first), icon: :packages),
       Place.new(key: :events, label: "Events", href: Anfs.place(org_place, "/events"), icon: :events)]
    end

    def top_place(place) = place.key == :system && !@org ? toolkit_menu(place) : top_link(place)

    # Toolkit on a desktop: a menu of every kind (ruby_ui's DropdownMenu), then Telemetry and Help
    def toolkit_menu(place)
      render RubyUI::DropdownMenu.new(class: "system-menu relative", options: { placement: "bottom-start" }) do
        render RubyUI::DropdownMenuTrigger.new do
          button(type: "button", class: "#{LINK} #{MENU_BUTTON}",
                 aria_haspopup: "menu", data: { current: (here == :system).to_s }) do
            plain place.label
            chevron
          end
        end
        render MenuContent.new(class: "w-52") do
          Anfs::KINDS.each_value do |kind|
            render(RubyUI::DropdownMenuItem.new(href: kind.path, **current_show(kind.key))) { kind.label }
          end
          render RubyUI::DropdownMenuSeparator.new
          render(RubyUI::DropdownMenuItem.new(href: Telemetry.path, **current_show("telemetry"))) { "Telemetry" }
          render(RubyUI::DropdownMenuItem.new(href: Anfs::Help.path, **current_show("help"))) { HelpPages::TITLE }
        end
      end
    end

    def current_show(key) = @show == key ? { aria_current: "page" } : {}

    # On a phone Work opens what waits on you, when something does (anfs-xhlj 4: the phone is for
    # reading and answering); in an organisation, its own work
    def tab_href(place) = place.key == :work && !@org ? (@nav.counted || place.href) : place.href

    # Work's count: what waits on you, from the plugins (PluginNav#count); none in an organisation
    # (the counts are every organisation's)
    def place_count(place) = (@nav.count if place.key == :work && !@org)

    # The installed app's badge (anfs-k8nhl): what waits on you, the plugins' counts (the rail's
    # Work count, PluginNav#count), every organisation's on every page
    def badge_count = @nav.count
  end

  # The bus's dot in the top bar, and its popover
  class Layout
    private

    # The bus as a dot (anfs-kygen: the line that said more is gone from the pages): its state and
    # since when as the dot's title (hover), and in a popover the dot opens (a click, a tap on a
    # phone); in words only when it is down, or a job's preview (no dot: off the bus on purpose)
    def bus_dot
      return unless @bus

      down = %i[unreachable broken].include?(@bus.state)
      button(type: "button", popovertarget: BusDot::ID, title: BusDot.title(@bus), aria_label: BusDot.title(@bus),
             data: { controller: "help", action: "help#place" },
             class: "bus-dot inline-flex h-9 min-w-9 cursor-pointer items-center justify-center gap-1.5 rounded-md " \
                    "border-0 bg-transparent px-2 text-xs text-muted-foreground hover:bg-accent " \
                    "pointer-coarse:min-w-11") do
        if @bus.state == :off
          span(class: "bus-preview font-medium") { BusDot::WORDS[:off] }
        else
          span(class: "inline-block size-2 rounded-full #{BusLine::TONES.fetch(@bus.state, "bg-ring animate-pulse")}",
               aria_hidden: "true")
          span(class: "font-medium text-destructive") { "Bus down" } if down
        end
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

  # What the bus dot says, in words (its title): the state, since when (UTC: the popover's line has
  # the viewer's time) and what it means for the lists
  module BusDot
    ID = "bus-pop"
    WORDS = { connected: "Bus connected", unreachable: "Bus unreachable", broken: "Bus broken",
              off: "Preview: not on the live bus" }.freeze

    def self.title(bus, now: Time.now)
      words = WORDS[bus.state]
      return "Bus connecting…" unless words

      every = "lists are re-read every #{Anfs::RECONCILE / 60} minutes"
      return "#{words} (the job #{bus.detail}): #{every}." if bus.state == :off

      since = bus.since ? " since #{Clock.text(bus.since.getutc, now.getutc, :day)}" : ""
      return "#{words}#{since} (#{bus.detail}): lists change as events come." if bus.state == :connected

      "#{words}#{since}: #{bus.detail}. Lists are re-read every #{Anfs::RECONCILE / 60} minutes meanwhile."
    end
  end
end
