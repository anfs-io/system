# frozen_string_literal: true

module Views
  # A segmented control of views (elk Q9, Backlog.md's List / Board / Flow): links, one of them the
  # current (aria-current="page"), drawn as a raised thumb on a well; each keeps the URL's view, as
  # the caller's hrefs say. A segment may carry a count (a chip). It is navigation, never a form: a
  # segment is a page's URL (the path's or its query's), so a view is shared and bookmarked.
  #
  #   render Views::Segmented.new(segments: [["List", "/items"], ["Graph", "/items/graph", 12]],
  #                               current: "/items/graph", label: "Items")
  #
  # mono: the segments' text in the mono face (a window picker: 14d, 30d, 90d).
  class Segmented < Phlex::HTML
    WELL = "segmented inline-flex h-9 max-w-full items-center gap-0.5 overflow-x-auto rounded-(--radius-control) " \
           "bg-muted p-0.5 text-ink-2 pointer-coarse:h-11"
    SEGMENT = "segmented-item inline-flex h-8 shrink-0 items-center gap-1.5 " \
              "rounded-[calc(var(--radius-control)-2px)] " \
              "px-3 text-sm font-medium whitespace-nowrap hover:text-foreground hover:no-underline " \
              "aria-[current=page]:bg-background aria-[current=page]:text-foreground " \
              "aria-[current=page]:shadow-xs pointer-coarse:h-10"

    # segments: [[label, href], [label, href, count], ...]; current: the href of the current one
    def initialize(segments:, current:, label: "Views", mono: false)
      @segments = segments
      @current = current
      @label = label
      @mono = mono
    end

    def view_template
      nav(aria_label: @label, class: WELL) do
        @segments.each do |text, href, count|
          a(href:, aria_current: ("page" if href == @current), class: "#{SEGMENT}#{" font-mono text-xs" if @mono}") do
            plain text
            span(class: "chip") { count.to_s } if count
          end
        end
      end
    end
  end
end
