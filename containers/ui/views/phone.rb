# frozen_string_literal: true

require "rqrcode"

module Views
  # A URL as a QR code: its modules as one SVG path, inline (no image, nothing the CSP has to
  # allow). Black on white whatever the theme, with the standard quiet zone: a phone's camera reads
  # that reliably, and an inverted code not always.
  class QRCode < Phlex::HTML
    QUIET = 4

    def initialize(text, label:, size: 176)
      @text = text
      @label = label
      @size = size
    end

    def view_template
      modules = RQRCode::QRCode.new(@text, level: :m).modules
      side = modules.size + (2 * QUIET)
      svg(xmlns: "http://www.w3.org/2000/svg", viewbox: "0 0 #{side} #{side}", width: @size, height: @size,
          role: "img", aria_label: @label, shape_rendering: "crispEdges",
          class: "qr-code block shrink-0 rounded-md border border-border") do |s|
        s.title { @label }
        s.rect(width: side, height: side, fill: "#fff")
        s.path(d: self.class.path(modules), fill: "#000")
      end
    end

    # Each row's dark runs as one rectangle: "M x y h n v 1 h -n z"
    def self.path(modules)
      modules.each_with_index.flat_map do |row, y|
        x = 0
        row.chunk_while { |a, b| a == b }.filter_map do |run|
          part = "M#{x + QUIET} #{y + QUIET}h#{run.size}v1h-#{run.size}z" if run.first
          x += run.size
          part
        end
      end.join
    end
  end

  # "Open on your phone", in full (System, #phone): this ui's tailnet address as a link, a QR code
  # and a copy button, then how to add it to the Home Screen; when it is not served, how to serve it.
  # Read-only: the ui never changes tailscale (who may write from the tailnet is anfs-4ojg's).
  # tailnet: an Anfs::Tailnet::Snapshot, or nil when not read yet; hosts: the names the ui answers to.
  class Phone < Phlex::HTML
    def initialize(tailnet:, hosts: [])
      @tailnet = tailnet
      @hosts = hosts
    end

    def view_template
      section(id: "phone", aria_labelledby: "phone-title", class: "mb-7 scroll-mt-16") do
        h2(id: "phone-title", class: "mb-2 text-sm font-semibold") { "Open on your phone" }
        render RubyUI::Card.new(class: "rounded-lg p-4 shadow-xs sm:p-5") do
          if @tailnet.nil? then render Loading.new(lines: 2)
          elsif @tailnet.served? then served
          else
            render PhoneSetup.new(tailnet: @tailnet)
            others
          end
        end
      end
    end

    private

    def served
      url = @tailnet.url
      div(class: "flex flex-col gap-5 sm:flex-row sm:items-start") do
        render QRCode.new(url, label: "QR code for #{url}")
        div(class: "min-w-0 flex-1 space-y-4") do
          address(url)
          warnings
          render HomeScreenSteps.new
        end
      end
      others
    end

    def address(url)
      div do
        p(class: "m-0 text-sm text-muted-foreground") do
          "Scan it with the phone's camera, or open the address on any device signed in to your tailnet " \
            "(the Tailscale app)."
        end
        div(class: "mt-2 flex flex-wrap items-center gap-2", data: { controller: "copy" }) do
          a(href: url, class: "tailnet-url min-w-0 font-mono text-sm font-medium break-all",
            data: { copy_target: "source" }) { url }
          render RubyUI::Button.new(variant: :outline, type: "button", class: "copy-button",
                                    data: { action: "copy#copy", copy_target: "button" }) { "Copy" }
        end
        more_urls
      end
    end

    def more_urls
      return if @tailnet.mine.size < 2

      ul(class: "m-0 mt-1 list-none p-0 text-xs text-muted-foreground") do
        @tailnet.mine.drop(1).each { |served| li { a(href: served.url, class: "font-mono") { served.url } } }
      end
    end

    # What would stop the phone: tailscale stopped, a name the ui refuses; and funnel, which
    # publishes it to the internet
    def warnings
      mine = @tailnet.mine.first
      if @tailnet.funnel?
        alert(:destructive, "On the public internet",
              "This address is on Tailscale Funnel: anyone can reach it, and there is no login. " \
              "Turn it off: tailscale funnel --https=443 off")
      end
      unless @tailnet.online?
        alert(:warning, "Tailscale is not running here", "The address answers once Tailscale is up on this machine.")
      end
      return if @hosts.include?(mine.host)

      alert(:warning, "The ui does not answer to #{mine.host} yet",
            "Add ANFS_UI_HOSTS=#{mine.host} to ~/.config/pcm/containers/ui/local.env, then: pcm down ui && pcm up ui")
    end

    def alert(variant, title, text)
      render RubyUI::Alert.new(variant:, class: "py-3") do
        render(RubyUI::AlertTitle.new) { title }
        render(RubyUI::AlertDescription.new(class: "[overflow-wrap:anywhere]")) { text }
      end
    end

    # What else this machine serves (a VM's ui): only listed
    def others
      return if @tailnet.others.empty?

      details(class: "mt-4 text-sm") do
        summary(class: "cursor-pointer text-muted-foreground") do
          "Also served from this machine (#{@tailnet.others.size})"
        end
        ul(class: "m-0 mt-2 list-none space-y-1 p-0") do
          @tailnet.others.each do |served|
            li(class: "flex flex-wrap gap-x-2 text-xs") do
              a(href: served.url, class: "font-mono") { served.url }
              span(class: "text-muted-foreground") { "→ #{served.target}" }
            end
          end
        end
      end
    end
  end

  # How to add the address to a phone's Home Screen (the manifest and icons make it an app there)
  class HomeScreenSteps < Phlex::HTML
    def view_template
      div(class: "grid gap-4 sm:grid-cols-2") do
        steps("iPhone, in Safari", ["Open the address", "Tap Share (the square with an arrow)",
                                    "Tap Add to Home Screen, then Add"])
        steps("Android, in Chrome", ["Open the address", "Tap the ⋮ menu",
                                     "Tap Add to Home screen (or Install app), then Install"])
      end
    end

    private

    def steps(title, lines)
      div do
        h3(class: "m-0 text-sm font-medium") { title }
        ol(class: "m-0 mt-1 list-decimal space-y-0.5 pl-5 text-sm text-muted-foreground") do
          lines.each { |line| li { line } }
        end
      end
    end
  end

  # Phone's part when the ui is not on the tailnet: how to serve it (a command to copy, run by the
  # person: the ui changes nothing), or, when it cannot be known, how to make it known
  class PhoneSetup < Phlex::HTML
    SERVE_ITEM = "anfs-c0gi"

    def initialize(tailnet:)
      @tailnet = tailnet
    end

    def view_template = @tailnet.known? ? not_served : unknown

    private

    def not_served
      p(class: "m-0 font-medium") { "This ui is not on your tailnet yet" }
      p(class: "m-0 mt-1 text-sm text-muted-foreground") do
        "Publish it to your own devices with Tailscale Serve (tailnet only, Tailscale's certificate; the ui " \
          "stays on loopback). Run this on this machine:"
      end
      command("tailscale serve --bg #{@tailnet.port}")
      p(class: "m-0 mt-2 text-xs text-muted-foreground") do
        plain "Never tailscale funnel: that is the public internet, and the ui has no login. Then add its name "
        plain "to ANFS_UI_HOSTS and reload this page. Joining the tailnet will do this for you (#{SERVE_ITEM})."
      end
    end

    def unknown
      p(class: "m-0 font-medium") { "Its tailnet address is not known" }
      p(class: "m-0 mt-1 text-sm text-muted-foreground") do
        "The ui finds it with tsm, the tsm package's tool. Install it, then reload:"
      end
      command("anfs package install anfs/tsm")
      p(class: "m-0 mt-2 text-xs text-muted-foreground [overflow-wrap:anywhere]") { @tailnet.error.lines.first }
    end

    def command(text)
      div(class: "mt-2 flex flex-wrap items-center gap-2", data: { controller: "copy" }) do
        code(class: "rounded bg-muted px-2 py-1 font-mono text-sm", data: { copy_target: "source" }) { text }
        render RubyUI::Button.new(variant: :ghost, type: "button", class: "copy-button",
                                  data: { action: "copy#copy", copy_target: "button" }) { "Copy" }
      end
    end
  end

  # Home's line about it: the address and a link to System's QR code, closed for good with ×
  # (the dismiss controller keeps that in the browser). Only when the ui is served.
  class PhoneHint < Phlex::HTML
    KEY = "anfs-ui:phone-hint"

    def initialize(tailnet:)
      @tailnet = tailnet
    end

    def view_template
      return unless @tailnet&.served?

      div(class: "phone-hint flex items-center gap-3 rounded-lg border border-border bg-background px-4 py-2 text-sm",
          data: { controller: "dismiss", dismiss_key_value: KEY }) do
        a(href: "#{System::PATH}#phone", class: "flex min-h-9 min-w-0 flex-1 items-center gap-2 hover:no-underline") do
          span(class: "shrink-0 font-medium text-foreground") { "Open on your phone" }
          span(class: "min-w-0 truncate font-mono text-xs text-muted-foreground") { @tailnet.url }
          span(class: "shrink-0 text-primary") { "QR code ›" }
        end
        button(type: "button", class: "inline-flex size-9 shrink-0 cursor-pointer items-center justify-center " \
                                      "rounded-md border-0 bg-transparent text-muted-foreground hover:bg-accent",
               aria_label: "Hide this", title: "Hide this", data: { action: "dismiss#dismiss" }) { "×" }
      end
    end
  end
end
