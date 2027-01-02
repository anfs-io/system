# frozen_string_literal: true

require "active_model"
require "active_support/core_ext/class/attribute"
require "active_support/logger"
require "active_support/notifications"
require "globalid"

module Anfs
  module Model
    module Quire
      # The base of every class built from a store's item type (Registry, Builder): ActiveModel's
      # attributes, dirty tracking and validations, and GlobalID's identification
      # (gid://<store_id>/<Kind>/<id>). Attributes are named as the front matter's keys (unit_id,
      # blocked_by_ids: Rails' names since FORMAT 3); an association takes the plain name (unit,
      # blocked_by). What the tool derives (blocked, depth, progress, version) is the row's, read
      # only (derived).
      class Base
        include ActiveModel::API
        include ActiveModel::Attributes
        include ActiveModel::Dirty
        include GlobalID::Identification
        include StrictLoading
        include Declared

        class << self
          attr_accessor :kind, :registry, :reflections, :field_names, :field_aliases, :scopes, :reader,
                        :derived_names

          # Named after its schema (Anfs::Item, Cnfs::Proposal: <Source>::<Schema>), wherever its
          # constant is: GlobalID's model name and the dump's
          def name = kind ? kind.definition.class_name : super
          def to_s = name
          def inspect = kind ? "#{name}(#{field_names.join(", ")})" : super

          def model_name = kind ? (@model_name ||= ActiveModel::Name.new(self, nil, name)) : super
          def primary_key = kind.key

          # The current store's records (Store.current), as Rails' Model.all is the default
          # connection's; inside a relation's scoping, that relation
          def all
            scope = Thread.current[scope_key]
            scope ? scope.spawn : relation_class.new(self, registry.current_store_id)
          end

          # Rails' scoping: Item.all is the relation inside the block (nested: the innermost)
          def scoping(relation)
            before = Thread.current[scope_key]
            Thread.current[scope_key] = relation
            yield
          ensure
            Thread.current[scope_key] = before
          end

          # The same in another store: Item.in(store) (a Store, its id, wsm repository id or label),
          # as that store's schema builds it (its version's class, when the store's schemas are
          # read and its version is another: one class per schema version)
          def in(store)
            id = registry.store_id!(store)
            klass = registry.class_in(id, kind.address) || self
            klass.relation_class.new(klass, id)
          end

          %i[where none order limit offset preload strict_loading find find_by first take last count to_a each
             pluck pick exists? many? ids to_cli to_cli_all].each do |m|
            define_method(m) { |*args, **kw, &blk| all.public_send(m, *args, **kw, &blk) }
          end

          # Its relations, its scopes methods of them: Item::Relation (Rails' Post::ActiveRecord_Relation)
          attr_reader :relation_class

          def define_relation_class!
            @relation_class = const_set(:Relation, Class.new(Relation).tap { it.model = self })
          end

          # Rails' scope: a class method and a relation method; a body that returns nil gives all
          def scope(name, body)
            raise ArgumentError, "the scope body needs to be callable" unless body.respond_to?(:call)

            name = name.to_sym
            (self.scopes ||= {})[name] = body
            relation_class.define_method(name) { |*args| instance_exec(*args, &body) || self }
            define_singleton_method(name) { |*args| all.public_send(name, *args) }
          end

          # Rails' reflection: every association, or those of one macro (:belongs_to,
          # :has_many_by_ids, :has_many)
          def reflect_on_all_associations(macro = nil)
            all = reflections.values
            macro ? all.select { it.macro == macro.to_sym } : all
          end

          def reflect_on_association(name) = reflections[name.to_s]

          # A record from a row, its attributes cast lazily (ActiveModel's build_from_database)
          def instantiate(row, store_id)
            record = allocate
            values = row.attrs.slice(*field_names)
            record.instance_variable_set(:@attributes, attributes_builder.build_from_database(values))
            record.instance_variable_set(:@row, row)
            record.instance_variable_set(:@store_id, store_id)
            record.instance_variable_set(:@new_record, false)
            record
          end

          def attributes_builder
            @attributes_builder ||= ActiveModel::AttributeSet::Builder.new(attribute_types, _default_attributes)
          end

          private

          def scope_key = @scope_key ||= :"anfs_model_scope_#{object_id}"
        end

        attr_reader :row, :store_id

        # Item.new("title" => ...) or Item.new(title: ...): a record not read (creating one is the
        # tool's create, not this merge's); store: the store it is of (else Store.current)
        def initialize(attributes = nil, store: nil, **more)
          attributes = (attributes || {}).merge(more)
          super()
          @store_id = store ? self.class.registry.store_id!(store) : self.class.registry.current_store_id
          @new_record = true
          @row = nil
          self["type"] = self.class.kind.discriminator if self.class.kind.discriminator
          assign_attributes(attributes)
        end

        # The Store the record is in (a Store holds only its id)
        def store = self.class.registry.store_class.new(@store_id)

        # What its store declares over its type (Schemas::Values: its states, moves, validates),
        # read at run time, once per store (beret Q13); nil for the record, which has no type
        def workflow
          type = self.class.kind.type or return nil
          self.class.registry.values(@store_id)[type]
        end

        # The kinds it may be: a type's, as its store has them (its values); another's, its schema's
        def store_kinds
          own = self.class.kind.kinds
          return own unless self.class.kind.definition.type_schema?

          store = workflow&.kinds
          store.nil? || store.empty? ? own : store
        end

        # The states its store's workflow has (its values)
        def store_states = workflow&.state_names || []

        # Its row, or (a record not read) its attributes as one: what a delegate is built from
        def row_or_attrs = @row || Row.new(to_h)

        # --- the store's values, at run time (Builder#define_validations) ---

        # A state's move the store allows (its moves: draft to ready, ...), none declared any
        def state_move
          return unless persisted? && attribute_changed?("state") && (values = workflow)
          return if values.move?(attribute_was("state"), self["state"])

          allowed = Array(values.moves[attribute_was("state").to_s])
          errors.add(:state, "cannot move from #{attribute_was("state")} to #{self["state"]} in this store " \
                             "(#{allowed.empty? ? "no move from it" : "to #{allowed.join(", ")}"})")
        end

        # A document kind's lifecycle (anfs/document's lifecycles: {field, values}): its value one of them
        def lifecycle_value
          life = self.class.kind.lifecycle(self["kind"]) or return
          field = life["field"].to_s
          value = self[field]
          return if value.nil? || Array(life["values"]).map(&:to_s).include?(value.to_s)

          errors.add(field, :inclusion, value:)
        end

        # The store's validates over its type
        def store_rules = StoreValidations.check(self)

        def [](name) = @attributes.fetch_value(name.to_s)

        def []=(name, value)
          @attributes.write_from_user(name.to_s, value)
        end

        # A value before its type's cast: what the store holds (or what was assigned)
        def raw(name) = @attributes[name.to_s].value_before_type_cast

        # A value as it is written (a GlobalID as its {store_id, record_id})
        def disk_value(name) = @attributes[name.to_s].value_for_database

        # Validators read the field, never the association that took its name
        def read_attribute_for_validation(name)
          name = name.to_s
          return public_send(name) unless self.class.field_names.include?(name)

          # a field that inherits (x-anfs-inherit), none of its own: the value it inherits (a
          # subtask's epic is present)
          return inherited_value(name) if self[name].blank? && self.class.kind.field(name)&.inherit

          self[name]
        end

        def key = self[self.class.kind.key]
        def id = key
        def to_key = key.nil? ? nil : [key]
        def to_param = key&.to_s
        def new_record? = @new_record
        def persisted? = !@new_record

        # What the tool derives, the row's keys the view declares beside the schema's fields
        # (blocked, blocks, depth, progress, url, version, path, store: its label): read only,
        # never written
        def derived = (@row&.attrs || {}).slice(*self.class.derived_names)

        # The front matter's keys the schema does not declare (the row's keys neither a field nor
        # derived)
        def extras = (@row&.attrs || {}).except(*self.class.field_names, *self.class.derived_names)

        # Its extension keys (OKF's x-: the schema's patternProperties), as read: kept by the tool's
        # writes (which change only the fields given), never a field
        def extensions = extras.select { |key, _| self.class.kind.pattern_key?(key) }

        # The keys a closed type (additionalProperties false: spigot Q13) declares not, as read: what
        # the tool's validate fails (wim validate's field rule); a write never sends them, so they
        # never stop one. None for an open type
        def undeclared = self.class.kind.closed ? extras.reject { |key, _| self.class.kind.pattern_key?(key) } : {}

        # The version it was read at (the row's): what a write checks (if:)
        def version = derived["version"]

        # gid://<store_id>/<Kind>/<id>: the store's id is the app
        def to_global_id(options = {}) = super({ app: @store_id }.merge(options))
        alias to_gid to_global_id

        def to_h = self.class.field_names.to_h { [it, self[it]] }.compact

        # Rails' inspect: every field, named, in the class's order (nil shown), a string quoted and
        # cut at 50 characters, a time as the store writes it (ISO 8601), a GlobalID its gid://.
        # A delegated type's own fields (a Record's; record.recordable's are its Item's)
        def inspect
          fields = self.class.field_names.map { |name| "#{name}: #{Base.value_for_inspect(self[name])}" }
          "#<#{self.class.name} #{fields.join(", ")}>"
        end

        # pp (and IRB's echo): the same, one field a line when it does not fit on one (Rails')
        def pretty_print(pp)
          pp.group(1, "#<#{self.class.name}", ">") do
            pp.seplist(self.class.field_names, -> { pp.text "," }) do |name|
              pp.breakable " "
              pp.group(1) do
                pp.text "#{name}:"
                pp.breakable
                pp.text Base.value_for_inspect(self[name])
              end
            end
          end
        end

        def self.value_for_inspect(value)
          case value
          when String then (value.length > 50 ? "#{value[0, 50]}..." : value).inspect
          when Time, DateTime, Date then %("#{value.iso8601}")
          when GlobalID then %("#{value}")
          when Array then "[#{value.map { value_for_inspect(it) }.join(", ")}]"
          else value.inspect
          end
        end

        def ==(other) = other.is_a?(self.class) && other.key == key && other.store_id == @store_id
        alias eql? ==

        def hash = [self.class, key, @store_id].hash

        # --- associations (the builder defines the readers) ---

        def association(name)
          name = name.to_s
          @association_cache ||= {}
          return @association_cache[name] if @association_cache.key?(name)

          @association_cache[name] = self.class.reflections.fetch(name).load(self)
        end

        def association_loaded?(name) = @association_cache&.key?(name.to_s) || false

        def set_association(name, value)
          (@association_cache ||= {})[name.to_s] = value
        end

        def reset_associations = @association_cache = nil

        # --- writes: only the record's own fields, never an association's other end (seaside Q9) ---

        # The changed fields through the tool (wim.item.update, if: the version read), then the
        # record read again. False when invalid (the schema's checks, here, no call) or when the
        # tool refused it (its errors say why); StaleObjectError when it changed since it was read
        def save
          Persistence.refuse_new!(self.class) if new_record?
          Persistence.refuse_generated!(self.class)
          return false unless valid?

          Persistence.write(self)
        end

        def save! = save || raise(RecordInvalid, self)

        # Rails': assign, then save (update(state: "ready"), update("state" => "ready"))
        def update(attributes = {}, **more)
          assign_attributes(attributes.merge(more))
          save
        end

        def update!(attributes = {}, **more)
          assign_attributes(attributes.merge(more))
          save!
        end

        # {field => value} of what changed, each as it is written (a GlobalID as its pair)
        def changes_for_disk = changed.to_h { [it, disk_value(it)] }

        # Called once the write is done: the row read again (the values as the tool wrote them)
        def written!(row)
          if row
            @row = row
            @attributes = self.class.attributes_builder.build_from_database(row.attrs.slice(*self.class.field_names))
            clear_changes_information
          else
            changes_applied
          end
          reset_associations
        end
      end
    end
  end
end
