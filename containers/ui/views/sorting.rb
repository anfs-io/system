# frozen_string_literal: true

# Its columns are Anfs::Sort's, at load: development loads the views before lib/ (config.ru)
require_relative "../lib/anfs/sort"

module Views
  # A sortable column's header (anfs-6vcb), sorting on the server (Anfs::Sort): ruby_ui's TableHead
  # with a link, so it works without JS, Tab reaches it and Enter follows it. The link asks for the
  # other direction when the column is the sorted one, else the column's first (A to Z; a time's
  # newest first), from page 1, every other param kept. The sorted column says so with aria-sort and
  # an arrow (▲ ascending, ▼ descending); the others show a faint ⇅ on hover and focus.
  #
  # Modelled on ruby_ui 1.6's DataTableSortHead, which does not fit: it cycles asc, desc, none, sets
  # no aria-sort, puts no attributes on its link (a Turbo frame's data-turbo-frame) and replaces the
  # class it is given.
  #
  # link: data attributes for the link (a plugin's Turbo frame); help: the id of the column's Help
  # popover, opened by a ? beside the label.
  class SortHead < Phlex::HTML
    include Sortable

    ARROWS = { "ascending" => ["m6 15 6-6 6 6"], "descending" => ["m6 9 6 6 6-6"],
               nil => ["m8 9 4-4 4 4", "m8 15 4 4 4-4"] }.freeze
    # An unsorted column's arrows: shown faintly on hover and focus
    FAINT = "opacity-0 group-hover/sort:opacity-50 group-focus-visible/sort:opacity-50"

    def initialize(sort:, key:, href:, link: {}, **attrs)
      @sort = sort
      @key = key
      @href = href
      @link = link
      @help = attrs.delete(:help)
      @attrs = attrs
    end

    def view_template
      label = @sort.columns.fetch(@key).label
      aria = @sort.aria(@key)
      render RubyUI::TableHead.new(scope: "col", aria_sort: aria, data: { sort_key: @key },
                                   **@attrs, class: "sort-head h-9 whitespace-nowrap #{@attrs[:class]}") do
        a(href: @href, data: @link, title: title(label, aria),
          class: "group/sort -mx-1 inline-flex items-center gap-1 rounded-sm px-1 text-inherit hover:text-foreground " \
                 "hover:no-underline focus-visible:outline-2 focus-visible:outline-ring " \
                 "#{"font-semibold text-foreground" if aria}") do
          plain label
          arrow(aria)
        end
        help_button(@help, label) if @help
      end
    end

    private

    def title(label, aria)
      return "Sort by #{label}" unless aria

      "Sorted by #{label}, #{aria}: sort #{aria == "ascending" ? "descending" : "ascending"}"
    end

    def arrow(aria)
      svg(viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", stroke_width: "2", stroke_linecap: "round",
          stroke_linejoin: "round", aria_hidden: "true",
          class: ["size-3.5 shrink-0", (FAINT unless aria)].compact.join(" ")) do |s|
        ARROWS.fetch(aria).each { s.path(d: it) }
      end
    end
  end

  # The same choice where the headers are hidden (a phone): a GET form of two selects, the column and
  # the order, sent on change (public/controllers/sort_form_controller.js; a Sort button without JS),
  # every other param of the page kept but the page. help: [[label, popover id]], the columns' ?
  # (hidden with the headers).
  class SortSelect < Phlex::HTML
    include Sortable

    KEPT_OUT = [Anfs::Sort::SORT_KEY, Anfs::Sort::DIR_KEY, *Anfs::Sort::DROPPED].freeze

    def initialize(sort:, path:, params:, link: {}, **attrs)
      @sort = sort
      @path = path
      @params = params.to_h.transform_keys(&:to_s).except(*KEPT_OUT)
      @link = link
      @help = attrs.delete(:help) || []
      @attrs = attrs
    end

    def view_template
      div(**@attrs, class: ["sort-select", @attrs[:class]].compact.join(" ")) do
        form(method: "get", action: @path, class: "flex items-center gap-2",
             data: { controller: "sort-form", action: "change->sort-form#submit", **@link }) do
          @params.each { |name, values| Array(values).each { input(type: "hidden", name:, value: it) } }
          label(class: "flex min-w-0 flex-1 items-center gap-2 text-sm text-muted-foreground") do
            span { "Sort" }
            render RubyUI::NativeSelect.new(name: Anfs::Sort::SORT_KEY, class: "h-11 bg-background text-foreground",
                                            data: { action: "" }) do
              option(value: "", selected: !@sort.chosen?) { "Default order" } unless @sort.default
              @sort.columns.each_value do |column|
                option(value: column.key, selected: column.key == @sort.key) { column.label }
              end
            end
          end
          label do
            span(class: "sr-only") { "Order" }
            render RubyUI::NativeSelect.new(name: Anfs::Sort::DIR_KEY, class: "h-11 bg-background text-foreground",
                                            data: { action: "" }) do
              option(value: "asc", selected: @sort.dir != "desc") { "Ascending" }
              option(value: "desc", selected: @sort.dir == "desc") { "Descending" }
            end
          end
          noscript { render RubyUI::Button.new(type: :submit, variant: :outline, class: "h-11") { "Sort" } }
        end
        help_line unless @help.empty?
      end
    end

    private

    def help_line
      div(class: "sort-help") do
        @help.each do |label, id|
          span do
            plain label
            help_button(id, label)
          end
        end
      end
    end
  end
end
