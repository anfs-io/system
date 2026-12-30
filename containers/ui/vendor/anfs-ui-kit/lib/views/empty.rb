# frozen_string_literal: true

module Views
  # An empty state (ruby_ui's Empty: anfs-m8uj0's research 5.5): what is empty, what to do next and,
  # where there is one, the action that does it, never a bare "nothing here". Used by ListTable's
  # "nothing matches" and the plugins' empty views.
  #
  #   render Views::Empty.new(title: "No item matches", description: "Clear a filter, or …") do
  #     a(href: cleared) { "Clear the filters" }
  #   end
  #
  # compact: the inline form (a list's or a column's), no dashed box or padding of a page's
  class Empty < Phlex::HTML
    def initialize(title:, description: nil, compact: false, **attrs)
      @title = title
      @description = description
      @compact = compact
      @attrs = attrs
    end

    def view_template(&action)
      box = @compact ? "empty-state items-start gap-2 border-0 p-0 py-4 text-left" : "empty-state gap-3 p-8"
      render RubyUI::Empty.new(**@attrs, class: [box, @attrs[:class]].compact.join(" ")) do
        render RubyUI::EmptyHeader.new(class: ("items-start" if @compact)) do
          render(RubyUI::EmptyTitle.new(class: "text-base")) { @title }
          render(RubyUI::EmptyDescription.new) { @description } if @description
        end
        render(RubyUI::EmptyContent.new(class: ("items-start" if @compact)), &action) if action
      end
    end
  end
end
