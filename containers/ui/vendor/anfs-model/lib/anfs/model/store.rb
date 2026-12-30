# frozen_string_literal: true

module Anfs
  module Model
    # A document store: the model at the top (seaside Q5), what the built models' associations
    # resolve through, and the one place a Ruby client (the ui, an app) learns the store's rules
    # (sagebrush, anfs-89xei, Q5 d: a store's rules are declarations any client applies, never code
    # a client copies). It holds the store's id and its facts as dsm gives them, never its files or
    # its host. Each registry has its own subclass (registry.models::Store), with a method per kind
    # (store.items, store.units).
    #
    #   Store.find("vl3fvukzbv")              # its id, its wsm repository id, or its label
    #   Store.current                         # the store the registry was loaded for: what Item.where reads
    #   Store.current.items.where(state: "ready")
    #   Store.find("zz9zz9zz9z")              # StoreNotReachable
    #
    # Its rules (dsm store list|show --json's rules, dsm index --json's; dsm help stores), with no
    # registry too: built from a store's facts, kept by its id until their version moves
    #
    #   store = Store.load(row, item_type: type)        # dsm store list's row (or show's), wim item-type show's
    #   store.record_for("items/anfs-x1y2-a-title.md")  # => #<data Record kind="items", id="anfs-x1y2", ...>
    #   store.path_for("anfs-x1y2", slug: "a-title")    # => "items/anfs-x1y2-a-title.md"
    #   store.ref?("anfs-x1y2")                         # an id by the store's grammar
    #   store.state("ready").category                   # => "open"
    #   Store.for("/.../docs/items/x.md", among: rows)  # which store a path is in, no more
    class Store
      include Rules
      extend Rules::Loading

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

      # facts: dsm's for it (store list's row, or show's answer), else the registry's (store show,
      # once: a store found through it holds only its id, seaside Q5); item_type: wim item-type
      # show's, else the registry's when it is the registry's store
      def initialize(id, facts: nil, item_type: nil)
        @id = id.to_s
        @facts = Store.plain(facts) if facts
        @item_type = Store.plain(item_type) if item_type
      end

      # Whether it answers here (dsm.store.show, once)
      def reachable? = facts? || self.class.registry.reachable?(@id)

      def label = info["store"]
      def prefix = info["prefix"] || label
      def space = info["space"]
      # Its title, as people say it: its space's (a store declares none), else its label
      def title = space || label
      # The format its settings declare (FORMAT.md 2.6: .anfs/store.yml's format:)
      def format = info["format"]

      def repository_id = info["source_id"] || (info["source"].is_a?(Hash) ? info.dig("source", "id") : nil)

      # Its clone's directory (store list's source; show's source.path)
      def source
        s = info["source"]
        s.is_a?(Hash) ? s["path"] : s
      end

      # Whether an absolute path is in its clone
      def holds?(path)
        dir = source.to_s.chomp("/")
        !dir.empty? && (path == dir || path.start_with?("#{dir}/"))
      end

      def ==(other) = other.is_a?(Store) && other.id == @id
      alias eql? ==
      def hash = @id.hash

      def inspect = "#<Store #{@id}#{" #{label}" if reachable?}>"
      def to_s = @id

      # What load keeps it by
      def loaded_key = Store.key_of(info, item_type)

      private

      def facts? = instance_variable_defined?(:@facts)

      def info = facts? ? @facts : self.class.registry.store_info(@id)
    end
  end
end
