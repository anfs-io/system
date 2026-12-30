# frozen_string_literal: true

module Anfs
  # The document stores' rules, as the ui's own pages apply them (an event's values that are item
  # ids): each store's SDK Store object (anfs-model's Anfs::Model::Store), built from dsm store list
  # --json's row and its rules, kept by the SDK until their version moves (sagebrush, anfs-89xei,
  # Q5 d: a store's rules are declarations a client applies, never a copy in the ui).
  #
  #   stores = Anfs::Stores.new(rpc:)
  #   stores.ref?("anfs-krb5q", space: "anfs/technical")  # an id by the rules of the store the space reads
  #   stores.for_space("anfs/technical")                  # that Store, else the first; nil none
  #
  # Read again after TTL seconds; a failed read keeps the last good list (error says why).
  class Stores
    TTL = 60

    attr_reader :error

    def initialize(rpc: RPC.new, clock: Clock::REAL)
      @rpc = rpc
      @clock = clock
      @mutex = Mutex.new
      @all = nil
      @at = nil
      @error = nil
    end

    # Every store whose row gives its rules: its SDK Store and the spaces that read it
    def all
      @mutex.synchronize do
        read if @at.nil? || @clock.now - @at >= TTL
        @all || []
      end
    end

    # The store the space reads (its row's spaces), else the first: dsm gives one grammar, so any
    # store's rules say what an id is where the space reads none
    def for_space(space)
      entries = all
      (entries.find { it.reads?(space.to_s) } || entries.first)&.store
    end

    # Whether a string is a record's id by the rules of the store the space reads; false when no
    # store gives its rules (the ui holds none)
    def ref?(string, space: nil) = for_space(space)&.ref?(string.to_s) || false

    # Forget the list: read it again on the next use
    def changed! = @mutex.synchronize { @at = nil }

    # A Store and the spaces that read it
    Entry = Data.define(:store, :spaces) do
      def reads?(space) = spaces.include?(space)
    end

    private

    def read
      result = @rpc.list { it.dsm.store.list }
      @at = @clock.now
      if result.ok?
        @error = nil
        @all = Array(result.rows).filter_map { entry(it) }
      else
        @error = result.error
      end
    end

    def entry(row)
      rules = row.respond_to?(:rules) ? row.rules : nil
      return unless rules.respond_to?(:key?) && rules.key?("kinds")

      spaces = row.respond_to?(:spaces) && row.spaces.respond_to?(:keys) ? row.spaces.keys.map(&:to_s) : []
      Entry.new(store: ::Anfs::Model::Store.load(row), spaces:)
    end
  end
end
