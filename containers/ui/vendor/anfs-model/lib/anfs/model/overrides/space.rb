# frozen_string_literal: true

module Anfs
  module Model
    module Wsm
      # What wsm's grammar cannot say of a space (anfs-sbfx0): the organisation it is in and the
      # tree, from its path (org/a/b), never from the parent column; wsm's list takes the path's
      # prefix (spec: "anfs/": anfs and every space under it).
      class Space
        # Space.where(organization: "anfs"): the organisation's spaces, its root among them
        where_as(:organization) { |org| { spec: "#{org}/" } }

        has_many :items, "Anfs::Model::Wim::Item", by: :space

        # The organisation it is in: its path's first segment
        def organization = space.to_s.split("/").first

        # Whether it is its organisation's root space (the space named as the organisation)
        def root? = !space.to_s.include?("/")

        # The space above it (nil for a root), read when asked
        def parent_space
          return if root?

          self.class.find(space.to_s.rpartition("/").first, **scope.transform_keys(&:to_sym))
        end

        # The spaces one segment under its path (anfs/marketing under anfs), one list call: wsm
        # lists every space under the prefix, the tree is the path's
        def children
          prefix = "#{space}/"
          self.class.where(spec: prefix).to_a.select do |row|
            rest = row.space.to_s.delete_prefix(prefix)
            row.space.to_s.start_with?(prefix) && !rest.empty? && !rest.include?("/")
          end
        end

        # Every space under it, at any depth
        def descendants
          prefix = "#{space}/"
          self.class.where(spec: prefix).to_a.select { it.space.to_s.start_with?(prefix) }
        end
      end
    end
  end
end
