# frozen_string_literal: true

module Anfs
  # Each space's coordinator (agents/06c): the holder and state of its `coordinator` lease, as
  # the Spaces table's Coordinator column (the row's `holder`, "acme (live)"; nil when none or
  # free). wsm list gives it with every list of Spaces (at start, the 5-minute reconcile, after a
  # command run from here): its harness (the holder's kind) and lease ({state, last, kind}: live,
  # expired or dead). lease.* events change it in between with no command: claimed is its actor,
  # live; released is free; expired is followed by the taker's claimed.
  class Coordinators
    KEY = "spaces"
    ROLE = "coordinator"
    COLUMN = "holder"
    SOURCE = %r{\A/anfs/spaces/([a-z0-9]{10})(/|\z)}

    # A space's row as wsm list gives it (the SDK's), and the holder of its coordinator role beside
    Row = SDK::Result.define(**SDK::Tools::Wsm::Space::ListResult.specs, COLUMN.to_sym => nil)

    def initialize(store:)
      @store = store
      @mutex = Mutex.new
      @listed = {} # space id => [holder, state], from the last list
      @events = {} # space id => [[holder, state], at], since it
    end

    # verb: the lease.* type's last word. True when a row changed.
    def apply(verb, event)
      return false unless event["subject"] == ROLE

      id = event["source"].to_s[SOURCE, 1]
      lease = case verb
              when "claimed" then [event["actor"], "live"]
              when "released" then [nil, "free"]
              when "expired" then [nil, "expired"]
              end
      return false if id.nil? || lease.nil?

      @mutex.synchronize { @events[id] = [lease, now] }
      update
    end

    # A list of Spaces that began at `since`: its rows with their coordinator, each row's harness and
    # lease. Events from before the list are in it; those that came while it ran are applied again
    # over it. A list that failed keeps the last one.
    def listed(spaces, since)
      @mutex.synchronize do
        @listed = spaces.rows.select(&:id).to_h { [it.id, [it.harness, lease_state(it.lease)]] } if spaces.ok?
        @events.reject! { |_, (_, at)| at < since }
      end
      spaces.ok? ? spaces.with(rows: spaces.rows.map { with_holder(it) }) : spaces
    end

    # The rows held again with what is known now (after a list was put). True when a row changed.
    def update
      @store.update(KEY) do |result|
        next unless result&.ok?

        result.with(rows: result.rows.map { with_holder(it) })
      end
    end

    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    private

    def with_holder(row) = Row.from(row.to_h.merge(COLUMN.to_sym => holder(row.id)))

    # wsm list's lease: an object ({state, last, kind}), or nil when none is held
    def lease_state(lease) = lease.is_a?(Hash) ? lease["state"] || lease[:state] : lease&.state

    def holder(id)
      holder, status = @mutex.synchronize { @events[id]&.first || @listed[id] }
      return if holder.to_s.empty? || status.nil? || status == "free"

      "#{holder} (#{status})"
    end
  end
end
