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

          # Named after its kind (Item), wherever its constant is: GlobalID's model name and the dump's
          def name = kind ? kind.name.camelize : super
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

          # The same in another store: Item.in(store) (a Store, its id, wsm repository id or label)
          def in(store) = relation_class.new(self, registry.store_id!(store))

          %i[where order limit preload strict_loading find find_by first count to_a each pluck exists? ids
             to_cli to_cli_all].each do |m|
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

        def [](name)
          name = name.to_s
          read_stored! if unread?(name)
          @attributes.fetch_value(name)
        end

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

          # a field not read is not changed: nothing to validate, and no call; but one the store's
          # model validates (its quire.yml's validates: presence of a field never read) is read
          return nil if unread?(name) && !self.class.kind.validates.key?(name)

          # a field that inherits (x-quire-inherit), none of its own: the value it inherits (a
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

        # What the tool derives, by the row's keys (blocked, blocks, depth, progress, url, version,
        # path, store: its label): read only, never written
        def derived = (@row&.attrs || {}).except(*self.class.field_names)

        # The version it was read at (the row's): what a write checks (if:)
        def version = derived["version"]

        # gid://<store_id>/<Kind>/<id>: the store's id is the app
        def to_global_id(options = {}) = super({ app: @store_id }.merge(options))
        alias to_gid to_global_id

        # Whether a field of the schema was not read with the record (its view lacks it): reading
        # it reads the record's front matter, one call
        def unread?(name)
          return false if @new_record || @stored_read || !self.class.reader.stored_only.include?(name)

          !@row.attrs.key?(name) && !attribute_changed?(name)
        end

        # The fields the view lacks, from the record's front matter (one call; a preload's for many)
        def read_stored!
          stored!(self.class.reader.front_matter(@store_id, [key])[key] || {})
        end

        # The front matter read for it: the fields not read yet and not changed, merged; the keys
        # the schema does not declare are extras
        def stored!(fields)
          @stored_read = true
          @extras = fields.except(*self.class.field_names)
          (fields.keys & self.class.field_names).each do |name|
            next if changed.include?(name) || @row.attrs.key?(name)

            @attributes.write_from_database(name, fields[name])
            clear_attribute_changes([name])
          end
          self
        end

        def stored_read? = @stored_read == true

        # The front matter keys it has that the schema does not declare (once its front matter is read)
        def extras = @extras || {}

        def to_h = self.class.field_names.to_h { [it, self[it]] }.compact

        def inspect = "#<#{self.class.name} #{key} #{@attributes.fetch_value("title")}>"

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
            @stored_read = false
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
