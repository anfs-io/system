# frozen_string_literal: true

require "digest"
require "json"
require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    module Quire
      # A store's item type (wim.item_type.show: Quire's type as the store applies it, hearth Q1 d)
      # read into the parts the models are built from: its fields (the JSON Schema's properties:
      # types, enums, required, patterns, lengths, ranges, formats), its kinds and workflow states,
      # and its associations (x-quire-association, Rails' keys: seaside's Decided lines). Only what
      # the models need.
      class Schema
        # x-quire-association's keys. polymorphic (refs: local ids and pairs of any kind) is read
        # and builds no association yet: a polymorphic association is a case of its own
        KEYS = %w[class_name inverse_of name external polymorphic].freeze

        # A field's x-quire-association. class_name the target kind, inverse_of the inverse's name
        # on it, name the association's only when it is not the field's Rails name (unit_id gives
        # unit), external a field of {store_id, record_id} entries into other stores. The macro is
        # never declared: it is the field's shape
        Association = Struct.new(:field, :owner, :class_name, :many, :external, :declared_name, :inverse_of,
                                 keyword_init: true) do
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

          # one id: belongs_to; a list of ids: has many by ids
          def macro = many ? :has_many_by_ids : :belongs_to
        end

        Field = Struct.new(:name, :type, :item_type, :enum, :const, :pattern, :format, :minimum, :maximum,
                           :min_length, :max_length, :items, :one_of, :association, keyword_init: true) do
          def many? = type == "array"
          def date? = format == "date"
          def instant? = format == "date-time"
        end

        # A kind of record the schema describes: its name (item), plural (items), key (id),
        # fields, required ones, and the type's lists (kinds, states)
        Kind = Struct.new(:name, :plural, :key, :fields, :required, :kinds, :states, keyword_init: true) do
          def field(name) = fields[name.to_s]
          def associations = fields.values.filter_map(&:association)
          def key_order = fields.keys
          def discriminator = fields["type"]&.const
        end

        attr_reader :kinds, :digest, :type, :doc

        # type: wim.item_type.show's result (a Hash: name, kinds, states, schema, ...)
        def initialize(type)
          @type = type.to_h.transform_keys(&:to_s)
          doc = @type.fetch("schema")
          doc = JSON.parse(doc) if doc.is_a?(String)
          @doc = doc
          @digest = Digest::SHA256.hexdigest(JSON.generate(@type))[0, 16]
          @defs = doc.fetch("$defs", {})
          kind = build_kind
          @kinds = { kind.name => kind }
        end

        def kind(name) = @kinds.fetch(name.to_s)

        # The schema's version and name, as the dump says them
        def label = "#{@type["name"]} #{@type["version"]} (#{@doc["$id"]})"

        # Every association whose target is kind and that names an inverse: the inverses on it
        def inverses_of(kind_name)
          @kinds.values.flat_map(&:associations).select { |a| a.kind == kind_name.to_s && a.inverse_of }
        end

        # The kinds the associations name that the schema does not describe (unit): the
        # generated models of the tool (Q6 a)
        def other_kinds = @kinds.values.flat_map(&:associations).map(&:kind).uniq - @kinds.keys

        private

        def build_kind
          name = @type.fetch("name")
          fields = @doc.fetch("properties").to_h { |field, prop| [field, build_field(name, field, prop)] }
          Kind.new(name: name, plural: name.pluralize, key: "id", fields: fields,
                   required: @doc.fetch("required", []), kinds: Array(@type["kinds"]),
                   states: Array(@type["states"]).map { it.is_a?(Hash) ? it["name"] || it[:name] : it }.compact)
        end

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
                    association: decl && association(owner, name, prop, decl))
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

          Association.new(field: field, owner: owner, class_name: decl.fetch("class_name"),
                          many: prop["type"] == "array", external: decl.fetch("external", false),
                          declared_name: decl["name"], inverse_of: decl["inverse_of"])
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
