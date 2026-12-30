# frozen_string_literal: true

module Anfs
  module Model
    # A model's class methods that read (Base extends it): its list as a Relation, its show as
    # find, a row or a show's result as a record
    module Querying
      # A Relation of every record, nothing read yet
      def all = Relation.new(self)
      def where(**) = all.where(**)
      def order(...) = all.order(...)
      def limit(count) = all.limit(count)
      def first(...) = all.first(...)
      def find_by(**) = all.find_by(**)
      def preload(...) = all.preload(...)

      # The record of key (its show), in scope (space:, store: as the list's command takes them);
      # RecordNotFound when its show says not found (66) or fails and its list has no row of that
      # key, StoreNotReachable when its store is not there (68). A noun with no show: its list's
      # row of that key (by its key's filter when the list has one)
      def find(key, **scope)
        return find_listed(key, scope) unless spec.show

        show = spec.show
        params = scope_params(scope).merge(show.fetch(:key) => key.to_s)
        result = begin
          client.call(show.fetch(:method), params)
        rescue ::Anfs::SDK::NotFound
          raise not_found(key, scope)
        rescue ::Anfs::SDK::NoStore => e
          raise StoreNotReachable, "#{spec.noun}: #{e.message}"
        rescue ::Anfs::SDK::CallFailed => e
          raise not_found(key, scope) if missing?(e, key, scope)

          raise
        end
        from_show(result, scope_params(scope))
      end

      # Whether a record of key is there (its show answers)
      def exists?(key, **scope)
        find(key, **scope)
        true
      rescue RecordNotFound
        false
      end

      # A record from a list's row (a result, or a Hash), with its scope; persisted, its
      # changes none
      def from_row(row, scope = {}) = build(row, scope, detailed: false)

      # A record from a show's result: detailed
      def from_show(result, scope = {}) = build(result, scope, detailed: true)

      # The list params a where condition is (an override's own: where_as; else the
      # command's, UnknownFilter when it lacks it)
      def where_param(name, value)
        own = where_params[name.to_sym]
        return own.call(value).transform_keys(&:to_s) if own
        return { name.to_s => value } if spec.where_keys.include?(name.to_s)

        raise UnknownFilter,
              "#{spec.list.fetch(:method)} has no filter or option #{name} (it has: #{spec.where_keys.join(", ")})"
      end

      # A where key of its own, for what the command says another way: where_as(:organization)
      # { |org| { spec: "#{org}/" } }
      def where_as(name, &block)
        where_params[name.to_sym] = block
      end

      def where_params = (@where_params ||= superclass.respond_to?(:where_params) ? superclass.where_params.dup : {})

      private

      def build(result, scope, detailed:)
        values = plain(result)
        record = new(**values.slice(*attribute_names).transform_keys(&:to_sym))
        record.instance_variable_set(:@persisted, true)
        record.instance_variable_set(:@detailed, detailed)
        record.instance_variable_set(:@scope, scope_params(scope).freeze)
        record.clear_changes_information
        record
      end

      def plain(result)
        hash = result.respond_to?(:to_h) ? result.to_h : {}
        hash.to_h { |field, value| [renamed.fetch(field.to_s, field.to_s), value] }
      end

      def find_listed(key, scope)
        rows = spec.filter?(spec.key) ? where(**scope, spec.key => key.to_s) : where(**scope)
        rows.to_a.find { it.key.to_s == key.to_s } or raise not_found(key, scope)
      rescue ::Anfs::SDK::NotFound
        raise not_found(key, scope)
      end

      def missing?(error, key, scope)
        return false unless error.exit_code == 1 && spec.filter?(spec.key)

        where(**scope, spec.key => key.to_s).to_a.none? { it.key.to_s == key.to_s }
      rescue ::Anfs::SDK::CallFailed
        true # the list says nothing is there either (wsm: "nothing defined under")
      end

      def not_found(key, scope)
        where = scope.empty? ? "" : " (#{scope.map { |k, v| "#{k}: #{v}" }.join(", ")})"
        RecordNotFound.new("#{spec.noun}: no #{key}#{where}")
      end
    end
  end
end
