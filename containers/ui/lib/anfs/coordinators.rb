# frozen_string_literal: true

module Anfs
  # Each space's coordinator (agents/06c): the holder and status of its `coordinator` lease, as
  # the Spaces table's Coordinator column (the row's `holder`, "claude:5a52b1c0 (listening)"; nil
  # when the role is free). `wsm lease list` is read with every list of Spaces (at start, the
  # 5-minute reconcile, after a command run from here), and lease.* events change it in between
  # with no command: claimed is its actor, working; released is free; expired is followed by the
  # taker's claimed. A renewal is no event, so a holder that went on to listen reads working until
  # the next list.
  class Coordinators
    KEY = "spaces"
    ROLE = "coordinator"
    COLUMN = "holder"
    SOURCE = %r{\A/anfs/spaces/([a-z0-9]{10})(/|\z)}

    # A space's row as wsm list gives it (the SDK's), and the holder of its coordinator role beside
    Row = SDK::Result.define(**SDK::Tools::Wsm::ListResult.specs, COLUMN.to_sym => nil)

    def initialize(store:)
      @store = store
      @mutex = Mutex.new
      @listed = {} # space id => [holder, status], from the last list
      @events = {} # space id => [[holder, status], at], since it
    end

    # verb: the lease.* type's last word. True when a row changed.
    def apply(verb, event)
      return false unless event["subject"] == ROLE

      id = event["source"].to_s[SOURCE, 1]
      lease = case verb
              when "claimed" then [event["actor"], "working"]
              when "released" then [nil, "free"]
              when "expired" then [nil, "expired"]
              end
      return false if id.nil? || lease.nil?

      @mutex.synchronize { @events[id] = [lease, now] }
      update
    end

    # A list of Spaces that began at `since`, with `wsm lease list`'s result: the spaces' rows with
    # their coordinator. Events from before the list are in it; those that came while it ran are
    # applied again over it. A lease list that failed keeps the last one.
    def listed(spaces, leases, since)
      @mutex.synchronize do
        @listed = leases.rows.select { it.role == ROLE }.to_h { [it.id, [it.holder, it.status]] } if leases&.ok?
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

    def holder(id)
      holder, status = @mutex.synchronize { @events[id]&.first || @listed[id] }
      return if holder.to_s.empty? || status.nil? || status == "free"

      "#{holder} (#{status})"
    end
  end
end
