# frozen_string_literal: true

require "time"
require "yaml"

module Anfs
  module Model
    module Quire
      # A row a read gave: its values (string keys, read back by the schema's types), the fields of
      # the schema, what the tool derives (blocked, depth, progress, version) and the front
      # matter's keys the schema does not declare
      Row = Struct.new(:attrs) do
        def key(field = "id") = attrs[field]
      end

      # One class's reads through the gateway: the conditions the store engine filters (a value, or
      # any of some, as where's KEY=V[,V...]; the key as id=a,b,c) sent with the call, every
      # condition then matched here on the rows it gave (a range, a nil, a pair, a boolean: only
      # here), the order and the limit here. The view's rows carry every field of a record (its
      # front matter as written, beside what the tool derives): one call.
      #
      # The fix the spike found (seaside): the view gives a scalar of the front matter as the
      # index's text (priority "1") and a map inside it as its YAML text
      # ("{store_id: j5ftceiysh, record_id: rws-0nwz}"): each is read back by the schema's type.
      class Reader
        attr_reader :kind, :catalog

        def initialize(kind, catalog)
          @kind = kind
          @catalog = catalog
          @key = kind.key
          @integers = typed_fields("integer")
          @booleans = typed_fields("boolean")
          @structured = kind.fields.select do |_, f|
            f.type == "object" || f.items&.dig("type") == "object" || f.items&.key?("anyOf")
          end.keys
        end

        def get(store, key) = select(store, { @key => key }).first

        # negations: where.not's, each a set of conditions a row must not match all of (Ruby only)
        def select(store, conds, negations: [], order: nil, limit: nil)
          wheres = self.class.wheres(@key, conds) or return []

          out = rows(store, wheres).map { Row.new(decode(it)) }
          out.select! { |r| conds.all? { |f, c| Match.match?(r.attrs[f], c) } }
          out.reject! { |r| negations.any? { |n| n.all? { |f, c| Match.match?(r.attrs[f], c) } } }
          Match.sort!(out, order) if order&.any?
          limit ? out.first(limit) : out
        end

        def gateway = @catalog.gateway

        # The class's rows in a store: each of its reads' (the catalog's: a view, dsm's records, the
        # store's documents), a record once
        def rows(store, wheres)
          seen = {}
          @catalog.reads(kind, store).flat_map { gateway.rows(it, store:, where: wheres) }.select do |row|
            id = row[@key]
            id.nil? || (!seen.key?(id) && (seen[id] = true))
          end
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
