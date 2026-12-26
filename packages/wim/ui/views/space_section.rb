# frozen_string_literal: true

module Views
  module Items
    # The Work section of a space's page (anfs-qen3r, anfs-rp3dk; WimUi::Space.facts): the open
    # items of the docs store the space reads, how many wait on you, and links to Items and the
    # Board on that store. The store itself (its prefix and id, whose it is, its register, the
    # notices in force) is dsm's plugin's section, Docs store.
    class SpaceSection < Phlex::HTML
      include Parts

      TERM = "text-muted-foreground"

      def initialize(facts:)
        @facts = facts
      end

      def view_template
        div(class: "wim-space flex min-w-0 flex-col gap-3 text-sm") do
          next unlisted unless @facts.project

          dl(class: "m-0 grid grid-cols-[max-content_minmax(0,1fr)] gap-x-4 gap-y-2") { items }
          links
        end
      end

      private

      def repo = @facts.project.repo

      def unlisted
        p(class: "muted m-0") do
          plain "Its docs store "
          code(class: "text-xs") { @facts.docs["repository"] }
          plain " is not one dsm lists (dsm store list)."
        end
      end

      def items
        dt(class: TERM) { "Open items" }
        dd(class: "m-0") do
          next span(class: "muted") { "could not be read" } unless @facts.list&.ok?

          open = @facts.open_items
          a(href: paths.items_path(repo:), class: "wim-open font-medium") { open.size.to_s }
          waiting = WimUi.waiting(open).size
          span(class: "ml-2 text-xs text-muted-foreground") { "#{waiting} waiting on you" } if waiting.positive?
        end
      end

      def links
        nav(class: "wim-links flex flex-wrap gap-2", aria_label: "The work's pages") do
          [["Items", paths.items_path(repo:)], ["Board", paths.board_path(repo:)]].each do |label, href|
            a(href:, class: "inline-flex h-8 items-center rounded-md border border-border px-3 hover:bg-muted " \
                            "hover:no-underline pointer-coarse:h-11") { label }
          end
        end
      end
    end
  end
end
