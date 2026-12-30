# frozen_string_literal: true

module Anfs
  module Model
    # What a model is made of, from the schema (the generator writes it): its noun, its key (the
    # attribute) and each standard method's command with the params it takes.
    #
    #   list:   method, filters (params that are row fields: globs), options (the others)
    #   show:   method, key (the param the key goes in: ref, space), params, parents (the
    #           arguments before the key: ctm instance show <tenant> <name>'s tenant, a scope its
    #           record keeps, from its attribute of that name when it was read with none); nil
    #           when the noun has none: find reads its list
    #   create: method, key (nil: the command names its own), params, fields (a key=value param
    #           for the attributes it has no param of: wim create's --field)
    #   update: method, key, params, assignment (the KEY=VALUE param: its changes), if (the
    #           version param, core's stale-edit check)
    #   remove: method, key, params
    # scope: the params list and show share (space, store): a record read through one keeps it, for
    # its show, save and destroy. version: the attribute that is its version (nil: none read).
    Spec = Data.define(:noun, :key, :list, :show, :create, :update, :remove, :scope, :version, :where_keys,
                       :parents) do
      # where_keys: every key where takes (the list's filters and options, the scope); parents:
      # the show's (none: []); both made here
      def initialize(noun:, key:, list:, show: nil, create: nil, update: nil, remove: nil, scope: [], version: nil, # rubocop:disable Metrics/ParameterLists
                     where_keys: nil, parents: nil)
        scope = scope.map(&:to_s).freeze
        where_keys ||= (list.fetch(:filters) + list.fetch(:options) + scope).uniq.freeze
        parents ||= Array(show&.fetch(:parents, nil)).map(&:to_s).freeze
        super(noun:, key: key.to_sym, list: list.freeze, show: show&.freeze, create: create&.freeze,
              update: update&.freeze, remove: remove&.freeze, scope:, version: version&.to_sym, where_keys:, parents:)
      end

      def filter?(name) = list.fetch(:filters).include?(name.to_s)
    end
  end
end
