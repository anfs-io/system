# frozen_string_literal: true

require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    module Quire
      # Builds the classes of a store's document types, by metaprogramming (seaside Q2: built at
      # load, no generated model files): a class per kind the schema describes (Item, Unit,
      # Report), its attributes (the keys' names: unit_id, blocked_by_ids), validations (the
      # schema's and the type's kinds and states) and associations (unit, blocked_by, blocks,
      # external_blocked_by), in mod, where an app's extension files reopen them
      # (Registry#load_extensions).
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
            klass.reader = Reader.new(kind, @registry.gateway)
          end
        end

        def define_attributes(klass, kind)
          kind.fields.each_value do |field|
            opts = field.const ? { default: field.const } : {}
            klass.attribute field.name, Types.for(field), **opts
          end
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
          define_declared_validations(klass, kind)
        end

        # The store's model (its quire.yml's validates) and the type's capabilities' (rollup: a
        # done never set)
        def define_declared_validations(klass, kind)
          kind.validates.each { |name, rule| StoreValidations.define(klass, kind, kind.field(name), rule) }
          klass.validate :rollup_state if kind.capable_kinds("rollup").any?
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
                    klass.kind.associations.any? { it.name == name || it.inverse_of == name } ||
                    @schema.inverses_of(klass.kind.name).any? { it.inverse_of == name }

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

        # The built class of a kind an association names (unit: the document type's kind unit)
        def target(classes, kind)
          classes.fetch(kind) do
            raise ArgumentError, "an association names class_name #{kind}, which none of the store's types builds " \
                                 "(#{classes.keys.join(", ")})"
          end
        end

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

      # The store's model (crag Q15: its quire.yml's item.validates, read from the store's item
      # type) as ActiveModel's validations, Rails' errors on the field: presence, inclusion, format
      # and length, each on the kinds that have the field (x-quire-kinds) and while if: or unless:
      # holds (the state's category). A list's entries are checked each, as the tool checks them
      module StoreValidations
        module_function

        def define(klass, kind, field, rule)
          cond = condition(kind, field, rule)
          klass.validates field.name, presence: true, if: cond if rule["presence"]
          return unless rule.key?("inclusion") || rule.key?("format") || rule.key?("length")

          if field.many?
            klass.validates_each(field.name, if: cond) do |record, name, value|
              Array(value).each { entry_errors(record, name, it, options(field, rule)) }
            end
          else
            klass.validates field.name, **options(field, rule), allow_blank: true, if: cond
          end
        end

        # Whether a record is one the rule is for: its kind has the field, its state's category
        def condition(kind, field, rule)
          want = rule["if"]
          not_want = rule["unless"]
          lambda do |record|
            category = kind.category(record.state)
            field.on?(record.kind) && (want.nil? || category == want) && (not_want.nil? || category != not_want)
          end
        end

        def options(field, rule)
          out = {}
          out[:inclusion] = { in: values(field, rule["inclusion"]) } if rule["inclusion"]
          out[:format] = { with: Regexp.new(rule["format"]), multiline: true } if rule["format"]
          length = rule.fetch("length", {}).to_h.transform_keys(&:to_sym).slice(:maximum, :minimum)
          out[:length] = length if length.present?
          out
        end

        # inclusion's values as the field's type reads them (an integer's 1 for "1")
        def values(field, list)
          type = field.many? ? field.item_type : field.type
          return list.map { Integer(it.to_s, 10) rescue it } if type == "integer" # rubocop:disable Style/RescueModifier

          list.map(&:to_s)
        end

        # One entry of a list against the rules (opts: options'), each error once, as Rails says it
        def entry_errors(record, name, value, opts)
          add(record, name, :inclusion, value: value) if opts[:inclusion] && !opts[:inclusion][:in].include?(value)
          add(record, name, :invalid, value: value) if opts[:format] && !value.to_s.match?(opts[:format][:with])
          length_errors(record, name, value.to_s.size, opts[:length] || {})
        end

        def length_errors(record, name, size, length)
          add(record, name, :too_long, count: length[:maximum]) if length[:maximum] && size > length[:maximum]
          add(record, name, :too_short, count: length[:minimum]) if length[:minimum] && size < length[:minimum]
        end

        def add(record, name, type, **)
          record.errors.add(name, type, **) unless record.errors.added?(name, type, **)
        end
      end

      # The checks a schema implies beyond ActiveModel's validators: each value's JSON type, before
      # any cast; the associations that must resolve in their store
      module SchemaCheck
        INSTANT = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})\z/

        module_function

        def types(record)
          record.class.kind.fields.each_value do |f|
            raw = f.association&.external? ? record.disk_value(f.name) : record.raw(f.name)
            next if raw.nil?

            type_errors(record, f, raw)
            kind_errors(record, f)
          end
        end

        # A field set on a kind that has it not (x-quire-kinds: an epic has no epic_id)
        def kind_errors(record, field)
          return if !record.respond_to?(:kind) || field.on?(record.kind)

          record.errors.add(field.name, "is no field of kind #{record.kind} (the kinds that have it: " \
                                        "#{field.kinds.join(", ")})")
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

        # A map: its required keys, its keys declared when it is closed (a key a patternProperties
        # pattern takes is declared, its value matched by that pattern's schema)
        def object_matches?(value, schema)
          patterns = (schema["patternProperties"] || {}).transform_keys { Regexp.new(it) }
          value.is_a?(Hash) && (schema["required"] || []).all? { value.key?(it) } &&
            value.all? { |k, v| entry_matches?(k, v, schema, patterns) }
        end

        def entry_matches?(key, value, schema, patterns)
          declared = schema.fetch("properties", {})
          return matches?(value, declared[key]) if declared.key?(key)

          pattern = patterns.keys.find { key.to_s.match?(it) }
          return matches?(value, patterns[pattern]) if pattern

          schema["additionalProperties"] != false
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

            next kind_references(record, reflection, local) if reflection.association.kinded?

            (local - reflection.found_keys(record.store_id, local)).each do |missing|
              record.errors.add(reflection.field,
                                "names #{missing}, which is not a #{reflection.association.kind} in this store")
            end
          end
        end

        # An association to a kind (kind: epic, same_kind: its own): each target found, of that kind,
        # and a same-kind chain never back to the record (one read a step, while the chain goes on)
        def kind_references(record, reflection, local)
          found = reflection.klass.in(record.store_id).where(reflection.klass.kind.key => local).to_a
          found = found.to_h { [it.key, it] }
          local.each do |id|
            why = kind_reference_error(record, reflection, id, found[id])
            record.errors.add(reflection.field, why) if why
          end
        end

        def kind_reference_error(record, reflection, id, target)
          a = reflection.association
          want = a.same_kind? ? record.kind : a.target_kind
          return "names #{id}, which is not a #{a.kind} in this store" if target.nil?
          return "names #{id}, of kind #{target.kind}, not #{want}" if target.kind != want
          return "names the record itself" if id == record.key
          return unless a.same_kind? && !a.many? && cycle?(record, reflection, target)

          "names #{id}, whose #{a.field} leads back to #{record.key}: a cycle"
        end

        def cycle?(record, reflection, target)
          seen = []
          node = target
          while node && !seen.include?(node.key)
            return true if node.key == record.key

            seen << node.key
            next_id = node[reflection.field]
            node = next_id && reflection.klass.in(record.store_id).find_by(reflection.klass.kind.key => next_id)
          end
          false
        end
      end
    end
  end
end
