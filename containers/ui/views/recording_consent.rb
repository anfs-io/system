# frozen_string_literal: true

module Views
  # Recordings' consent (stencil, anfs-60csf): the ask over every page until this browser answers,
  # the switch, and the top bar's indicator while it records (Views::Recordings, Anfs::Recordings)
  class Recordings < Phlex::HTML
    # The switch: Record (on) or Stop / Not now (off), a form through Turbo (its fetch says its
    # origin: a plain form's would be null, as the referrer policy is no-referrer), back to the page
    class Switch < Phlex::HTML
      def initialize(state:, on:, label:, variant:)
        @state = state
        @on = on
        @label = label
        @variant = variant
      end

      def view_template
        form(method: "post", action: CONSENT, class: "m-0 inline-flex") do
          input(type: "hidden", name: "_csrf", value: @state.csrf)
          input(type: "hidden", name: "consent", value: @on ? "on" : "off")
          input(type: "hidden", name: "back", value: @state.back) if @state.back
          render RubyUI::Button.new(type: :submit, variant: @variant, size: :sm) { @label }
        end
      end
    end

    # Over every page until this browser answers: the ask, Record and Not now
    class Banner < Phlex::HTML
      def initialize(state:)
        @state = state
      end

      def view_template
        return unless @state.ask?

        div(role: "region", aria_label: "Recording", id: "recording-ask",
            class: "recording-ask mx-auto mb-4 flex max-w-[1400px] flex-wrap items-center gap-x-3 gap-y-2 " \
                   "rounded-lg border border-border bg-card px-3 py-2.5 text-sm text-card-foreground shadow-xs " \
                   "sm:px-4") do
          p(class: "m-0 min-w-0 flex-1 basis-full leading-snug sm:basis-0") do
            plain "#{ASK} "
            a(href: PATH, class: "text-primary") { "What is kept" }
          end
          div(class: "flex flex-wrap items-center gap-2") do
            render Switch.new(state: @state, on: true, label: "Record", variant: :primary)
            render Switch.new(state: @state, on: false, label: "Not now", variant: :ghost)
          end
        end
      end
    end

    # The banner over a page's content
    class Around < Phlex::HTML
      def initialize(state:, content:)
        @state = state
        @content = content
      end

      def view_template
        render Banner.new(state: @state)
        render @content
      end
    end

    # In the top bar while this browser records: a red dot and Recording, which stops it
    class Indicator < Phlex::HTML
      def initialize(state:)
        @state = state
      end

      def view_template
        form(method: "post", action: CONSENT, class: "recording-indicator m-0 inline-flex") do
          input(type: "hidden", name: "_csrf", value: @state.csrf)
          input(type: "hidden", name: "consent", value: "off")
          input(type: "hidden", name: "back", value: @state.back) if @state.back
          button(type: "submit", title: "Recording this session: click to stop", aria_label: "Stop recording",
                 class: "inline-flex h-9 min-w-9 cursor-pointer items-center justify-center gap-1.5 rounded-md " \
                        "border-0 bg-transparent px-2 text-xs font-medium text-destructive hover:bg-accent " \
                        "pointer-coarse:min-w-11") do
            span(class: "inline-block size-2 animate-pulse rounded-full bg-destructive", aria_hidden: "true")
            span(class: "max-sm:sr-only") { "Recording" }
          end
        end
      end
    end
  end
end
