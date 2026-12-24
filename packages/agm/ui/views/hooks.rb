# frozen_string_literal: true

require_relative "../lib/agm_ui"
require_relative "harnesses"

module Views
  # A space's lifecycle hooks on its page (anfs-1msga: agm hook list, each event's actions and the
  # layer that says them) and its guard (anfs-1cmao: agm guard show, the before-edit hook's level,
  # the repositories it covers, a live skip). Read only: a skip is the person's, at a terminal
  # (agm skip, --grant terminal), so it is shown as the command to run.
  module Hooks
    TERM = "text-muted-foreground"

    class SpaceSection < Phlex::HTML
      include Views::Harnesses::Parts

      def initialize(space:, hooks:, guard:)
        @space = space
        @hooks = hooks
        @guard = guard
      end

      def view_template
        div(class: "hooks-space flex min-w-0 flex-col gap-3 text-sm") do
          events
          guard
        end
      end

      private

      def events
        if @hooks.empty?
          p(class: "m-0 #{TERM}") { "No hooks: no layer declares one (agm help hooks)" }
          return
        end
        ul(class: "m-0 flex list-none flex-col gap-1 p-0") do
          @hooks.each do |row|
            li(class: "hooks-row flex flex-wrap items-center gap-2", data: { event: row.event }) do
              span(class: "font-medium") { row.event }
              if row.actions == ["off"]
                badge("off")
              else
                Array(row.actions).each { |a| span(class: "rounded border border-border px-1.5 text-xs") { a } }
              end
              span(class: "text-xs #{TERM}") { "from #{row.from}" } unless row.from.to_s.empty?
            end
          end
        end
        errors = @hooks.map(&:errors).compact.reject(&:empty?).uniq
        errors.each { |e| p(class: "hooks-errors m-0 text-xs text-destructive") { "Left out: #{e}" } }
      end

      def guard
        return failure(@guard, "agm guard show") unless @guard&.ok?

        detail = AgmUi.detail(@guard)
        section(class: "hooks-guard flex min-w-0 flex-col gap-2", data: { level: detail["level"].to_s }) do
          h3(class: "m-0 text-sm font-semibold") { "Guard" }
          if detail["level"].to_s.empty?
            p(class: "m-0 #{TERM}") { "Not guarded: no layer states a level" }
          else
            properties([["Level", -> { badge(detail["level"]) }], ["From", detail["from"]],
                        ["Repositories", Array(detail["repos"]).join(", ")],
                        ["Errors", Array(detail["errors"]).join("; ")]])
            skip(detail)
          end
        end
      end

      def skip(detail)
        live = detail["skip"].respond_to?(:to_h) ? detail["skip"].to_h.transform_keys(&:to_s) : {}
        if live["until"].to_s.empty?
          command("agm skip --space #{@space} '<why>'", "A skip is yours, at a terminal")
        else
          p(class: "hooks-skip m-0") { "Skipped until #{live["until"]} by #{live["by"]}: #{live["reason"]}" }
          command("agm skip remove --space #{@space}", "End it at a terminal")
        end
      end
    end
  end
end
