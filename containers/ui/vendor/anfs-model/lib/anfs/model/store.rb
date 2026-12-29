# frozen_string_literal: true

module Anfs
  module Model
    # The Store model at the top (seaside Q5): what the built models' associations resolve
    # through. It holds only the store's id, never its directory or host; the registry's gateway
    # is how it is reached. Each registry has its own subclass (registry.models::Store), with a
    # method per kind (store.items, store.units).
    #
    #   Store.find("vl3fvukzbv")              # its id, its wsm repository id, or its label
    #   Store.current                         # the store the registry was loaded for: what Item.where reads
    #   Store.current.items.where(state: "ready")
    #   Store.find("zz9zz9zz9z")              # StoreNotReachable
    class Store
      class << self
        attr_accessor :registry

        # The store by any of its names; StoreNotReachable when none here has it
        def find(name) = new(registry.store_id!(name.is_a?(Store) ? name.id : name))

        # Every store this machine has (dsm.store.list: one call)
        def all = registry.stores.map { new(it) }

        def current = new(registry.current_store_id)

        def current=(store)
          registry.current = store
        end

        # The gateway's calls so far (every read and write): what a page's budget counts
        def calls = registry.gateway.calls

        # How many calls the block made
        def count_calls
          before = calls
          yield
          calls - before
        end
      end

      attr_reader :id

      def initialize(id)
        @id = id.to_s
      end

      # Whether it answers here (dsm.store.show, once)
      def reachable? = self.class.registry.reachable?(@id)

      def label = info["store"]
      def repository_id = info.dig("source", "id")

      def ==(other) = other.is_a?(Store) && other.id == @id
      alias eql? ==
      def hash = @id.hash

      def inspect = "#<Store #{@id}#{" #{label}" if reachable?}>"
      def to_s = @id

      private

      def info = self.class.registry.store_info(@id)
    end
  end
end
