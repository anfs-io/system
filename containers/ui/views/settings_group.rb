# frozen_string_literal: true

module Views
  # A group of settings, as iOS Settings draws one (anfs-x3638): a small title over a card of rows,
  # each a label (with a line under it: what it does now, or the row's error) and its control on the
  # right, a switch (SettingsSwitch), a value or an action; a footnote under the card. Phone first:
  # each row is at least 44 px high, the card the page's width up to max-w-2xl.
  #
  #   render Views::SettingsGroup.new(title: "Software Update", id: "software-update") do |g|
  #     g.row("Download ahead", id: "download", hint: "Fetched before you install") { g.switch(...) }
  #   end
  class SettingsGroup < Phlex::HTML
    ROW = "settings-row flex min-h-11 flex-wrap items-center gap-x-3 gap-y-2 px-4 py-2.5"

    def initialize(title:, id:, footer: nil)
      @title = title
      @id = id
      @footer = footer
    end

    def view_template(&)
      section(id: @id, class: "settings-group", aria_labelledby: "#{@id}-title") do
        h2(id: "#{@id}-title",
           class: "m-0 mb-1.5 px-4 text-xs font-medium uppercase tracking-wide text-muted-foreground") { @title }
        div(class: "settings-card divide-y divide-border overflow-hidden rounded-xl border border-border bg-card " \
                   "text-card-foreground shadow-xs") do
          yield(self) if block_given?
        end
        p(class: "m-0 mt-1.5 px-4 text-xs text-muted-foreground") { @footer } if @footer
      end
    end

    # One row: its label (a <label> for the control's input when input: names it), the line under
    # it (hint: text, or a block that writes it: a time), its error (role alert, in the destructive
    # tone; empty, for a script to fill), the control the block draws; attrs go on the row (a
    # Stimulus controller)
    def row(text, id:, hint: nil, error: nil, input: nil, **attrs, &) # rubocop:disable Metrics/ParameterLists
      div(id: "setting-#{id}", class: ROW, **attrs) do
        div(class: "min-w-0 flex-1") do
          if input
            label(for: input, class: "block text-sm font-medium") { text }
          else
            p(class: "m-0 text-sm font-medium") { text }
          end
          if hint
            p(class: "settings-hint m-0 mt-0.5 text-xs text-muted-foreground") do
              hint.respond_to?(:call) ? hint.call : hint
            end
          end
          p(class: "settings-error m-0 mt-0.5 text-xs text-destructive empty:hidden", role: "alert",
            data: { settings_error: "" }) { error.to_s }
        end
        div(class: "flex shrink-0 items-center gap-2", &) if block_given?
      end
    end

    # A value on the right of a row, muted, as iOS's (03:00–05:00, the version)
    def value(text) = span(class: "settings-value text-sm text-muted-foreground tabular-nums") { text }

    # The row's switch (SettingsSwitch); attrs are its input's (name, id, checked, disabled, data)
    def switch(**) = render(SettingsSwitch.new(**))
  end

  # ruby_ui's Switch, reachable by keyboard: its checkbox visually hidden (sr-only) instead of not
  # rendered (ruby_ui 1.6's `hidden`), with role switch, so Tab reaches it, Space turns it, and a
  # screen reader says it is a switch and whether it is on; the focus ring on the track
  class SettingsSwitch < RubyUI::Switch
    TRACK = ["peer inline-flex h-6 w-11 shrink-0 cursor-pointer items-center rounded-full border-2 border-transparent",
             "bg-input transition-colors has-checked:bg-primary",
             "has-disabled:cursor-not-allowed has-disabled:opacity-50",
             "has-focus-visible:outline-none has-focus-visible:ring-2 has-focus-visible:ring-ring",
             "has-focus-visible:ring-offset-2 has-focus-visible:ring-offset-background"].freeze

    def view_template
      label(class: TRACK) do
        input(type: "hidden", name: attrs[:name], value: @unchecked_value) if @include_hidden
        input(**attrs, type: "checkbox", role: "switch", class: "peer sr-only", value: @checked_value)
        span(class: "pointer-events-none block h-5 w-5 translate-x-0 rounded-full bg-background shadow-lg ring-0 " \
                    "transition-transform peer-checked:translate-x-5")
      end
    end
  end
end
