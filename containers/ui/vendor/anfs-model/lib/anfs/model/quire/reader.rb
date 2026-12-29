# frozen_string_literal: true

require "time"
require "yaml"

module Anfs
  module Model
    module Quire
      # A row a read gave: its values (string keys, read back by the schema's types), the fields of
      # the schema it holds and the rest (what the tool derives: blocked, depth, progress, version)
      Row = Struct.new(:attrs) do
        def key(field = "id") = attrs[field]
      end

      # One kind's reads through the gateway: the conditions the store engine filters (a value, or
      # any of some, as where's KEY=V[,V...]; the key as id=a,b,c) sent with the call, every
      # condition then matched here on the rows it gave (a range, a nil, a pair, a boolean: only
      # here), the order and the limit here. A condition on a field the view lacks (a field wim
      # list does not give: external_blocked_by, objective) is the records' first: the store
      # engine's front matter, then the view's rows of the ids it gave.
      #
      # The fix the spike found (seaside): the store engine's JSON gives a scalar of the front
      # matter as its text (priority "1") and a map inside it as its YAML text
      # ("{store_id: j5ftceiysh, record_id: rws-0nwz}"): each is read back by the schema's type.
      class Reader
        attr_reader :kind, :gateway

        # view_fields: the fields the view's rows hold (the declared rows of the tool's list)
        def initialize(kind, gateway, view_fields:)
          @kind = kind
          @gateway = gateway
          @key = kind.key
          @view_fields = view_fields.map(&:to_s)
          @stored_only = kind.fields.keys - @view_fields - [*("type" if kind.discriminator)]
          @integers = typed_fields("integer")
          @booleans = typed_fields("boolean")
          @structured = kind.fields.select do |_, f|
            f.type == "object" || f.items&.dig("type") == "object" || f.items&.key?("anyOf")
          end.keys
        end

        # The schema's fields the view's rows lack: read from the records' front matter when asked
        attr_reader :stored_only

        def get(store, key) = select(store, { @key => key }).first

        def select(store, conds, order: nil, limit: nil)
          view_conds = view_conditions(store, conds) or return []
          wheres = self.class.wheres(@key, view_conds) or return []

          out = @gateway.rows(kind.name, store: store, where: wheres).map { Row.new(decode(it)) }
          out.select! { |r| view_conds.all? { |f, c| Match.match?(r.attrs[f], c) } }
          Match.sort!(out, order) if order&.any?
          limit ? out.first(limit) : out
        end

        # The front matter of the records of these keys, read back by the schema's types: {key =>
        # fields}, one call
        def front_matter(store, keys)
          keys = keys.compact.uniq
          return {} if keys.empty?

          records(store, ["#{@key}=#{keys.join(",")}"]).to_h { [it[@key], it] }
        end

        # The where's KEY=V[,V...] for the conditions the store engine filters, nil when none can
        # match (a key of none): no call. What is not sent is matched after the call
        def self.wheres(key, conds)
          conds.each_with_object([]) do |(field, cond), out|
            if field == key
              keys = Array(cond).compact.map(&:to_s)
              return nil if keys.empty?

              out << "#{field}=#{keys.join(",")}"
            elsif pushable?(cond)
              out << "#{field}=#{Array(cond).join(",")}"
            end
          end
        end

        # A value, or any of some, of text or a number with no comma: what KEY=V[,V...] says
        def self.pushable?(cond)
          values = cond.is_a?(Array) ? cond : [cond]
          !values.empty? && values.all? { |v| (v.is_a?(String) && !v.empty? && !v.include?(",")) || v.is_a?(Integer) }
        end

        # A row's values as the schema types them
        def decode(fields)
          fields = fields.to_h.transform_keys(&:to_s)
          @integers.each { |name| fields[name] = each_value(fields[name]) { integer(it) } if fields.key?(name) }
          @booleans.each { |name| fields[name] = each_value(fields[name]) { boolean(it) } if fields.key?(name) }
          @structured.each { |name| fields[name] = each_value(fields[name]) { map(it) } if fields.key?(name) }
          fields
        end

        private

        # The conditions on the view's rows: those on a field it lacks become the keys of the
        # records whose front matter meets them (nil: none does, no call)
        def view_conditions(store, conds)
          view_conds, stored_conds = conds.partition { |field, _| !@stored_only.include?(field) }.map(&:to_h)
          return view_conds if stored_conds.empty?

          keys = stored_keys(store, stored_conds, view_conds[@key])
          keys.empty? ? nil : view_conds.merge(@key => keys)
        end

        # The keys of the records whose front matter meets these conditions (within keys, when the
        # view's conditions name some)
        def stored_keys(store, conds, keys)
          wheres = self.class.wheres(@key, keys.nil? ? conds : conds.merge(@key => keys))
          return [] unless wheres

          records(store, wheres).select { |r| conds.all? { |f, c| Match.match?(r[f], c) } }.map { it[@key] }
        end

        def records(store, wheres)
          @gateway.records(kind.name, store: store, where: wheres).filter_map do |row|
            fields = row.is_a?(Hash) ? row["fields"] : nil
            fields && decode(fields)
          end
        end

        def typed_fields(type)
          kind.fields.filter_map { |name, f| name if (f.many? ? f.item_type : f.type) == type }
        end

        def each_value(value, &) = value.is_a?(Array) ? value.map(&) : yield(value)

        def integer(value) = value.is_a?(String) && value.match?(/\A-?\d+\z/) ? Integer(value, 10) : value

        def boolean(value) = value.is_a?(String) ? { "true" => true, "false" => false }.fetch(value, value) : value

        def map(value)
          return value unless value.is_a?(String) && value.start_with?("{") && value.end_with?("}")

          YAML.safe_load(value)
        rescue Psych::Exception
          value
        end
      end

      # Conditions on a row's values, in Ruby: a value (or a list's member), any of some, a range,
      # nil (none, or an empty list); and the order, nils last
      module Match
        module_function

        def match?(raw, cond)
          many = raw.is_a?(Array)
          case cond
          when Range then many ? raw.any? { cover?(cond, it) } : cover?(cond, raw)
          when Array then many ? raw.intersect?(cond) : cond.include?(raw)
          when nil then many ? raw.empty? : raw.nil?
          else many ? raw.include?(cond) : raw == cond
          end
        end

        def cover?(range, value)
          !value.nil? && range.cover?(coerce(value, range.begin || range.end))
        rescue ArgumentError, NoMethodError
          false
        end

        # A time's text against a range of times is its instant, against a range of days its own day
        def coerce(value, bound)
          case bound
          when Time, DateTime then value.is_a?(String) ? Time.iso8601(value) : value
          when Date
            value = Time.iso8601(value) if value.is_a?(String) && value.include?("T")
            value.is_a?(Time) ? value.to_date : value
          else value
          end
        end

        def sort!(rows, order)
          rows.sort! do |a, b|
            order.reduce(0) do |acc, (field, dir)|
              next acc unless acc.zero?

              x = a.attrs[field]
              y = b.attrs[field]
              cmp = compare(x, y)
              dir == :desc && !x.nil? && !y.nil? ? -cmp : cmp
            end
          end
        end

        def compare(left, right)
          return 0 if left.nil? && right.nil?
          return 1 if left.nil?
          return -1 if right.nil?

          (left <=> right) || (left.to_s <=> right.to_s)
        end
      end
    end
  end
end
