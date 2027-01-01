# frozen_string_literal: true

require "digest"
require "json"
require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    module Quire
      # A store's document types (its item type, wim.type.show: Quire's type as the store applies
      # it, hearth Q1 d; its document type, wim.type.show document: Quire 3's, cove, anfs-cfjg3)
      # read into the parts the models are built from: a kind each (a document type's: each of its
      # kinds the models read, unit and report, its fields those the kind has, its states its
      # lifecycle's), its fields (the JSON Schema's
      # properties: types, enums, required, patterns, lengths, ranges, formats), its kinds and
      # workflow states, and its associations (x-quire-association, Rails' keys: seaside's Decided
      # lines), across the types (an item's reports are the inverse of a report's item_ids). Only
      # what the models need.
      class Schema
        # x-quire-association's keys. polymorphic (refs: local ids and pairs of any kind) is read
        # and builds no association yet: a polymorphic association is a case of its own. kind and
        # same_kind are Quire's for a type's kinds (STI's role): the target is of that kind
        # (epic_id's epic), or of the record's own (parent_id), its chain never back to it
        KEYS = %w[class_name inverse_of name external polymorphic kind same_kind].freeze

        # A store's validates rules (QUIRE.md, "A store's model")
        RULES = %w[presence inclusion format length if unless].freeze

        # A field's x-quire-association. class_name the target kind, inverse_of the inverse's name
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

        # kinds: x-quire-kinds, the kinds of the type that have the field (nil: every kind); inherit:
        # x-quire-inherit, the field through which a record with no value of its own takes the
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
        # fields, required ones, the type's lists (kinds, states), each state's category, and the
        # store's model over it (validates: its quire.yml's item.validates, as the tool applies
        # it: {field => {presence, inclusion, format, length, if, unless}}; crag Q15), and its kinds'
        # capabilities (the type's capabilities, crag Q10: {"rollup" => {"kinds", "under"}})
        # closed: every key declared (the schema's additionalProperties false, spigot Q13) but those
        # its patternProperties take (patterns: OKF's ^x-, its extension keys)
        Kind = Struct.new(:name, :plural, :key, :fields, :required, :kinds, :states, :categories, :validates,
                          :capabilities, :closed, :patterns, keyword_init: true) do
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
        end

        attr_reader :kinds, :digest, :type, :doc

        # type: wim.type.show's result (a Hash: name, kinds, states, schema, ...); more: the
        # store's other types, read as they are (wim.type.show document's),
        # each a kind of its own, but a document type (its kinds each a lifecycle of its own, no
        # workflow: lifecycles), whose kinds the models read (parts) are each a kind
        def initialize(type, *more, parts: [])
          types = [type, *more].compact.map { it.to_h.transform_keys(&:to_s) }
          @type = types.first
          @doc = doc_of(@type)
          @digest = Digest::SHA256.hexdigest(JSON.generate(types.size == 1 ? @type : types))[0, 16]
          # the document types, whose kinds are the models' (an association to one names its kind)
          @split = types.select { document_type?(it) }.map { it["name"].to_s }
          @kinds = types.flat_map { |t| kinds_of(t, parts.map(&:to_s)) }.to_h { [it.name, it] }
        end

        def kind(name) = @kinds.fetch(name.to_s)

        # The schema's version and name, as the dump says them
        def label = "#{@type["name"]} #{@type["version"]} (#{@doc["$id"]})"

        # Every association whose target is kind and that names an inverse: the inverses on it
        def inverses_of(kind_name)
          @kinds.values.flat_map(&:associations).select { |a| a.kind == kind_name.to_s && a.inverse_of }
        end

        private

        def doc_of(type)
          doc = type.fetch("schema")
          doc.is_a?(String) ? JSON.parse(doc) : doc
        end

        # A type whose kinds each have a lifecycle of their own (Quire 3's document)
        def document_type?(type) = type["lifecycles"].is_a?(Hash) && type["lifecycles"].any?

        # A type's kinds: the type itself, or a document type's kinds the models read
        def kinds_of(type, parts)
          return [build_kind(type)] unless document_type?(type)

          (Array(type["kinds"]).map(&:to_s) & parts).map { inverses_for_kind(build_part(type, it), type) }
        end

        # A type's kind, its $refs resolved in its own $defs
        def build_kind(type)
          name = type.fetch("name")
          doc = doc_of(type)
          @defs = doc.fetch("$defs", {})
          fields = doc.fetch("properties").to_h { |field, prop| [field, build_field(name, field, prop)] }
          states = Array(type["states"]).map { it.is_a?(Hash) ? it.transform_keys(&:to_s) : { "name" => it } }
          Kind.new(name: name, plural: name.pluralize, key: "id", fields: fields,
                   required: doc.fetch("required", []), kinds: Array(type["kinds"]),
                   states: states.filter_map { it["name"] },
                   categories: states.to_h { [it["name"].to_s, it["category"]] }.compact,
                   validates: validates_of(name, fields, type["validates"]), capabilities: capabilities_of(type),
                   **openness(doc))
        end

        # Whether the schema takes only its declared keys, and the patterns of the keys it takes beside
        def openness(doc)
          { closed: doc["additionalProperties"] == false,
            patterns: (doc["patternProperties"] || {}).keys.map { Regexp.new(it) } }
        end

        # A document type's kind (unit, report) as a kind of its own: the fields it has
        # (x-quire-kinds), those it requires (the schema's required, x-quire-required naming it),
        # its states its lifecycle's (lifecycles: {field, values}; no categories: no workflow), the
        # capabilities it has. An inverse named for the type's records (documents: item_ids') is,
        # from a kind, that kind's records (an item's reports), as STI's subclass declares its own
        def build_part(type, name)
          doc = doc_of(type)
          @defs = doc.fetch("$defs", {})
          props = doc.fetch("properties").select { |_, prop| names?(prop["x-quire-kinds"] || [name], name) }
          fields = props.to_h { |field, prop| [field, build_field(name, field, prop)] }
          Kind.new(name: name, plural: name.pluralize, key: "id", fields: fields,
                   required: part_required(doc, props, name) & fields.keys, kinds: [name],
                   states: Array(type.dig("lifecycles", name, "values")).map(&:to_s), categories: {},
                   validates: validates_of(name, fields, (type["validates"] || {}).slice(*fields.keys)),
                   capabilities: capabilities_of(type).select { |_, c| names?(c["kinds"], name) }, **openness(doc))
        end

        # An inverse named for the type's records (documents) is, from one of its kinds, that kind's
        # (reports)
        def inverses_for_kind(kind, type)
          type_plural = type.fetch("name").to_s.pluralize
          kind.associations.each { it.inverse_of = kind.plural if it.inverse_of == type_plural }
          kind
        end

        # A kind's required fields: the type's, and those whose x-quire-required names it
        def part_required(doc, props, name)
          doc.fetch("required", []) | props.filter_map { |f, p| f if names?(p["x-quire-required"], name) }
        end

        # Whether a list of kinds (x-quire-kinds, x-quire-required, a capability's kinds) names one
        def names?(list, kind) = Array(list).map(&:to_s).include?(kind)

        def build_field(owner, name, prop)
          decl = prop["x-quire-association"]
          prop = resolve(prop)
          items = prop["items"] ? deep_resolve(prop["items"]) : nil
          const = const_of(name, prop)
          Field.new(name: name, type: prop["type"] || ("string" if const), item_type: items&.dig("type"),
                    enum: prop["enum"], const: const, pattern: anchored(prop["pattern"]),
                    format: prop["format"], minimum: prop["minimum"], maximum: prop["maximum"],
                    min_length: prop["minLength"], max_length: prop["maxLength"], items: items,
                    one_of: prop["oneOf"]&.map { deep_resolve(it) },
                    association: decl && association(owner, name, prop, decl),
                    kinds: prop["x-quire-kinds"]&.map(&:to_s), inherit: decl_inherit(prop))
        end

        # The store's validates (its quire.yml's, the tool's type gives it checked): each a field of
        # the schema's, its rules Quire's (QUIRE.md, "A store's model", RULES); another is the tool's bug
        def validates_of(owner, fields, decl)
          (decl || {}).to_h do |name, rule|
            rule = rule.to_h.transform_keys(&:to_s)
            raise ArgumentError, "#{owner}.validates: #{name} is no field of its schema" unless fields.key?(name.to_s)

            unknown = rule.keys - RULES
            raise ArgumentError, "#{owner}.validates.#{name}: #{unknown.join(", ")}: not a rule" if unknown.any?

            [name.to_s, rule]
          end
        end

        # The type's capabilities (crag Q10), string keys: {"rollup" => {"kinds" => [...], "under" => [...]}}
        def capabilities_of(type)
          (type["capabilities"] || {}).to_h.to_h { |k, v| [k.to_s, v.to_h.transform_keys(&:to_s)] }
        end

        # x-quire-inherit: the field it inherits through (a field name), nil none
        def decl_inherit(prop)
          v = prop["x-quire-inherit"]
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
                  "#{owner}.#{field}: x-quire-association takes #{KEYS.join(", ")}, not #{unknown.join(", ")}"
          end
          return nil if decl["polymorphic"]

          class_name, kind = target_of(decl)
          Association.new(field: field, owner: owner, class_name: class_name,
                          many: prop["type"] == "array", external: decl.fetch("external", false),
                          declared_name: decl["name"], inverse_of: decl["inverse_of"],
                          target_kind: kind, same_kind: decl.fetch("same_kind", false))
        end

        # An association's class and kind: one to a document type's kind (class_name: document,
        # kind: unit) is to that kind's model, no kind to check
        def target_of(decl)
          class_name = decl.fetch("class_name")
          kind = decl["kind"]
          kind && @split.include?(class_name) ? [kind, nil] : [class_name, kind]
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
