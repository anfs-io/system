# frozen_string_literal: true

module Anfs
  # Keeps the store current. Every kind is listed at start and then every `every` seconds (a slow
  # reconcile), and again when a command run from here ends. In between the bus's events update
  # the kind they name, and only it: container.* and lease.* (each space's coordinator) from the
  # event's data (no command), the others with one read of their kind. No event re-reads another
  # kind, or everything.
  #
  # Both coalesce (COALESCE): a kind's read runs at once on the first nudge after a quiet spell,
  # then at most once per window however many follow, and so does the re-render an event causes.
  # Nothing an event does can spin the poller (toolkit-api/06).
  class Poller
    COALESCE = 2
    # A list's exit when the API's timeout ended it (ANFS_RPC_TIMEOUT: the SDK's TimedOut)
    TIMED_OUT = 124
    # Which kind an event re-reads, when its data does not say the row's new state: an
    # organisation's or a source's change (anfs organization, anfs source) re-reads Sources.
    READS = { "podman.connected" => "containers", "podman.disconnected" => "containers",
              **%w[organization.created organization.removed organization.updated source.created source.removed
                   source.updated source.pulled].to_h { [it, "sources"] } }.freeze

    # What the bus delivered lately, for the events page.
    attr_reader :events

    # bus: an Anfs::Bus (its run yields events), or nil for none; clock: what it waits on (Anfs::Clock);
    # on_upgrade: called on each upgrade.* event (the host's updates changed: what was read of them is
    # forgotten, config.ru's), before the banner's key (Anfs::Updates::KEY) is changed
    def initialize(store:, hub:, rpc: RPC.new, kinds: KINDS.values, bus: nil, clock: Clock::REAL, on_upgrade: nil) # rubocop:disable Metrics/ParameterLists, Metrics/MethodLength
      @store = store
      @hub = hub
      @rpc = rpc
      @on_upgrade = on_upgrade
      @kinds = kinds
      @bus = bus
      @clock = clock
      @events = EventLog.new
      @wake = kinds.to_h { [it.key, Queue.new] }
      # the kinds an event's data updates, by the type's noun: no command
      @rows = { "container" => ContainerRows.new(store:), "lease" => Coordinators.new(store:) }
      @renders = Coalescer.new(window: COALESCE, clock:)
    end

    # Each kind is listed at once, then its reconciles are spread over the interval (the first
    # after its share of it), so the API sees one list every ~33 s, not nine at a time.
    def start
      @kinds.each_with_index { |kind, i| @clock.thread { poll(kind, kind.every * (i + 1) / @kinds.size) } }
      @clock.thread { @bus.run { apply(it) } } if @bus
      self
    end

    def refresh(kind)
      since = now
      fresh = read(kind, since)
      changed = @store.update(kind.key) { |held| kept(kind, held, fresh) }
      changed = listed(kind, since) || changed
      @hub.changed(kind.key) if changed
    end

    # A command run from here has ended: re-read the kinds its tool lists.
    def nudge(tool)
      @kinds.each { |kind| wake(kind.key) if kind.tool == tool }
    end

    # One event from the bus.
    def apply(event)
      @events.add(event)
      changed("events")
      type = event["type"].to_s.delete_prefix("io.anfs.")
      noun, verb = type.split(".", 2)
      return upgraded if noun == "upgrade"

      if (rows = @rows[noun])
        changed(rows.class::KEY) if rows.apply(verb, event)
      elsif (key = READS[type])
        wake(key)
      end
    end

    private

    # An upgrade.* event (anfs upgrade's: available, started, completed, failed, rolled-back): what is
    # ready, scheduled or last done changed, so the banner and Settings are drawn again from a new read
    def upgraded
      @on_upgrade&.call
      changed(Updates::KEY)
    end

    # Spaces' rows carry their coordinator lease (wsm list's harness and lease), for the Coordinator
    # column.
    def read(kind, since)
      result = @rpc.list(kind.list_method)
      return result unless kind.key == Coordinators::KEY

      @rows["lease"].listed(result, since)
    end

    # What a kind holds after a read: the new result, but a good list is kept over a read the
    # API's timeout ended or that never reached it (said in the log): a busy host's 60 s timeout
    # of wsm space list showed an organisation's Spaces as failed though its rows were read a
    # minute before (harvest, anfs-qypns). A tool's own failure is shown as it is.
    def kept(kind, held, fresh)
      return fresh if fresh.ok? || !held&.ok? || !(fresh.exit_code == TIMED_OUT || fresh.unreachable?)

      warn "anfs-ui: #{kind.key}: #{fresh.error.to_s.lines.first&.strip}; the last list kept"
      held
    end

    # After a list is put: what came while it ran, applied again over it. True when a row changed.
    def listed(kind, since)
      case kind.key
      when ContainerRows::KEY then @rows["container"].listed(since).positive?
      when Coordinators::KEY then @rows["lease"].update
      else false
      end
    end

    def wake(key) = @wake[key]&.<<(true)

    def changed(key) = @renders.call(key) { @hub.changed(key) }

    # A nudge within COALESCE of the last refresh waits out the rest of it, and every nudge that
    # comes meanwhile rides along.
    def poll(kind, first)
      timeout = first
      loop do
        last = now
        refresh(kind)
        wait(kind, last, timeout)
        timeout = kind.every
      rescue StandardError => e
        warn "anfs-ui: #{kind.key}: #{e.class}: #{e.message}"
        @clock.sleep(kind.every)
      end
    end

    def wait(kind, last, timeout)
      return unless @clock.pop(@wake[kind.key], timeout)

      rest = last + COALESCE - now
      @clock.sleep(rest) if rest.positive?
      @wake[kind.key].clear
    end

    def now = @clock.now
  end
end
