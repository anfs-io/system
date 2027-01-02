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

        # Rails' where.not, where.missing, where.associated: what where with no conditions returns
        class WhereChain
          def initialize(relation)
            @relation = relation
          end

          # where.not(state: "draft"), where.not(state: %w[draft done]), where.not(unit_id: nil):
          # the records it does not match, every pair together (Rails' NOT (a AND b)). A field with
          # no value is not "draft": it stays (SQL's NULL would drop it). Matched in Ruby after the call
          def not(conds = nil, **more)
            negation = @relation.conditions_for(conds, more)
            negation.empty? ? @relation : @relation.spawn(negations: [*@relation.negations, negation])
          end

          # where.missing(:unit): no unit_id; where.associated(:blocked_by): some blocked_by_ids.
          # An association whose field is the record's own (belongs_to, has many by ids)
          def missing(*names) = names.reduce(@relation) { |rel, name| rel.where(field!(name) => nil) }
          def associated(*names) = names.reduce(@relation) { |rel, name| rel.where.not(field!(name) => nil) }

          private

          def field!(name)
            reflection = @relation.klass.reflect_on_association(name) or
              raise ArgumentError, "#{@relation.klass.name} has no association #{name}"
            return reflection.field if reflection.owner_field?

            raise ArgumentError, "#{name} is a has_many: its field is #{reflection.klass.name}'s, not read by where"
          end
        end

        # What inspect shows past its tenth record (Rails')
        MORE = Object.new.tap { it.define_singleton_method(:inspect) { "..." } }.freeze

        attr_reader :klass, :store_id, :conditions, :negations, :ordering, :preloads, :strict_loading_value, :in_order

        # Rails has both
        alias model klass

        def limit_value = @limit
        def offset_value = @offset
        def null_relation? = @null

        def initialize(klass, store_id, conditions: {}, negations: [], ordering: [], limit: nil, offset: nil, # rubocop:disable Metrics/ParameterLists
                       preloads: [], in_order: nil, strict_loading: nil, null: false, owner: nil, reflection: nil)
          @klass = klass
          @store_id = store_id
          @conditions = conditions
          @negations = negations
          @offset = offset
          @null = null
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
        # record; external_blocked_by: a GlobalID or a record of another store). With none, Rails'
        # WhereChain: where.not(...), where.missing(:unit), where.associated(:unit)
        def where(conds = nil, **more)
          return WhereChain.new(spawn) if conds.nil? && more.empty?

          spawn(conditions: @conditions.merge(conditions_for(conds, more)))
        end

        # Rails' none: no record, no call; chained, still none
        def none = spawn(null: true)

        # A where's conditions as the reads name them (their fields, a record its key)
        def conditions_for(conds, more) = normalise((conds || {}).to_h.merge(more))

        # order(:created_at), order(created_at: :desc, title: :asc)
        def order(*args)
          pairs = args.flat_map { it.is_a?(Hash) ? it.to_a : [[it, :asc]] }
          spawn(ordering: @ordering + pairs.map { |f, d| [field_name(f), d.to_sym] })
        end

        def limit(count) = spawn(limit: count)
        def offset(count) = spawn(offset: count)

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
        def many?(&) = block_given? ? to_a.count(&) > 1 : size > 1

        # exists?, exists?(state: "ready"), exists?("anfs-aaaa1") (Rails')
        def exists?(conds = nil)
          case conds
          when nil then !empty?
          when Hash then where(conds).exists?
          else where(klass.kind.key => conds).exists?
          end
        end

        # The first (or the first count) in the relation's order: the store's without an order
        # (ids carry no meaning: no order by id, as Rails' would be)
        def first(count = nil)
          list = @records || @owner ? to_a : limit(count || 1).to_a
          count ? list.first(count) : list.first
        end

        def take(count = nil) = first(count)
        def last(count = nil) = count ? to_a.last(count) : to_a.last

        # One record's values of fields (Rails' pick: limit(1).pluck(...).first)
        def pick(*fields) = limit(1).pluck(*fields).first

        def loaded? = !@records.nil?

        # Rails': the first ten records' own inspect, then ..., never loading the relation (an
        # eleventh read to know there are more)
        def inspect = "#<#{self.class.name} [#{inspect_entries.map(&:inspect).join(", ")}]>"

        # IRB's echo: the same, a record a line when they do not fit (each its own pretty_print)
        def pretty_print(pp)
          pp.group(1, "#<#{self.class.name} [", "]>") do
            pp.seplist(inspect_entries) { it.equal?(MORE) ? pp.text("...") : pp.pp(it) }
          end
        end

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

        # The record of a key among the relation's (Rails': a where's too)
        def find(key)
          found = if unfiltered?
                    row = klass.reader.get(@store_id, key.to_s)
                    row && built(klass.instantiate(row, @store_id))
                  else
                    where(klass.kind.key => key.to_s).first
                  end
          found or raise RecordNotFound, "no #{klass.kind.name} #{key} in store #{@store_id}"
        end

        def find_by(conds)
          conds = normalise(conds)
          key = klass.kind.key
          if conds.keys == [key] && !conds[key].is_a?(Array) && unfiltered?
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
          self.class.new(klass, @store_id, conditions: @conditions, negations: @negations, ordering: @ordering,
                                           limit: @limit, offset: @offset, preloads: @preloads, in_order: @in_order,
                                           strict_loading: @strict_loading_value, null: @null, **changes)
        end

        private

        def unfiltered? = @conditions.empty? && @negations.empty? && !@null

        # inspect's records: those read, else a read of at most eleven
        def inspect_entries
          list = (loaded? ? @records : limit([@limit, 11].compact.min).to_a).first(11)
          list[10] = MORE if list.size == 11
          list
        end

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

        # The rows, in order, then offset and limit (in Ruby, after the call)
        def rows
          return [] if @null

          out = klass.reader.select(@store_id, @conditions, negations: @negations, order: @in_order ? nil : @ordering)
          if @in_order
            at = @in_order.each_with_index.to_h
            out = out.sort_by { at.fetch(it.attrs[klass.kind.key], at.size) }
          end
          out = out.drop(@offset) if @offset
          @limit ? out.first(@limit) : out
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
