# frozen_string_literal: true

require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    module Quire
      # Builds the classes of a store's item type, by metaprogramming (seaside Q2: built at load,
      # no generated model files): a class per kind the schema describes (Item), its attributes
      # (the keys' names: unit_id, blocked_by_ids), validations (the schema's and the type's kinds
      # and states) and associations (unit, blocked_by, blocks, external_blocked_by), in mod, where
      # an app's extension files reopen them (Registry#load_extensions). A kind the schema only
      # names (unit) is the tool's generated model (Q6 a), in mod too (Registry#generated).
      class Builder
        def initialize(registry)
          @registry = registry
          @schema = registry.schema
        end

        def build(mod)
          classes = @schema.kinds.values.to_h do |kind|
            klass = new_class(kind)
            mod.const_set(kind.name.camelize, klass)
            klass.define_relation_class! # Item::Relation, once Item is named
            define_attributes(klass, kind)
            define_validations(klass, kind)
            define_derived(klass)
            [kind.name, klass]
          end
          classes.each_value { define_associations(it, classes) }
          classes
        end

        private

        def new_class(kind)
          view_fields = @registry.view_fields(kind.name)
          Class.new(Base).tap do |klass|
            klass.kind = kind
            klass.registry = @registry
            klass.reflections = {}
            klass.scopes = {}
            klass.field_names = kind.fields.keys.freeze
            klass.field_aliases = {}
            klass.derived_names = (view_fields - kind.fields.keys).freeze
            klass.reader = Reader.new(kind, @registry.gateway, view_fields: view_fields)
          end
        end

        def define_attributes(klass, kind)
          kind.fields.each_value do |field|
            opts = field.const ? { default: field.const } : {}
            klass.attribute field.name, Types.for(field), **opts
          end
          # a field the view lacks is read through [] (its front matter, when not read yet)
          klass.reader.stored_only.each { |name| klass.define_method(name) { self[name] } }
          # a field named store_id (a report's: the store it names, none when written by hand) is read
          # through []; store_id stays the store the record is read from (what its reads and gid use)
          klass.define_method(:store_id) { @store_id } if kind.field("store_id")
          # where and order take an association's name for its field (unit: for unit_id)
          kind.associations.each { |a| klass.field_aliases[a.name] = a.field unless a.name == a.field }
        end

        def define_validations(klass, kind)
          kind.required.each do |name|
            klass.validates name, presence: true unless name == "type" || kind.field(name)&.type == "array"
          end
          # the type's lists: its kinds and its workflow states
          { "kind" => kind.kinds, "state" => kind.states }.each do |name, list|
            klass.validates name, inclusion: { in: list }, allow_nil: true if list.any? && kind.field(name)
          end
          kind.fields.each_value { field_validations(klass, it) unless it.name == "type" }
          klass.define_method(:schema_types) { SchemaCheck.types(self) }
          klass.define_method(:schema_references) { SchemaCheck.references(self) }
          klass.validate :schema_types, :schema_references
        end

        def field_validations(klass, field)
          klass.validates field.name, inclusion: { in: field.enum }, allow_nil: true if field.enum
          if field.pattern && field.type == "string"
            klass.validates field.name, format: { with: field.pattern }, allow_nil: true
          end
          if field.min_length || field.max_length
            klass.validates field.name, length: { minimum: field.min_length, maximum: field.max_length }.compact,
                                        allow_nil: true
          end
          return unless field.minimum || field.maximum

          klass.validates field.name, numericality: { greater_than_or_equal_to: field.minimum,
                                                      less_than_or_equal_to: field.maximum }.compact, allow_nil: true
        end

        # A reader for each column the view derives that no field, association or method of a
        # record has (blocked and blocked?, depth, progress, url): read only, from the row
        def define_derived(klass)
          klass.derived_names.each do |name|
            next if klass.method_defined?(name) || klass.private_method_defined?(name) ||
                    klass.kind.associations.any? { it.name == name || it.inverse_of == name }

            klass.define_method(name) { derived[name] }
            klass.define_method(:"#{name}?") { derived[name] == true } if name == "blocked"
          end
        end

        # The macro from the field's shape: an id, belongs_to; a list of ids, has many by ids; the
        # inverse of either, has_many. Never declared
        def define_associations(klass, classes)
          kind = klass.kind
          kind.associations.each do |a|
            add(klass, Reflection.new(name: a.name, macro: a.macro, association: a, owner: klass,
                                      target: target(classes, a.kind)))
            define_writer(klass, a) unless a.external?
          end
          @schema.inverses_of(kind.name).each do |a|
            next unless classes.key?(a.owner)

            add(klass, Reflection.new(name: a.inverse_of, macro: :has_many, association: a, owner: klass,
                                      target: classes.fetch(a.owner), inverse: true))
          end
        end

        # A built class, else the tool's generated model of that kind (unit: Anfs::Model::Wim::Unit,
        # the registry's own subclass of it)
        def target(classes, kind) = classes[kind] || @registry.generated(kind)

        def add(klass, reflection)
          name = reflection.name.to_s
          own_field = reflection.owner_field? && reflection.field == name
          if klass.reflections.key?(name) || (klass.field_names.include?(name) && !own_field)
            raise ArgumentError, "#{klass.kind.name}.#{name}: two declarations take this name"
          end

          klass.reflections[name] = reflection
          # an external field is its own reader (its GlobalIDs); every other association a method
          klass.define_method(name) { association(name) } unless own_field
        end

        # The record's own field only: item.unit = a_unit (or its key) writes unit_id; item.blocked_by
        # = [records or ids] writes blocked_by_ids. An inverse has no writer: it is the other end's
        def define_writer(klass, association)
          field = association.field
          klass.define_method("#{association.name}=") do |value|
            key = ->(v) { v.respond_to?(:key) ? v.key : v }
            self[field] = association.many? ? Array(value).map(&key) : key.call(value)
            reset_associations
          end
        end
      end

      # The checks a schema implies beyond ActiveModel's validators: each value's JSON type, before
      # any cast; the associations that must resolve in their store
      module SchemaCheck
        INSTANT = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})\z/

        module_function

        def types(record)
          record.class.kind.fields.each_value do |f|
            next if record.unread?(f.name)

            raw = f.association&.external? ? record.disk_value(f.name) : record.raw(f.name)
            type_errors(record, f, raw) unless raw.nil?
          end
        end

        def type_errors(record, field, raw)
          if field.const && raw != field.const
            record.errors.add(field.name, "must be #{field.const}")
          elsif !type_ok?(raw, field)
            record.errors.add(field.name, "must be #{type_word(field)}")
          elsif field.many?
            list_errors(record, field, raw)
          end
        end

        def type_word(field)
          return "a date" if field.date?
          return "a time (ISO 8601, its offset)" if field.instant?
          return "one of its schema's shapes" if field.one_of

          "of type #{field.type}"
        end

        def type_ok?(raw, field)
          return field.one_of.any? { matches?(raw, it) } if field.one_of

          case field.type
          when "string" then string_ok?(raw, field)
          when "integer" then raw.is_a?(Integer)
          when "array" then raw.is_a?(Array)
          when "object" then raw.is_a?(Hash)
          when "boolean" then [true, false].include?(raw)
          else true
          end
        end

        def string_ok?(raw, field)
          if field.date? then raw.is_a?(Date) || (raw.is_a?(String) && raw.match?(/\A\d{4}-\d{2}-\d{2}\z/))
          elsif field.instant? then raw.is_a?(Time) || (raw.is_a?(String) && raw.match?(INSTANT))
          else raw.is_a?(String)
          end
        end

        def list_errors(record, field, raw)
          raw.each do |v|
            next if matches?(v, field.items)

            record.errors.add(field.name, "holds #{v.inspect}, which its schema does not allow")
          end
          record.errors.add(field.name, "names one twice") if raw.uniq.size != raw.size
        end

        # A value against the subset of JSON Schema the item type uses
        def matches?(value, schema)
          return true if schema.nil?
          return schema["anyOf"].any? { matches?(value, it) } if schema["anyOf"]
          return schema["oneOf"].one? { matches?(value, it) } if schema["oneOf"]

          case schema["type"]
          when "string" then string_matches?(value, schema)
          when "object" then object_matches?(value, schema)
          when "array" then value.is_a?(Array) && value.all? { matches?(it, schema["items"]) }
          when "integer" then value.is_a?(Integer)
          else true
          end
        end

        def string_matches?(value, schema)
          value.is_a?(String) && (schema["pattern"].nil? || value.match?(schema["pattern"])) &&
            (schema["enum"].nil? || schema["enum"].include?(value)) && value.size >= schema.fetch("minLength", 0)
        end

        def object_matches?(value, schema)
          value.is_a?(Hash) && (schema["required"] || []).all? { value.key?(it) } &&
            (schema["additionalProperties"] != false || value.keys.all? { schema.fetch("properties", {}).key?(it) }) &&
            value.all? { |k, v| matches?(v, schema.dig("properties", k)) }
        end

        # Each changed local association names a record of its kind in the record's store, one
        # call each; an external entry is not checked here (a store not reachable here is kept,
        # unresolved), the tool checks what it writes
        def references(record)
          changed = record.changed
          record.class.reflect_on_all_associations.each do |reflection|
            next unless reflection.owner_field? && !reflection.external? && changed.include?(reflection.field)

            local = Array(record[reflection.field]).grep(String)
            next if local.empty?

            (local - reflection.found_keys(record.store_id, local)).each do |missing|
              record.errors.add(reflection.field,
                                "names #{missing}, which is not a #{reflection.association.kind} in this store")
            end
          end
        end
      end
    end
  end
end
