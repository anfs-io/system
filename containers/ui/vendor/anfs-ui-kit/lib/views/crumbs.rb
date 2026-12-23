# frozen_string_literal: true

module Views
  # Where a detail page sits (anfs-6vcb): ruby_ui's Breadcrumb, Work › Items › anfs-6vcb, every crumb
  # but the last a link (a place with no page of its own, as Work, is text). The list's crumb goes back
  # to the list as it was (its filters, sort, grouping and page: Anfs::Back). One line on every
  # screen: the crumbs before the last shrink and truncate (their whole text in a tooltip), the last
  # keeps up to most of the line.
  #
  #   render Views::Crumbs.new(trail: [["Work", nil], ["Items", "/items?state=ready"], ["anfs-6vcb", nil]])
  class Crumbs < Phlex::HTML
    LINK = "block truncate rounded-sm hover:no-underline focus-visible:outline-2 focus-visible:outline-ring " \
           "pointer-coarse:py-2.5"

    def initialize(trail:, **attrs)
      @trail = trail
      @attrs = attrs
    end

    def view_template
      render RubyUI::Breadcrumb.new(**@attrs, class: "crumbs mb-3 min-w-0 #{@attrs[:class]}") do
        render RubyUI::BreadcrumbList.new(class: "m-0 list-none flex-nowrap gap-1.5 p-0 sm:gap-2") do
          @trail.each_with_index do |(label, href), index|
            render RubyUI::BreadcrumbSeparator.new if index.positive?
            index == @trail.size - 1 ? page(label) : crumb(label, href)
          end
        end
      end
    end

    private

    def crumb(label, href)
      render RubyUI::BreadcrumbItem.new(class: "min-w-0 shrink") do
        if href
          render RubyUI::BreadcrumbLink.new(href:, title: label, class: LINK) { label }
        else
          span(class: "block truncate") { label }
        end
      end
    end

    def page(label)
      render RubyUI::BreadcrumbItem.new(class: "min-w-0 max-w-[70%] shrink-0") do
        render RubyUI::BreadcrumbPage.new(class: "block truncate font-medium", title: label) { label }
      end
    end
  end
end
