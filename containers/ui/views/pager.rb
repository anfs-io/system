# frozen_string_literal: true

module Views
  # A long list's pages (anfs-i1rk), the one way every list pages: an Anfs::Pager (pagy's maths)
  # drawn with ruby_ui's Pagination. "51–100 of 307", then Previous, the page numbers (pagy's series:
  # 1 … 7 8 9 … 20, the current one marked aria-current) and Next; on a phone "Page 2 of 7" in place
  # of the numbers, every target 44 px. Links, so Tab reaches them and Enter follows them; [ and ]
  # are Previous and Next (the keys layer's data-key). Nothing when the list fits one page. A page
  # past the last says so and links the last.
  #
  # link: data attributes for every link (a plugin's Turbo frame: { turbo_frame:, turbo_action: })
  class Pager < Phlex::HTML
    ITEM = "min-w-9 px-3 tabular-nums pointer-coarse:h-11 pointer-coarse:min-w-11"
    ARROW = { previous: "M15 6l-6 6l6 6", next: "M9 6l6 6l-6 6" }.freeze

    def initialize(pager:, noun: "rows", label: "Pages", link: {})
      @pager = pager
      @noun = noun
      @label = label
      @link = link
    end

    def view_template
      return beyond if @pager.out_of_range?
      return unless @pager.paged?

      # ruby_ui's nav is labelled "pagination"; aria-labelledby names which list's
      id = "pager-#{@label.downcase.gsub(/[^a-z0-9]+/, "-")}"
      render RubyUI::Pagination.new(aria: { labelledby: id },
                                    class: "pager mt-3 flex-wrap items-center justify-between gap-x-4 gap-y-2") do
        span(id:, class: "sr-only") { @label }
        p(class: "pager-range m-0 text-sm text-muted-foreground tabular-nums") do
          "#{@pager.from}–#{@pager.to} of #{@pager.count} #{@noun}"
        end
        render RubyUI::PaginationContent.new(class: "pager-pages m-0 list-none p-0") do
          step(:previous)
          li(class: "max-sm:hidden") do
            ul(class: "m-0 flex list-none flex-row items-center gap-1 p-0") { @pager.series.each { number(it) } }
          end
          li(class: "pager-of px-2 text-sm tabular-nums text-muted-foreground sm:hidden") do
            "Page #{@pager.page} of #{@pager.pages}"
          end
          step(:next)
        end
      end
    end

    private

    # Previous or Next: a link, or a disabled one on the first or last page
    def step(direction)
      page = @pager.public_send(direction)
      text = direction == :previous ? "Previous" : "Next"
      unless page
        return li do
          span(class: "#{button_class(false)} #{ITEM} pointer-events-none opacity-50", aria_disabled: "true") do
            arrow(direction, text)
          end
        end
      end

      data = { **@link, key: direction == :previous ? "[" : "]", key_label: "#{text} page" }
      render RubyUI::PaginationItem.new(href: @pager.url(page), rel: direction == :previous ? "prev" : "next",
                                        class: ITEM, data:) { arrow(direction, text) }
    end

    def arrow(direction, text)
      chevron(direction) if direction == :previous
      span(class: "max-sm:sr-only") { text }
      chevron(direction) if direction == :next
    end

    def chevron(direction)
      svg(viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", class: "size-4", aria_hidden: "true") { it.path(d: ARROW.fetch(direction)) }
    end

    # A page number (the current one a String), or a gap
    def number(item)
      case item
      when :gap
        li do
          span(class: "inline-flex h-9 w-9 items-center justify-center text-muted-foreground", aria_hidden: "true") do
            "…"
          end
        end
      else
        page = item.to_i
        current = item.is_a?(String)
        label = "Page #{page}#{", current" if current}"
        render RubyUI::PaginationItem.new(href: @pager.url(page), active: current, class: ITEM, aria_label: label,
                                          data: @link) { page.to_s }
      end
    end

    def button_class(active) = RubyUI::Button.new(variant: active ? :outline : :ghost).attrs[:class]

    # ?page= past the last: what there is, and the way back
    def beyond
      p(class: "pager-beyond muted mt-3") do
        empty = @pager.count.zero? # rubocop:disable Style/CollectionQuerying
        plain empty ? "Nothing to page through. " : "There is no page #{@pager.page}: "
        unless empty
          a(href: @pager.url(@pager.pages), data: @link) do
            "go to page #{@pager.pages}, the last (#{@pager.count} #{@noun})"
          end
        end
      end
    end
  end
end
