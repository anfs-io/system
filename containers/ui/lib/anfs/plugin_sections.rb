# frozen_string_literal: true

module Anfs
  # What a plugin adds to a space's page (/<org>/<space path>, /admin/spaces/<space>; anfs-qen3r),
  # so the ui core knows nothing
  # of what it shows (the docs store: anfs/dsm's ui):
  #
  #   space_section("Records") { |space| Views::Items::SpaceSection.new(...) if ... }   # nil: none here
  #
  # The block is given wsm show's object for the space and answers a Phlex component, or nil.
  module PluginSections
    Section = Data.define(:label, :block)

    def space_section(label, &block) = section_list << Section.new(label:, block:)

    # Its sections for a space: [label, component, error]; a block that raised, its message and no
    # component; one that answered nil, none
    def space_sections(space)
      section_list.filter_map do |section|
        component = section.block.call(space)
        [section.label, component, nil] if component
      rescue StandardError => e
        [section.label, nil, e.message]
      end
    end

    private

    def section_list = (@section_list ||= [])
  end
end
