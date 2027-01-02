# frozen_string_literal: true

require "active_support/core_ext/string/inflections"

module Anfs
  module Model
    module Quire
      # Builds the classes of a store's schemas, by metaprogramming (seaside Q2, beret Q6: built at
      # load, no generated model files): a class per schema that is one (the record, a type, a
      # schema with fields of its own: Decided 25), named <Source>::<Schema> (Anfs::Item,
      # Cnfs::Proposal), its attributes (the keys' names: unit_id, blocked_by_ids), validations (the
      # schema's; the store's values at run time: its states, moves, validates, read from the
      # record's store), associations (unit, blocked_by, blocks, external_blocked_by) and its
      # delegated type (a Record's recordable, a Document's documentable, a delegate's parent), for
      # the Catalog, which keeps each by its schema's hash.
      class Builder
        LOCK = Mutex.new
        @loaded = {}

        def initialize(catalog, schema)
          @catalog = catalog
          @schema = schema
        end

        # The classes of the schemas at addresses (the others of the set built already), by address
        def build(addresses)
          by_address = @schema.kinds.values.to_h { [it.address, it] }
          fresh = addresses.filter_map { by_address[it] }.to_h do |kind|
            klass = new_class(kind)
            klass.define_relation_class! # Item::Relation
            define_attributes(klass, kind)
            define_validations(klass, kind)
            define_derived(klass)
            [kind.name, klass]
          end
          classes = classes_of_set(fresh)
          fresh.each_value { define_associations(it, classes) }
          fresh.transform_keys { classes.fetch(it).kind.address }
        end

        class << self
          # Its constant, <Source>::<Schema> (Anfs::Report): the module made when there is none
          # (Cnfs); a constant another holds (not a schema's class) left as it is, the class its
          # registry's model(address) alone
          def name!(klass)
            d = klass.kind.definition
            mod = Object.const_defined?(d.module_name, false) ? Object.const_get(d.module_name, false) : nil
            mod ||= Object.const_set(d.module_name, Module.new)
            name = Schemas.class_name(d.name)
            if mod.const_defined?(name, false)
              held = mod.const_get(name, false)
              return unless held.is_a?(Class) && held < Base && held.kind

              mod.send(:remove_const, name)
            end
            mod.const_set(name, klass)
          end

          # The associations across the catalog's classes: an inverse a class's association names on
          # another built since (an item's reports, once Report is), added once
          def link!(catalog, classes)
            delegates!(classes)
            classes.each do |owner|
              owner.kind.associations.each { link_inverse!(catalog, owner, it) if it.inverse_of }
            end
          end

          # An association's inverse on its target: added when there is none, or when the one
          # there is of a class built again since
          def link_inverse!(catalog, owner, association)
            target = catalog_model(catalog, association.kind) or return
            name = association.inverse_of.to_s
            held = target.reflections[name]
            if held && (held.owner_field? || held.klass == owner || held.klass.kind.address != owner.kind.address)
              return
            end

            target.reflections[name] = Reflection.new(name: name, macro: :has_many, association:, owner: target,
                                                      target: owner, inverse: true)
            return if target.method_defined?(name) && !target.derived_names.include?(name)

            target.define_method(name) { association(name) }
          end

          # Each delegate's name on its parent (record.item?, record.item; document.report?,
          # document.report): the parent's role names it
          def delegates!(classes)
            classes.each do |parent|
              next unless parent.respond_to?(:delegated_role)

              role = parent.delegated_role
              classes.each do |child|
                next unless delegate_of?(parent, child)

                name = child.kind.name.tr("-", "_")
                next if parent.method_defined?(:"#{name}?")

                address = child.kind.address
                parent.define_method(:"#{name}?") { public_send(:"#{role}_class")&.kind&.address == address }
                next if parent.method_defined?(name)

                parent.define_method(name) do
                  public_send(:"#{name}?") ? public_send(role) : nil
                end
              end
            end
          end

          # A record's delegates are the types; a document's the schemas built on it with a class
          def delegate_of?(parent, child)
            pd = parent.kind.definition
            cd = child.kind.definition
            return cd.type_schema? if pd.record?

            !cd.type_schema? && !cd.record? && cd.type == pd.type
          end

          # A schema's own extensions (beret Q6): ruby/*.rb in its directory, domain methods never
          # storage, each read in its source's module (class Report reopens Anfs::Report), once a class
          def extend!(classes)
            classes.each do |klass|
              dir = klass.kind.definition.dir or next
              mod = Object.const_get(klass.kind.definition.module_name, false)
              Dir.glob(File.join(dir, "ruby", "*.rb")).each do |file|
                next unless first_load?(file, [klass])

                mod.module_eval(File.read(file), file, 1)
              end
            end
          end

          # Whether an extension file is read for the first time for these classes (the classes are
          # shared: a second store's registry reads it not again)
          def first_load?(file, classes)
            key = [file, classes.map(&:object_id).sort]
            LOCK.synchronize { @loaded.key?(key) ? false : (@loaded[key] = true) }
          end

          private

          def catalog_model(catalog, name)
            catalog.model(name)
          rescue ArgumentError
            nil
          end
        end

        private

        # The set's classes by kind name: the fresh ones, and those of its other schemas built already
        def classes_of_set(fresh)
          @schema.kinds.values.to_h do |kind|
            [kind.name, fresh[kind.name] || @catalog.class_at(kind.definition.key) || @catalog.model(kind.address)]
          end
        end

        def new_class(kind)
          Class.new(Base).tap do |klass|
            klass.kind = kind
            klass.registry = @catalog
            klass.reflections = {}
            klass.scopes = {}
            klass.field_names = kind.fields.keys.freeze
            klass.field_aliases = {}
            klass.derived_names = (derived_keys(kind) - kind.fields.keys).freeze
            klass.reader = Reader.new(kind, @catalog)
          end
        end

        # What a class's rows may hold beside its fields: its view's (when the machine has it), dsm's
        # records' and documents' own keys
        def derived_keys(kind)
          view = Gateway::VIEWS[kind.address]
          keys = Gateway::RECORD_KEYS + Gateway::DOC_KEYS
          keys += @catalog.gateway.derived_keys(Gateway::Read.new(view:)) if view && @catalog.views.include?(view)
          keys.uniq
        end

        def define_attributes(klass, kind)
          kind.fields.each_value do |field|
            opts = field.const ? { default: field.const } : {}
            opts = { default: kind.only_kind } if field.name == "kind" && kind.only_kind
            klass.attribute field.name, Types.for(field, model_name: external_model_name(field)), **opts
          end
          # a field named store_id (a report's: the store it names, none when written by hand) is read
          # through []; store_id stays the store the record is read from (what its reads and gid use)
          klass.define_method(:store_id) { @store_id } if kind.field("store_id")
          # where and order take an association's name for its field (unit: for unit_id)
          kind.associations.each { |a| klass.field_aliases[a.name] = a.field unless a.name == a.field }
          define_delegation(klass, kind)
        end

        # An external field's GlobalIDs name their class (gid://<store>/Anfs::Report/<id>)
        def external_model_name(field)
          a = field.association or return nil
          return nil unless a.external?

          target = @schema.kinds[a.kind]
          target ? target.definition.class_name : Schemas.class_name(a.kind)
        end

        # The delegated types (Rails' delegated_type; Decided 25): the record's recordable (its type's
        # class: record.item, record.document?), a type's parent (item.record), a document's
        # documentable (its kind's class, when that kind's schema has fields of its own:
        # document.report) and a delegate's parent (report.document); each from the same row, the
        # same id. delegated: the fields a delegate has of its parent's (report.title)
        def define_delegation(klass, kind)
          klass.define_singleton_method(:delegated_fields) { kind.delegated }
          klass.define_singleton_method(:own_fields) { Array(kind.own) }
          d = kind.definition
          catalog = @catalog
          return define_role(klass, :recordable) { catalog.type_class(self["type"]) } if d.record?

          define_parent(klass, :record) { catalog.record_class }
          if !d.type_schema?
            define_parent(klass, d.type) { catalog.type_class(d.type) }
          elsif d.type == "document"
            define_role(klass, :documentable) { (k = catalog.kind_class(self["kind"])) && k != self.class ? k : nil }
          end
        end

        # A parent's reader (item.record, report.document): its class's record from the same row
        def define_parent(klass, name, &which)
          klass.define_method(name) { which.call&.instantiate(row_or_attrs, store_id) }
        end

        # <role> (the delegate: its class's record from the same row), <role>_class, <role>_name;
        # <name>? and <name> for each delegate class are link!'s, as each is built
        def define_role(klass, role, &)
          klass.define_method(:"#{role}_class", &)
          klass.define_method(:"#{role}_name") { public_send(:"#{role}_class")&.kind&.name }
          klass.define_method(role) { public_send(:"#{role}_class")&.then { it.instantiate(row_or_attrs, store_id) } }
          klass.define_singleton_method(:delegated_role) { role }
        end

        def define_validations(klass, kind)
          kind.required.each do |name|
            klass.validates name, presence: true unless name == "type" || kind.field(name)&.type == "array"
          end
          define_store_validations(klass, kind)
          kind.fields.each_value { field_validations(klass, it) unless it.name == "type" }
          klass.define_method(:schema_types) { SchemaCheck.types(self) }
          klass.define_method(:schema_references) { SchemaCheck.references(self) }
          klass.validate :schema_types, :schema_references
          klass.validate :lifecycle_value if kind.lifecycles.to_h.any?
          klass.validate :rollup_state if kind.capable_kinds("rollup").any?
        end

        # What the record's store declares, read at run time from it (its values): the kinds (a
        # type's: the store's), the workflow's states and moves, its validates
        def define_store_validations(klass, kind)
          if kind.field("kind") && kind.kinds.any?
            klass.validates "kind", inclusion: { in: :store_kinds },
                                    allow_nil: true
          end
          if kind.field("state") && kind.type == "item"
            klass.validates "state", inclusion: { in: :store_states }, allow_nil: true, if: lambda {
              workflow&.states&.any?
            }
            klass.validate :state_move
          end
          klass.validate :store_rules if kind.type && !kind.definition.record?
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

        # A reader for each column the reads derive that no field, association or method of a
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
          inverses = @schema.inverses_of(klass.kind.name).select { classes.key?(it.owner) }
          names = inverses.map(&:inverse_of)
          klass.kind.associations.each do |a|
            # an inverse of the same name is the class's (unit.items: the items whose unit_id is
            # it); the field of its other kinds (a feature's item_ids) stays an attribute
            next if names.include?(a.name) && !a.external?

            add(klass, Reflection.new(name: a.name, macro: a.macro, association: a, owner: klass,
                                      target: target(classes, a.kind)))
            define_writer(klass, a) unless a.external?
          end
          inverses.each do |a|
            add(klass, Reflection.new(name: a.inverse_of, macro: :has_many, association: a, owner: klass,
                                      target: classes.fetch(a.owner), inverse: true))
          end
        end

        # The built class of a kind an association names (unit_id: the class of anfs/unit, whose
        # kind unit is): the set's, else the catalog's when it is used (a store without it reads
        # through another's)
        def target(classes, kind)
          classes.fetch(kind) do
            catalog = @catalog
            lambda do
              catalog.model(kind)
            rescue ArgumentError
              raise ArgumentError, "an association names #{kind}, which none of the stores' schemas builds"
            end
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

      # The store's validates (store.yml's schemas: <type>: validates:, crag Q15, beret Q13), read at
      # run time from the record's store (its Schemas::Values), Rails' errors on the field:
      # presence, inclusion, format and length, each on the kinds that have the field
      # (x-anfs-kinds) and while if: or unless: holds (the state's category). A list's entries are
      # checked each, as the tool checks them
      module StoreValidations
        module_function

        # Every rule of the record's store over its type, on the record
        def check(record)
          values = record.workflow or return
          values.validates.each do |name, rule|
            field = record.class.kind.field(name) or next
            next unless applies?(record, values, field, rule)

            check_rule(record, field, rule)
          end
        end

        # Whether a record is one the rule is for: its kind has the field, its state's category
        def applies?(record, values, field, rule)
          want = rule["if"]
          not_want = rule["unless"]
          category = values.category(record["state"])
          field.on?(record["kind"]) && (want.nil? || category == want) && (not_want.nil? || category != not_want)
        end

        def check_rule(record, field, rule)
          name = field.name
          value = record.read_attribute_for_validation(name) # an inherited value is present
          add(record, name, :blank) if rule["presence"] && value.blank?
          return if value.blank?

          opts = options(field, rule)
          Array(field.many? ? value : [value]).each { entry_errors(record, name, it, opts) }
        end

        def options(field, rule)
          out = {}
          out[:inclusion] = { in: values(field, rule["inclusion"]) } if rule["inclusion"]
          out[:format] = { with: Regexp.new(rule["format"]) } if rule["format"]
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

        # One value against the rules (opts: options'), each error once, as Rails says it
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

        # A field set on a kind that has it not (x-anfs-kinds: an epic has no epic_id)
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
