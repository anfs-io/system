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

      def view_template
        button(type: "button", popovertarget: ID, class: "about-logo", title: TITLE, aria_label: TITLE,
               data: { controller: "help", action: "help#place" }) do
          img(src: LOGO, alt: "", width: "28", height: "28", class: "about-logo-img")
        end
        div(id: ID, popover: true, class: "help-pop about-pop", role: "dialog", aria_label: TITLE) do
          strong { TITLE }
          turbo_frame(id: FRAME, src: PATH, loading: "lazy", target: "_top") do
            p(class: "about-reading") { "Reading the versions…" }
          end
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
          span(class: "about-note") { "The Resource hub, read from the installed core: always the running version" }
        end
      end
    end

    def whats_new
      return unless (link = @versions.whats_new)

      slug, version = link
      a(href: Anfs::Resources.path(slug), class: "about-whats-new text-primary") { "What's new in #{version}" }
    end
  end
end
