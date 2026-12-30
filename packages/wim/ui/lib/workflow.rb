# frozen_string_literal: true

module WimUi
  # The ui holds no part of Quire (turnip, anfs-s8q3a; pasture Q14): an item's states, which of them
  # are closed and its priorities are each store's item type's (wim.item_type.show: Quire's type as
  # the store applies it), read once with the store's models (WimUi::Models.build learns it) and
  # kept by the store's repo, so a store's own workflow reaches the pages unchanged. Closed is a
  # state's category (done or dropped: anfs-ucbxp, a tool binds to a category, never a state's
  # name). The pages ask across the stores read: a state is one when any store's type has it,
  # closed when its category there is; before a store's type is read, none (read! reads the
  # page's stores' first).
  module Workflow
    # A state's categories that are history: hidden from the list unless a state filter asks
    CLOSED_CATEGORIES = %w[done dropped].freeze
    LOCK = Mutex.new
    # A store's workflow: its states in the type's order, the closed ones, its priorities (strings,
    # as a query's values are)
    Flow = Data.define(:states, :closed, :priorities)
    # the workflows learned, by repo (under LOCK)
    @known = {}

    module_function

    # A store's workflow from its item type's schema (an Anfs::Model::Quire::Schema: its type's
    # states, its item kind's priority field, refs resolved)
    def of(schema)
      states = Array(schema.type["states"]).map { it.to_h.transform_keys(&:to_s) }
      Flow.new(states: names(states), closed: names(states.select { closed_category?(it) }),
               priorities: values_of(schema.kinds.values.first&.field(:priority)))
    end

    def names(states) = states.map { it["name"].to_s }
    def closed_category?(state) = CLOSED_CATEGORIES.include?(state["category"].to_s)

    # A priority field's values: its enum, else its range
    def values_of(field)
      return [] unless field
      return field.enum.map(&:to_s) if field.enum
      return [] unless field.minimum && field.maximum

      (field.minimum.to_i..field.maximum.to_i).map(&:to_s)
    end

    def learn(repo, schema)
      flow = of(schema)
      LOCK.synchronize { @known[repo.to_s] = flow }
    end

    # The stores' workflows read (scope: the app answering the request), each once with its models
    # (WimUi::Models.kept: two calls the first time, none after); one that cannot be read stays
    # unknown (its pages' reads say why)
    def read!(scope, repos)
      client = Models.client(scope)
      repos.each do |repo|
        Models.kept(client, repo) unless known?(repo)
      rescue Anfs::SDK::Error, Anfs::Model::Error
        next
      end
    end

    def known?(repo) = LOCK.synchronize { @known.key?(repo.to_s) }

    # A store's own (nil: not read)
    def for(repo) = LOCK.synchronize { @known[repo.to_s] }

    def flows = LOCK.synchronize { @known.values }

    # Across the stores read: every state, in the first type's order then the others'
    def states = flows.flat_map(&:states).uniq
    def closed = flows.flat_map(&:closed).uniq
    def priorities = flows.flat_map(&:priorities).uniq
    def closed?(state) = closed.include?(state.to_s)

    # Whether a write's value is one of the store's (the action's check before wim update's own)
    def state?(repo, state) = self.for(repo)&.states&.include?(state.to_s) || false
    def priority?(repo, value) = self.for(repo)&.priorities&.include?(value.to_s) || false

    def forget = LOCK.synchronize { @known.clear }
  end
end
