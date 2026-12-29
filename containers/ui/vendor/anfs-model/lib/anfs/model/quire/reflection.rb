# frozen_string_literal: true

module Anfs
  module Model
    module Quire
      # One association of a built class, from one x-quire-association (or its inverse). Its macro
      # is the field's shape, never declared:
      #
      # - :belongs_to       one id on the record (item.unit by unit_id)
      # - :has_many_by_ids  a list of ids on the record, in its order (item.blocked_by by blocked_by_ids)
      # - :has_many         the inverse of either: the records whose field names this one
      #                     (item.blocks by blocked_by_ids, unit.items by unit_id)
      #
      # external: the field holds {store_id, record_id} entries into other stores, read as
      # GlobalIDs (item.external_blocked_by). The target is a built class, or a model generated from
      # the OpenRPC when the item type does not describe the kind (unit: Q6 a), found by class_name.
      class Reflection
        attr_reader :macro, :association, :active_record

        def initialize(name:, macro:, association:, owner:, target:, inverse: false) # rubocop:disable Metrics/ParameterLists
          @name = name.to_s
          @macro = macro
          @association = association
          @active_record = owner
          @target = target
          @inverse = inverse
        end

        # The target class (a callable while the classes are being built)
        def klass = @target.respond_to?(:call) ? (@target = @target.call) : @target

        def name = @name.to_sym
        def class_name = klass.name
        def foreign_key = association.field
        def field = association.field
        def external? = association.external?
        def collection? = macro != :belongs_to
        def belongs_to? = macro == :belongs_to

        # Whether the target is a generated model (Anfs::Model::Base: its list and show), not built
        def generated? = klass < ::Anfs::Model::Base

        # The field is the owner's (belongs_to, has many by ids), or the target's (has_many)
        def owner_field? = !@inverse

        # Rails' inverse_of: the reflection at the other end (a generated target has none of its own)
        def inverse_of = generated? ? nil : klass.reflect_on_association(inverse_name)
        def inverse_name = (@inverse ? association.name : association.inverse_of)&.to_sym

        def options
          { class_name: class_name, foreign_key: foreign_key.to_sym, inverse_of: inverse_name,
            external: (true if external?) }.compact
        end

        def inspect
          opts = options.map { |k, v| "#{k}: #{v.inspect}" }.join(", ")
          "#<#{self.class.name.split("::").last} #{macro} :#{name} #{opts}>"
        end

        def registry = active_record.registry

        # The lazy load: belongs_to reads its target now; a collection returns a relation that
        # reads when used; an external field's reader is its attribute (the GlobalIDs)
        def load(record)
          return record[field] if external? && owner_field?

          case macro
          when :belongs_to then load_belongs_to(record)
          when :has_many_by_ids
            ids = Array(record[field])
            owned(record, klass.in(record.store_id).where(klass.kind.key => ids).in_order_of_keys(ids))
          when :has_many
            owned(record, klass.in(record.store_id).where(field => record.key))
          end
        end

        # One call for every record's association (one per store, for external entries, and one
        # for the front matter that holds them). strict: the relation's strict_loading, which the
        # records it loads inherit
        def preload(records, strict: nil)
          return preload_external(records) if external?

          queries = preload_queries(records, strict: strict)
          found = queries.flat_map(&:to_a)
          case macro
          when :belongs_to
            found = by_key(found)
            records.each { |r| r.set_association(name, found[r[field]]) }
          when :has_many_by_ids then preload_by_ids(records, by_key(found), strict)
          when :has_many then preload_inverse(records, found, strict)
          end
        end

        # The queries a preload makes, a relation each (one call each; Relation#to_cli_all prints
        # them): the targets' keys, or the records' keys in the targets' field
        def preload_queries(records, strict: nil)
          return [] if records.empty?

          store_id = records.first.store_id
          return [scope(store_id, strict).where(field => records.map(&:key))] if macro == :has_many

          ids = records.flat_map { |r| Array(r[field]) }.compact.uniq
          return [] if ids.empty?
          return [generated_where(store_id, ids)] if generated?

          [scope(store_id, strict).where(klass.kind.key => ids)]
        end

        # The keys of the targets found here in a store (a changed field's check)
        def found_keys(store_id, keys)
          return generated_where(store_id, keys).to_a.map(&:key).map(&:to_s) if generated?

          klass.in(store_id).where(klass.kind.key => keys).ids
        end

        private

        def load_belongs_to(record)
          id = record[field]
          return nil unless id

          record.strict_loading_check!(self)
          target = find_one(record.store_id, id)
          target && record.strict_loading_for_target!(target, self)
          target
        end

        def find_one(store_id, id)
          return klass.in(store_id).find_by(klass.kind.key => id) unless generated?

          klass.find(id, store: store_id)
        rescue RecordNotFound
          nil
        end

        # A generated model's list of these keys in a store (wim.unit.list {store:, unit: [...]})
        def generated_where(store_id, keys) = klass.where(store: store_id, klass.spec.key => keys)

        def preload_by_ids(records, found, strict)
          records.each do |r|
            mine = Array(r[field])
            rel = scope(r.store_id, strict).where(klass.kind.key => mine).in_order_of_keys(mine)
            r.set_association(name, rel.loaded!(mine.filter_map { found[it] }))
          end
        end

        def preload_inverse(records, found, strict)
          groups = Hash.new { |h, k| h[k] = [] }
          found.each { |t| Array(t[field]).each { groups[it] << t } }
          records.each do |r|
            r.set_association(name, scope(r.store_id, strict).where(field => r.key).loaded!(groups[r.key]))
          end
        end

        def scope(store_id, strict) = strict.nil? ? klass.in(store_id) : klass.in(store_id).strict_loading(strict)

        def by_key(records) = records.to_h { [it.key.to_s, it] }

        def owned(record, relation) = relation.owned_by(record, self)

        # The records' GlobalIDs (their front matter read for those whose rows lack the field: one
        # call), then located with one call per store reachable here; the locator keeps what it
        # found, so gid.find makes no call. A store not reachable here is skipped: its gids read nil
        # The front matter of the records whose rows lack the field: one call
        def read_stored(records)
          unread = records.select { it.unread?(field) }
          return if unread.empty?

          found = active_record.reader.front_matter(unread.first.store_id, unread.map(&:key))
          unread.each { it.stored!(found[it.key] || {}) }
        end

        def preload_external(records)
          read_stored(records)
          gids = records.flat_map { Array(it[field]) }.grep(GlobalID).uniq
          gids.group_by(&:app).each do |store_id, list|
            next unless registry.reachable?(store_id)

            located = by_key(klass.in(store_id).where(klass.kind.key => list.map(&:model_id).uniq).to_a)
            list.each { registry.locator.remember(it, located[it.model_id]) }
          end
        end
      end

      module Preloader
        module_function

        def run(klass, records, names, strict: nil)
          names.each do |name|
            reflection = klass.reflect_on_association(name) or
              raise ArgumentError, "#{klass.name} has no association #{name} to preload"
            reflection.preload(records, strict: strict)
          end
        end
      end
    end
  end
end
