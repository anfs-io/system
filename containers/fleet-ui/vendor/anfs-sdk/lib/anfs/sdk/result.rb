# frozen_string_literal: true

module Anfs
  module SDK
    # What a method returns when its result is declared (rpc.discover's `result` schema: a list's
    # columns, a detail's keys): a frozen Data with those fields, keyword-built, `to_h`. The
    # generated tools define one per method (Tools::Wim::Item::ShowResult); a list is an Array of them.
    #
    # A field the result lacks is nil (an array: []); a field the schema does not name is left out,
    # so a result with a new field is read as before (the compatibility policy: a new field in a
    # result is compatible). A nested object, or a list of them, is a Result too
    # (ShowResult::Backlinks); any other value is as the JSON had it, frozen.
    #
    #   item = anfs.wim.item.show(ref: "anfs-x")   # => #<data Anfs::SDK::Tools::Wim::Item::ShowResult id="anfs-x", ...>
    #   item.title; item.to_h; item.with(title: "Other")
    #   anfs.wim.item.list.map(&:id)
    #
    # A method that declares no result (`result` open in the schema) returns what the JSON had: a
    # Hash, an Array or a String.
    module Result
      # A nested object's fields, and a list of such objects' (Result.one, Result.many)
      One = Data.define(:fields)
      Many = Data.define(:fields)

      # A wire key that names a method every Ruby object has (class) is its field with a trailing _
      # (class_), as a method's name is (the generator's RESERVED); members and clone are fields as
      # they are (the generator's SHADOWS)
      OBJECT_METHODS = (Object.instance_methods | Data.instance_methods).to_set(&:to_s).freeze

      # The wire key of a field: class for class_, else the field's own name
      def self.wire_key(name)
        key = name.to_s
        base = key.delete_suffix("_")
        base != key && OBJECT_METHODS.include?(base) ? base : key
      end

      def self.one(**fields) = One.new(fields:)
      def self.many(**fields) = Many.new(fields:)

      # A result class with these fields: each field's spec is nil (the value as it is), :array
      # (as it is; [] when the result has none), Result.one(...) or Result.many(...)
      def self.define(**fields)
        specs = fields.transform_values { it.is_a?(One) || it.is_a?(Many) ? nested(it) : it }
        klass = Data.define(*fields.keys)
        klass.extend(Of)
        klass.include(Instance)
        klass.instance_variable_set(:@specs, specs.freeze)
        specs.each { |name, spec| klass.const_set(constant(name, spec.last), spec.first) if spec.is_a?(Array) }
        klass
      end

      # [class, :one|:many] of a nested definition
      def self.nested(spec) = [define(**spec.fields), spec.is_a?(One) ? :one : :many].freeze

      def self.constant(name, shape)
        base = name.to_s.split("_").map(&:capitalize).join
        shape == :many ? "#{base}Item" : base
      end

      # A value as plain JSON-shaped Ruby (symbol keys): a result's to_h, down through the nested
      def self.plain(value)
        case value
        when Instance then value.to_h
        when Array then value.map { plain(it) }
        when Hash then value.transform_values { plain(it) }
        else value
        end
      end

      # A copy of a JSON value, frozen all through
      def self.frozen(value)
        case value
        when Hash then value.to_h { |key, item| [key.is_a?(String) ? key.dup.freeze : key, frozen(item)] }.freeze
        when Array then value.map { frozen(it) }.freeze
        when String then value.dup.freeze
        else value
        end
      end

      # The class methods of a result class
      module Of
        # The fields' specs (name => nil, :array, or [class, :one|:many]): to define a class with the
        # same fields and more (Result.define(**Wim::Item::ListResult.specs, mine: nil))
        attr_reader :specs

        # A list of several kinds' rows (the schema's x-anfs-kinds): each kind's keys, by kind
        # ({"item" => [...], "unit" => [...]}); nil for a list of one kind's
        attr_accessor :kinds

        # A result from the wire: a Hash (string or symbol keys) as this class; anything else
        # (nil, a text result) as it is
        def from(value)
          return value if value.is_a?(self)
          return value unless value.is_a?(Hash)

          new(**@specs.to_h { |name, spec| [name, field(spec, fetch(value, name))] })
        end

        # A result that is a list: each row as this class
        def many(value) = value.is_a?(Array) ? value.map { from(it) }.freeze : value

        # What a Hash holds for a field, by its wire key (class for class_), its own name or its
        # symbol (a Hash from to_h)
        def fetch(hash, name) = hash.fetch(Result.wire_key(name)) { hash.fetch(name.to_s) { hash[name] } }

        private

        def field(spec, value)
          return Result.frozen(value.nil? ? [] : value) if spec == :array
          return Result.frozen(value) unless spec.is_a?(Array)

          klass, shape = spec
          return klass.from(value) unless shape == :many

          value.nil? ? [] : klass.many(value)
        end
      end

      # The instance methods of a result
      module Instance
        # Its fields by name, as symbols; a nested result as a Hash too
        def to_h
          self.class.members.to_h { [it, Result.plain(public_send(it))] }
        end
      end
    end
  end
end
