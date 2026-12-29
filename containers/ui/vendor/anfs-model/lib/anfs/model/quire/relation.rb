# frozen_string_literal: true

module Anfs
  module Model
    module Quire
      # A query over one kind in one store, built lazily, read once on its first use, kept. Each
      # built class has its own subclass, named as Rails' (Item::Relation; its scopes methods of
      # it). A relation an association returned knows its owner: loading it is the lazy load
      # strict_loading watches. What it lacks and its model has (a class method, name) it asks the
      # model under its own scope (Rails' ActiveRecord::Delegation).
      class Relation
        include Enumerable

        class << self
          # The model whose relations these are (Item for Item::Relation)
          attr_accessor :model

          def name = model ? "#{model.name}::Relation" : super
          def to_s = name
          def inspect = name
        end

        attr_reader :klass, :store_id, :conditions, :ordering, :preloads, :strict_loading_value, :in_order

        # Rails has both
        alias model klass

        def limit_value = @limit

        def initialize(klass, store_id, conditions: {}, ordering: [], limit: nil, preloads: [], in_order: nil, # rubocop:disable Metrics/ParameterLists
                       strict_loading: nil, owner: nil, reflection: nil)
          @klass = klass
          @store_id = store_id
          @conditions = conditions
          @ordering = ordering
          @limit = limit
          @preloads = preloads
          @in_order = in_order
          @strict_loading_value = strict_loading
          @owner = owner
          @reflection = reflection
          @records = nil
        end

        # The Store it reads (a Store holds only its id)
        def store = klass.registry.store_class.new(@store_id)

        # where(state: "ready", unit_id: "dsm"), where(id: [...]), where(created_at: t1..t2),
        # where(needs: nil). A key is a field's name or its association's (unit: "dsm", or a
        # record; external_blocked_by: a GlobalID or a record of another store)
        def where(conds = {}) = spawn(conditions: @conditions.merge(normalise(conds)))

        # order(:created_at), order(created_at: :desc, title: :asc)
        def order(*args)
          pairs = args.flat_map { it.is_a?(Hash) ? it.to_a : [[it, :asc]] }
          spawn(ordering: @ordering + pairs.map { |f, d| [field_name(f), d.to_sym] })
        end

        def limit(count) = spawn(limit: count)

        # The one way to load associations for many rows: one call per association (Rails'
        # preload; never includes nor eager_load, which would promise a join: seaside Q3)
        def preload(*names) = spawn(preloads: @preloads + names.map(&:to_s))

        # Rails': the records this loads are strict_loading! (a lazy association read raises, or logs)
        def strict_loading(value = true) = spawn(strict_loading: value) # rubocop:disable Style/OptionalBooleanParameter

        # The association's own relation: loading it is the owner's lazy load
        def owned_by(owner, reflection) = spawn(owner: owner, reflection: reflection)

        # The records in the order of these keys (a has many by ids keeps the list's order)
        def in_order_of_keys(keys) = spawn(in_order: keys)

        def to_a
          @records = load if @records.nil?
          @records
        end
        alias records to_a
        alias load_target to_a
        alias to_ary to_a

        def each(&) = to_a.each(&)
        def size = @records ? @records.size : count
        alias length size
        def empty? = size.zero?
        def exists? = !empty?
        def first = @records || @owner ? to_a.first : limit(1).to_a.first
        def loaded? = !@records.nil?
        def inspect = "#<#{self.class.name} #{to_a.map(&:key).inspect}>"

        # Rails' scoping: inside the block the model's queries start from this relation
        def scoping(&) = klass.scoping(self, &)

        # Rails' to_sql for the toolkit API: the command line the gateway's read of this relation
        # is, ready to paste (dsm record list --store <id> --view wim --where ... --json); what is
        # matched after the call (a range, a nil, a pair), the order and the limit named in a
        # trailing comment. Reads nothing
        def to_cli = CommandLine.line(self)

        # to_cli's line, then one for each preload's call, as an Array; reads the first line's
        # rows (one call) for the ids the others name, unless it is loaded
        def to_cli_all = CommandLine.lines(self)

        def count
          return @records.size if @records

          rows.size
        end

        # The values of fields, no record built
        def pluck(*fields)
          names = fields.map { field_name(it) }
          rows.map { |r| names.size == 1 ? r.attrs[names.first] : r.attrs.values_at(*names) }
        end

        def ids = pluck(klass.kind.key)

        def find(key)
          row = klass.reader.get(@store_id, key.to_s) or
            raise RecordNotFound, "no #{klass.kind.name} #{key} in store #{@store_id}"

          built(klass.instantiate(row, @store_id))
        end

        def find_by(conds)
          conds = normalise(conds)
          key = klass.kind.key
          if conds.keys == [key] && !conds[key].is_a?(Array) && @conditions.empty?
            row = klass.reader.get(@store_id, conds[key].to_s)
            return row && built(klass.instantiate(row, @store_id))
          end

          where(conds).first
        end

        # Records already read (a preload's), kept as this relation's
        def loaded!(records)
          @records = records
          self
        end

        # A relation made from this one: a new query, never the association's own load (Rails: a
        # where on an association reads no strict_loading)
        def spawn(**changes)
          self.class.new(klass, @store_id, conditions: @conditions, ordering: @ordering, limit: @limit,
                                           preloads: @preloads, in_order: @in_order,
                                           strict_loading: @strict_loading_value, **changes)
        end

        private

        # Rails' delegation: the model's public methods, under this relation's scope
        def method_missing(name, ...)
          return super unless klass.respond_to?(name)

          scoping { klass.public_send(name, ...) }
        end

        def respond_to_missing?(name, include_private = false) = klass.respond_to?(name) || super

        def built(record)
          unless @strict_loading_value.nil?
            record.strict_loading!(@strict_loading_value,
                                   mode: klass.strict_loading_mode)
          end
          record
        end

        def rows
          out = klass.reader.select(@store_id, @conditions, order: @in_order ? nil : @ordering,
                                                            limit: @in_order ? nil : @limit)
          return out unless @in_order

          at = @in_order.each_with_index.to_h
          out.sort_by { at.fetch(it.attrs[klass.kind.key], at.size) }
        end

        def load
          @owner&.strict_loading_check!(@reflection)
          records = rows.map { built(klass.instantiate(it, @store_id)) }
          records.each { @owner.strict_loading_for_target!(it, @reflection) } if @owner
          unless @preloads.empty? || records.empty?
            Preloader.run(klass, records, @preloads,
                          strict: @strict_loading_value)
          end
          records
        end

        def normalise(conds)
          conds.to_h do |k, v|
            name = field_name(k)
            [name, condition_value(v, klass.kind.field(name)&.association&.external?)]
          end
        end

        # A record is its key, or for an external field its pair, as a GlobalID is
        def condition_value(value, external)
          case value
          when Array then value.map { condition_value(it, external) }
          when GlobalID then { "store_id" => value.app, "record_id" => value.model_id }
          when Base then external ? condition_value(value.to_gid, true) : value.key
          when ::Anfs::Model::Base then value.key
          when Symbol then value.to_s
          else value
          end
        end

        # A field's name from what a caller says: the field, what the view derives (blocked,
        # depth), or its association's name
        def field_name(name)
          name = name.to_s
          return name if klass.field_names.include?(name) || klass.derived_names.include?(name)

          klass.field_aliases.fetch(name) { raise ArgumentError, "#{klass.kind.name} has no field #{name}" }
        end
      end
    end
  end
end
