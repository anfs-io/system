# frozen_string_literal: true

module Anfs
  module Model
    # A model's list, not yet read (Q3: not a database): where merges its filters, nothing is sent
    # until it is read (to_a, each, first, count, total), then one call of the list's command
    # with them, the rows kept. A key the command lacks raises UnknownFilter, at where. limit,
    # offset, after and order are the command's own (--limit, --offset, --after, --sort): a page
    # comes back with its total and next_cursor.
    #
    #   Anfs::Item.where(space: "anfs", state: "draft").order(:priority).limit(20)
    #   Anfs::Space.where(organization: "anfs").to_a
    #   relation.preload(:items)        a relation's records for every row, in one call
    class Relation
      include Enumerable

      attr_reader :model, :params

      def initialize(model, params = {}, preloads = [])
        @model = model
        @params = params.freeze
        @preloads = preloads.freeze
        @result = nil
      end

      # Another relation, these filters too: each a filter (a row field, globs: a String or an
      # Array of them) or an option of the list's command, or one of the model's own (an
      # override's: Space's organization)
      def where(**conditions)
        spread = conditions.each_with_object({}) do |(name, value), out|
          out.merge!(model.where_param(name, value))
        end
        derive(params.merge(spread))
      end

      def all = self

      def limit(count) = derive(params.merge("limit" => count))
      def offset(count) = derive(params.merge("offset" => count))
      def after(cursor) = derive(params.merge("after" => cursor))

      # The command's sort: order(:priority, created: :desc) is --sort priority,-created
      def order(*keys, **directions)
        sort = keys.map(&:to_s) + directions.map { |key, dir| dir.to_s == "desc" ? "-#{key}" : key.to_s }
        derive(params.merge("sort" => sort))
      end

      # The records of a relation the model declares (has_many), for every row, in the one call
      # its target's list takes when its filter takes globs; CannotPreload otherwise
      def preload(*names)
        names.each { model.association(it) }
        self.class.new(model, params, (@preloads + names).uniq)
      end

      # The records, read once
      def to_a = result.fetch(:rows)
      alias to_ary to_a

      def each(&) = to_a.each(&)

      def size = to_a.size
      alias length size

      def count(*args, &)
        return super if args.any? || block_given?

        total || size
      end

      def empty? = to_a.empty?

      # The rows the filters match, every page's (a page's total), else nil
      def total = result[:total]
      # The next page's cursor (after), nil on the last
      def next_cursor = result[:next_cursor]

      # The first record: one row asked of the command when none is read yet
      def first(count = nil)
        return to_a.first(count || 1).then { count ? it : it.first } if @result || params.key?("limit")

        rows = limit(count || 1).to_a
        count ? rows : rows.first
      end

      def find(key) = model.find(key, **scope)
      def find_by(**conditions) = where(**conditions).first
      def exists? = !first.nil?

      # The list's request, not sent (the method and the params it would send)
      def to_request = ::Anfs::SDK::Request.of(model.spec.list.fetch(:method), params)

      def reload
        @result = nil
        self
      end

      def inspect = "#<#{self.class.name} #{model.name} #{params.inspect}#{" (#{to_a.size} read)" if @result}>"

      private

      # The params the records keep for their show, save and destroy
      def scope = params.slice(*model.spec.scope).transform_keys(&:to_sym)

      def derive(new_params) = self.class.new(model, new_params, @preloads)

      def result
        @result ||= begin
          result = model.client.call(model.spec.list.fetch(:method), params)
          result = ::Anfs::SDK::Page.from(result) if ::Anfs::SDK::Page.page?(result)
          page = result.is_a?(::Anfs::SDK::Page) ? result : nil
          rows = Array(page ? page.rows : result).map { model.from_row(it, scope) }
          @preloads.each { model.preload_into(rows, it) }
          { rows: rows.freeze, total: page&.total, next_cursor: page&.next_cursor }
        end
      end
    end
  end
end
