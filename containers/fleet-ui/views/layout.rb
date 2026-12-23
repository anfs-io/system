# frozen_string_literal: true

module Views
  # The fleet ui's layout (the toolkit's Shell): three places, Home (this node: its fleet, its
  # tools, its tailnet), Nodes (the fleet's) and Tools (every kind this machine's tools list: ppm's
  # packages, anfs's sources, and the installed common tools' through their plugins: pcm's
  # containers, pmm's images and machines). The rail: Home; Fleet (Nodes); Tools (the kinds, then
  # the plugins' entries); Observe (Telemetry).
  class Layout < Shell
    def self.place_of(show)
      case show.to_s
      when "home" then :home
      when "nodes", "node" then :nodes
      else :tools
      end
    end

    private

    def places
      [Place.new(key: :home, label: "Home", href: "/", icon: :home),
       Place.new(key: :nodes, label: "Nodes", href: Nodes::PATH, icon: :system),
       Place.new(key: :tools, label: "Tools", href: tools_href, icon: :packages)]
    end

    def tools_href = Rail.kind_entries(Anfs::KINDS.keys).first&.href || Telemetry.path

    def rail_menu = (@rail_menu ||= FleetMenu.new(nav: @nav, show: @show))

    def brand_href = "/"

    # The app's mark at the top left, as anfs's ui's About logo sits (its classes: the toolkit's CSS)
    def logo
      a(href: "/", class: "about-logo", title: "Home", aria_label: "Home") do
        img(src: "/apple-touch-icon.png", alt: "", width: "28", height: "28", class: "about-logo-img")
      end
    end
  end

  # The fleet ui's rail
  class FleetMenu < Rail::Menu
    def initialize(nav:, show:)
      home = Rail::Entry.new(label: "Home", href: "/", key: "home", icon: :home)
      nodes = [Rail::Entry.new(label: "Nodes", href: Nodes::PATH, key: "nodes", icon: :system)]
      tools = Rail.kind_entries(Anfs::KINDS.keys)
      observe = [Rail::Entry.new(label: "Telemetry", href: Telemetry.path, key: "telemetry", icon: :system)]
      sections = Rail::Menu.sections(nav.entries, first: { fleet: "Fleet", tools: "Tools" },
                                                  last: { observe: "Observe" },
                                                  own: { fleet: nodes, tools:, observe: })
      super(home:, sections:, path: nav.path, show:)
    end
  end
end
