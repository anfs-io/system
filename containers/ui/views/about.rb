# frozen_string_literal: true

module Views
  # About anfs (anfs-dcp1f), as macOS's About: the app's logo in the top bar's top-left corner (the
  # icon a phone's home screen shows), a button that opens a popover (a click or a tap; a tap outside
  # or Esc closes it, focus back on the logo: the browser's popover). The versions are its lazy
  # frame's (GET /about), read when it first opens, so no page waits on them: anfs's (the
  # release's), the docs' (the installed core's: the running version, a difference said), the ui's
  # and anfsd's, and a link to What's new.
  class About < Phlex::HTML
    register_element :turbo_frame

    ID = "about-pop"
    FRAME = "about"
    PATH = "/about"
    LOGO = "/apple-touch-icon.png"
    TITLE = "About anfs"

    # The logo and its popover, for the layout's top bar
    class Logo < Phlex::HTML
      register_element :turbo_frame

      READY = "#{TITLE}: an update is ready".freeze

      # ready: a set of updates is ready for this host (Anfs::Updates): a dot on the logo, as a phone
      # app's badge, and the popover links Settings
      def initialize(ready: false)
        @ready = ready
      end

      def view_template
        title = @ready ? READY : TITLE
        button(type: "button", popovertarget: ID, class: "about-logo", title:, aria_label: title,
               data: { controller: "help", action: "help#place" }) do
          span(class: "relative inline-block") do
            img(src: LOGO, alt: "", width: "28", height: "28", class: "about-logo-img")
            dot if @ready
          end
        end
        div(id: ID, popover: true, class: "help-pop about-pop", role: "dialog", aria_label: TITLE) do
          strong { TITLE }
          ready_link if @ready
          turbo_frame(id: FRAME, src: PATH, loading: "lazy", target: "_top") do
            p(class: "about-reading") { "Reading the versions…" }
          end
        end
      end

      private

      def dot
        span(class: "about-logo-dot absolute -top-0.5 -right-0.5 size-2.5 rounded-full bg-primary ring-2 " \
                    "ring-background", aria_hidden: "true")
      end

      def ready_link
        a(href: Anfs.place(nil, Anfs::Updates::PATH), class: "about-update block text-sm text-primary") do
          "An update is ready: Settings"
        end
      end
    end

    # versions: Anfs::About::Versions
    def initialize(versions:)
      @versions = versions
    end

    def view_template
      turbo_frame(id: FRAME, target: "_top") do
        dl(class: "about-versions") do
          row("anfs", @versions.release, "The release running here: core, anfsd and the event spec, as one")
          docs_row
          row("anfs-ui", @versions.ui, "This dashboard")
          row("anfsd", @versions.anfsd, "The daemon: the bus's recorder and the agents' dispatcher")
        end
        whats_new
      end
    end

    private

    def row(name, version, about)
      dt { name }
      dd do
        span(class: "about-version") { version || "unknown" }
        span(class: "about-note") { about }
      end
    end

    def docs_row
      dt { "Docs" }
      dd do
        span(class: "about-version") { @versions.docs || "unknown" }
        if @versions.docs_differ?
          span(class: "about-note about-differ") { "Not the running version: these docs are another checkout's" }
        else
          span(class: "about-note") { "Help, read from the installed core: always the running version" }
        end
      end
    end

    def whats_new
      return unless (link = @versions.whats_new)

      slug, version = link
      a(href: Anfs::Help.path(slug), class: "about-whats-new text-primary") { "What's new in #{version}" }
    end
  end
end
