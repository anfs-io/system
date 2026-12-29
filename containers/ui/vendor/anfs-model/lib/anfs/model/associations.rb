# frozen_string_literal: true

module Anfs
  module Model
    # A model's relations to others (Base extends it): each a method that reads (a Relation), never
    # an attribute that looks free; preload reads one for every row in one call
    module Associations
      # An association (has_many): its name, the target's class name, the target's filter the
      # key goes in, the attribute that is the key here
      Association = Data.define(:name, :class_name, :by, :key) do
        def target = Object.const_get(class_name)
      end

      # A relation of another model, by a filter of its list: has_many :items, "Anfs::Item",
      # by: :space (Item.where(space: <key>)). Its method reads it each time it is enumerated (a
      # Relation), unless the record was read with preload.
      def has_many(name, class_name, by:, key: nil) # rubocop:disable Naming/PredicatePrefix -- ActiveRecord's word
        assoc = Association.new(name:, class_name:, by:, key: key || spec.key)
        associations[name.to_sym] = assoc
        define_method(name) do |**more|
          return preloaded_of(name) if preloaded?(name) && more.empty?

          assoc.target.where(assoc.by => public_send(assoc.key), **more)
        end
      end

      def associations = (@associations ||= superclass.respond_to?(:associations) ? superclass.associations.dup : {})

      def association(name)
        associations.fetch(name.to_sym) { raise ArgumentError, "#{self.name} has no relation #{name}" }
      end

      # The records of an association for every row, in one call (Relation#preload)
      def preload_into(rows, name)
        assoc = association(name)
        target = assoc.target
        unless target.spec.filter?(assoc.by)
          raise CannotPreload, "#{target.spec.list.fetch(:method)}'s #{assoc.by} takes no globs: " \
                               "#{name} cannot be read for every #{self.name} in one call"
        end
        keys = rows.map { it.public_send(assoc.key) }.uniq
        found = keys.empty? ? [] : target.where(assoc.by => keys).to_a
        grouped = found.group_by { it.public_send(assoc.by) }
        rows.each { it.preloaded(name, grouped.fetch(it.public_send(assoc.key), []).freeze) }
      end
    end
  end
end
