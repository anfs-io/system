# frozen_string_literal: true

require "digest"
require "json"
require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    module Quire
      # A store's schemas (dsm schema show's, each a Schemas::Definition: beret, 1z8u88k7lm; Decided
      # 24-25) read into the parts the models are built from: a Kind per schema that is a class (the
      # record, a type, a schema with fields of its own), its fields (the JSON Schema's properties
      # merged down what it builds on: types, enums, required, patterns, lengths, ranges, formats,
      # x-anfs-kinds), its kinds, its capabilities, and its associations (x-anfs-association, Rails'
      # keys: seaside's Decided lines), across the schemas (an item's reports are the inverse of a
      # report's item_ids); and the item type as the store applies it (type: its states, what a
      # page's workflow reads). Only what the models need.
      class Schema
        # x-anfs-association's keys. polymorphic (refs: local ids and pairs of any kind) is read
        # and builds no association yet: a polymorphic association is a case of its own. kind and
        # same_kind are Quire's for a type's kinds (STI's role): the target is of that kind
        # (epic_id's epic), or of the record's own (parent_id), its chain never back to it
        KEYS = %w[class_name inverse_of name external polymorphic kind same_kind].freeze

        # A field's x-anfs-association. class_name the target kind, inverse_of the inverse's name
        # on it, name the association's only when it is not the field's Rails name (unit_id gives
        # unit), external a field of {store_id, record_id} entries into other stores. The macro is
        # never declared: it is the field's shape
        Association = Struct.new(:field, :owner, :class_name, :many, :external, :declared_name, :inverse_of,
                                 :target_kind, :same_kind, keyword_init: true) do
          def name
            return declared_name.to_s if declared_name
            return field.to_s if external

            f = field.to_s
            return f.delete_suffix("_ids").pluralize if f.end_with?("_ids")

            f.delete_suffix("_id")
          end

          def kind = class_name
          def external? = external
          def many? = many
          def same_kind? = same_kind == true

          # Whether the target's kind is checked (kind: or same_kind:)
          def kinded? = !target_kind.nil? || same_kind?

          # one id: belongs_to; a list of ids: has many by ids
          def macro = many ? :has_many_by_ids : :belongs_to
        end

        # kinds: x-anfs-kinds, the kinds of the type that have the field (nil: every kind); inherit:
        # x-anfs-inherit, the field through which a record with no value of its own takes the
        # value of the record it names, up the chain (crag Q2: a subtask's epic; nil: none)
        Field = Struct.new(:name, :type, :item_type, :enum, :const, :pattern, :format, :minimum, :maximum,
                           :min_length, :max_length, :items, :one_of, :association, :kinds, :inherit,
                           keyword_init: true) do
          def many? = type == "array"
          def on?(kind) = kinds.nil? || kinds.include?(kind.to_s)
          def date? = format == "date"
          def instant? = format == "date-time"
        end

        # A kind of record the schema describes: its name (item), plural (items), key (id),
        # fields, required ones, the schema's lists (kinds, states: a store's own are its values,
        # Schemas::Values, read at run time), each state's category, and its kinds' capabilities
        # (crag Q10: {"rollup" => {"kinds", "under"}})
        # closed: every key declared (the schema's additionalProperties false, spigot Q13) but those
        # its patternProperties take (patterns: OKF's ^x-, its extension keys)
        # definition: its schema (Schemas::Definition); own: the fields of its own table (the index's),
        # the others its parent's (delegated: the record's, a type's)
        Kind = Struct.new(:name, :plural, :key, :fields, :required, :kinds, :states, :categories, :validates,
                          :capabilities, :closed, :patterns, :definition, :own, :lifecycles,
                          keyword_init: true) do
          def field(name) = fields[name.to_s]
          # a key the schema takes by a pattern (x-okf-source), kept and never a field
          def pattern_key?(key) = Array(patterns).any? { key.to_s.match?(it) }
          def category(state) = categories[state.to_s]

          # The kinds of the type with a capability (rollup: epic), and that capability's fields
          def capable_kinds(capability) = Array(capabilities.dig(capability.to_s, "kinds")).map(&:to_s)
          def capability_fields(capability, key) = Array(capabilities.dig(capability.to_s, key.to_s)).map(&:to_s)
          def capable?(capability, record_kind) = capable_kinds(capability).include?(record_kind.to_s)

          # The first state of a category (done: what a derived done shows)
          def first_state(category) = states.find { categories[it] == category.to_s }
          def associations = fields.values.filter_map(&:association)
          def key_order = fields.keys
          def discriminator = fields["type"]&.const
          def address = definition&.address
          def type = definition&.type
          def delegated = fields.keys - Array(own)
          # its one kind, when it has one (a report's: report), what a new record of it is
          def only_kind = kinds.size == 1 ? kinds.first : nil
          # A kind's lifecycle (anfs/document's lifecycles: {field, values}), nil none
          def lifecycle(kind) = Hash(lifecycles)[kind.to_s]
        end

        attr_reader :kinds, :definitions, :digest, :values

        # shows: dsm schema show's answers (each a Hash, or a Schemas::Definition: its list row
        # beside it), in dependency order, the record's first; values: the store's (Schemas::Values
        # by type), what type gives
        def initialize(*shows, values: {})
          @definitions = shows.flatten.compact.map { it.is_a?(Schemas::Definition) ? it : Schemas::Definition.new(it) }
          record = @definitions.find(&:record?)
          @definitions.each { it.record_fields = record&.properties&.keys || [] }
          @values = values
          @digest = Digest::SHA256.hexdigest(@definitions.map(&:key).join("\n"))[0, 16]
          @by_address = @definitions.to_h { [it.address, it] }
          # the item type's first (a page's workflow reads its fields: kinds.values.first), then
          # dependency order
          classes = @definitions.select(&:class?).partition { it.type_schema? && it.type == "item" }.flatten
          @kinds = classes.to_h { [it.name, build_kind(it)] }
        end

        def kind(name) = @kinds.fetch(name.to_s)
        def addresses = @definitions.map(&:address)
        def definition(address) = @by_address[address.to_s]

        # The item type as the store applies it (its states, categories, fields: what a page's
        # workflow and Store's rules read); the schema's own when no store's values are read
        def type
          item = @values["item"]
          return item.to_h if item

          @by_address["anfs/item"]&.show || {}
        end

        # The schemas' addresses, and the set's digest
        def label = "#{addresses.join(", ")} (#{digest})"

        # Every association whose target is kind and that names an inverse: the inverses on it
        def inverses_of(kind_name)
          @kinds.values.flat_map(&:associations).select { |a| a.kind == kind_name.to_s && a.inverse_of }
        end

        private

        # A schema's class's kind: its fields (its properties, $refs resolved in its own $defs), its
        # required, its kinds, its states (the schema's: a store's are its values, at run time)
        def build_kind(definition)
          name = definition.name
          doc = definition.schema
          fields = fields_of(definition)
          Kind.new(name: name, plural: name.tr("-", "_").pluralize, key: "id", fields: fields,
                   required: Array(definition.show["required"] || doc["required"]) & fields.keys,
                   kinds: definition.kinds, validates: {}, capabilities: capabilities_of(definition.show),
                   definition: definition, own: definition.own_fields, lifecycles: definition.lifecycles,
                   **states_of(definition), **openness(doc))
        end

        # Its fields: its properties of its kinds, their $refs resolved in its own $defs, its
        # inverses named after it
        def fields_of(definition)
          @defs = definition.schema.fetch("$defs", {})
          props = definition.properties.select { |_, prop| on_its_kinds?(definition, prop) }
          fields = props.to_h { |field, prop| [field, build_field(definition.name, field, prop)] }
          inverses_for_kind(definition, definition.name, fields)
          fields
        end

        # The schema's states and each one's category (a store's own are its values)
        def states_of(definition)
          states = Array(definition.show["states"]).map do |s|
            s.is_a?(Hash) ? s.transform_keys(&:to_s) : { "name" => s }
          end
          { states: states.filter_map { it["name"] },
            categories: states.to_h { [it["name"].to_s, it["category"]] }.compact }
        end

        # Whether a field is one of the schema's: of every kind (no x-anfs-kinds), or of one of its
        # kinds (a schema built on a type has its type's fields of its own kinds alone)
        def on_its_kinds?(definition, prop)
          on = prop["x-anfs-kinds"]
          return true unless on.is_a?(Array) && !definition.type_schema? && !definition.record?

          on.map(&:to_s).intersect?(definition.kinds)
        end

        # A schema built on a type names its inverses after itself: an association its type's
        # inverse names after the type (item.documents: a document's item_ids) is its own on it
        # (item.reports: a report's item_ids; unit.adrs: an adr's unit_id)
        def inverses_for_kind(definition, name, fields)
          return if definition.record? || definition.type_schema?

          type_plural = definition.type.to_s.pluralize
          plural = name.tr("-", "_").pluralize
          fields.each_value do |f|
            a = f.association
            a.inverse_of = plural if a && a.inverse_of == type_plural
          end
        end

        # Whether the schema takes only its declared keys, and the patterns of the keys it takes beside
        def openness(doc)
          { closed: doc["additionalProperties"] == false,
            patterns: (doc["patternProperties"] || {}).keys.map { Regexp.new(it) } }
        end

        def build_field(owner, name, prop)
          decl = prop["x-anfs-association"]
          prop = resolve(prop)
          items = prop["items"] ? deep_resolve(prop["items"]) : nil
          const = const_of(name, prop)
          Field.new(name: name, type: prop["type"] || ("string" if const), item_type: items&.dig("type"),
                    enum: prop["enum"], const: const, pattern: anchored(prop["pattern"]),
                    format: prop["format"], minimum: prop["minimum"], maximum: prop["maximum"],
                    min_length: prop["minLength"], max_length: prop["maxLength"], items: items,
                    one_of: prop["oneOf"]&.map { deep_resolve(it) },
                    association: decl && association(owner, name, prop, decl),
                    kinds: prop["x-anfs-kinds"]&.map(&:to_s), inherit: decl_inherit(prop))
        end

        # The type's capabilities (crag Q10), string keys: {"rollup" => {"kinds" => [...], "under" => [...]}}
        def capabilities_of(type)
          (type["capabilities"] || {}).to_h.to_h { |k, v| [k.to_s, v.to_h.transform_keys(&:to_s)] }
        end

        # x-anfs-inherit: the field it inherits through (a field name), nil none
        def decl_inherit(prop)
          v = prop["x-anfs-inherit"]
          v.is_a?(String) && !v.empty? ? v : nil
        end

        # A const, or the type's one value (type: enum [item])
        def const_of(name, prop)
          return prop["const"] if prop.key?("const")

          prop["enum"].first if name == "type" && prop["enum"]&.size == 1
        end

        def association(owner, field, prop, decl)
          unknown = decl.keys - KEYS
          if unknown.any?
            raise ArgumentError,
                  "#{owner}.#{field}: x-anfs-association takes #{KEYS.join(", ")}, not #{unknown.join(", ")}"
          end
          return nil if decl["polymorphic"]

          class_name, kind = target_of(decl)
          Association.new(field: field, owner: owner, class_name: class_name,
                          many: prop["type"] == "array", external: decl.fetch("external", false),
                          declared_name: decl["name"], inverse_of: decl["inverse_of"],
                          target_kind: kind, same_kind: decl.fetch("same_kind", false))
        end

        # An association's class and kind: one to a type's kind that a class of its own has
        # (class_name: document, kind: report) is to that class, no kind to check; else to the
        # class so named, its kind checked (epic_id's epic)
        def target_of(decl)
          class_name = decl.fetch("class_name").to_s
          kind = decl["kind"]&.to_s
          own = kind && @definitions.find { it.class? && !it.type_schema? && it.kinds.include?(kind) }
          own ? [own.name, nil] : [class_name, kind]
        end

        # JSON Schema's ^ and $ as Ruby's whole-string anchors
        def anchored(pattern)
          pattern && Regexp.new(pattern.sub(/\A\^/, "\\A").sub(/\$\z/, "\\z"))
        end

        # Every $ref inside resolved, its patterns compiled: what the type check walks
        def deep_resolve(schema)
          schema = resolve(schema)
          out = schema.to_h do |k, v|
            case k
            when "anyOf", "oneOf" then [k, v.map { deep_resolve(it) }]
            when "properties" then [k, v.transform_values { deep_resolve(it) }]
            when "items" then [k, deep_resolve(v)]
            else [k, v]
            end
          end
          out["pattern"] = anchored(out["pattern"]) if out["pattern"].is_a?(String)
          out
        end

        # A local $ref ("#/$defs/x") merged under the property's own keys
        def resolve(prop)
          ref = prop["$ref"]
          return prop unless ref

          resolve(@defs.fetch(ref.delete_prefix("#/$defs/"))).merge(prop.except("$ref"))
        end
      end
    end
  end
end
