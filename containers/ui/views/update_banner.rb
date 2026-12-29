# frozen_string_literal: true

module Views
  # On every page but Settings itself, when a set is ready (anfs-x3638): "An update is ready ·
  # Install now · Tonight · Later", over the page's content. Its buttons are forms (they work without
  # script; Turbo sends them otherwise) to the settings plugin's routes: Install now and Tonight
  # change the host, so only a viewer who may act has them; Later is this browser's (a cookie, until
  # another set is ready). Its own page updates (/updates/update-banner: App#watch) redraw it when an
  # upgrade.* event comes or a command run from Settings ends.
  class UpdateBanner < Phlex::HTML
    ID = "update-banner"

    # state: Anfs::Updates::State, or nil; later: this browser's Later cookie; may_act: the viewer;
    # csrf: the session's token (the forms' _csrf, as a form without script sends it); back: the
    # page it is on (Later goes back there)
    def initialize(state:, later:, may_act:, csrf:, back: nil)
      @state = state
      @later = later
      @may_act = may_act
      @csrf = csrf
      @back = back
    end

    attr_reader :back

    def self.text(state)
      return "anfs #{state.available} is available" unless state.available.to_s.empty?

      state.ready.to_i == 1 ? "An update is ready" : "#{state.ready} updates are ready"
    end

    def view_template
      div(id: ID) do
        next unless Anfs::Updates.banner?(@state, @later)

        div(role: "status", class: "update-banner mx-auto mb-4 flex max-w-[1400px] flex-wrap items-center gap-x-3 " \
                                   "gap-y-2 rounded-lg border border-border bg-card px-3 py-2.5 text-sm " \
                                   "text-card-foreground shadow-xs sm:px-4") do
          div(class: "flex min-w-0 flex-1 basis-full items-center gap-3 sm:basis-0") do
            dot
            p(class: "m-0 min-w-0 flex-1 leading-snug") do
              plain "#{self.class.text(@state)} for this host. "
              a(href: Anfs.place(nil, Anfs::Updates::PATH), class: "text-primary") { "What it brings" }
            end
          end
          div(class: "flex flex-wrap items-center gap-2") do
            if @may_act
              post(Anfs::Updates::UPGRADE, "Install now", variant: :primary)
              post("#{Anfs::Updates::UPGRADE}/tonight", "Tonight", variant: :outline)
            end
            post("#{Anfs::Updates::UPGRADE}/later", "Later", variant: :ghost, back: @back)
          end
        end
      end
    end

    private

    def dot = span(class: "inline-block size-2 shrink-0 rounded-full bg-primary", aria_hidden: "true")

    def post(path, label, variant:, back: nil)
      form(method: "post", action: Anfs.place(nil, path), class: "m-0") do
        input(type: "hidden", name: "_csrf", value: @csrf)
        input(type: "hidden", name: "back", value: back) if back
        render RubyUI::Button.new(type: :submit, variant:, size: :sm) { label }
      end
    end

    # Its page updates: the banner again when the host's updates change (the page's path with it,
    # for Later's way back)
    class Source < Phlex::HTML
      register_element :turbo_stream_source

      def initialize(back: nil)
        @back = back
      end

      def view_template
        query = @back ? "?#{URI.encode_www_form(back: @back)}" : ""
        turbo_stream_source(src: "/updates/#{ID}#{query}", id: "updates-#{ID}")
      end
    end

    # The banner over a page's content, and its page updates
    class Around < Phlex::HTML
      def initialize(banner:, content:)
        @banner = banner
        @content = content
      end

      def view_template
        render @banner
        render Source.new(back: @banner.back)
        render @content
      end
    end
  end
end
