# frozen_string_literal: true

# A space's agent sessions as the ui shows them to a person with no terminal (rugby, anfs-0pksx):
# agm session list|show|logs and agm harness check, read through the toolkit API; their writes are
# agm's (session create, send --typed, open, remove; harness login), run as the ui's jobs. What a
# status means is agm's word; only its plain words for a person are here.
module AgmUi
  # A session (agm session list): name is the host's (stable while it lives), session its friendly
  # name (<space>/<n>, renumbered as others end)
  Session = Data.define(:session, :name, :space, :harness, :host, :coordinator, :status, :age, :since, :model) do
    def coordinator? = coordinator.to_s == "yes"
    def headless? = host.to_s == "headless"
  end

  # A harness's readiness (agm harness check): status ready, signed-out, missing, not-installed or
  # no-host; detail agm's plain words; login whether agm harness login signs it in
  Ready = Data.define(:harness, :status, :detail, :title, :ready, :login, :fix, :package, :priority) do
    def ready? = ready == true || ready.to_s == "true"
    def login? = login == true || login.to_s == "true"
    def installed? = status.to_s != "not-installed"
    def label = title.to_s.empty? ? harness.to_s : title.to_s
  end

  # A session's status (the session host's word: agm help hosts) in a person's words, and its tone
  STATES = {
    "running" => ["Working", :good], "idle" => ["Waiting for you", :warn], "blocked" => ["Needs you", :bad],
    "exited" => ["Stopped", :mute], "unknown" => ["Running", :mute]
  }.freeze

  # A harness's name, a host's session name (the space's id and a suffix): what a path may carry
  NAME = /\A[a-z0-9][a-z0-9_-]{0,63}\z/

  # The longest message a person sends from the box
  TEXT_MAX = 8000

  # The rail's icon for Agents: a speech bubble (lucide's message-square), path data
  ICON = ["M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"].freeze

  # How many lines of a session's history its screen shows above what is on it now
  SCREEN_LINES = 300

  module_function

  # The rail's count: the sessions on this host (none: no number)
  def running(plugin)
    n = sessions(plugin.read { it.agm.session.list }).size
    n.positive? ? n : nil
  end

  # Each harness's title as people write it (agm harness list): {name => title}
  def titles(result)
    rows(result, Harness).to_h { [it.harness.to_s, it.title.to_s.empty? ? it.harness.to_s : it.title] }
  end

  # Session <name> of space (agm session show's detail), nil when it is not running or is another
  # space's (its page is under its own space's path)
  def session(result, name, space)
    found = detail(result)
    return if found.empty? || found["name"].to_s != name || found["space"].to_s != space

    row(found, Session)
  end

  # A session's screen now and its status: agm session logs and show, never kept (a kept read would
  # show them as they were), at once: [logs, show]
  def screen(rpc, name)
    concurrently(-> { rpc.call("agm.session.logs", { "session" => name, "lines" => SCREEN_LINES }) },
                 -> { rpc.read { it.agm.session.show(session: name) } })
  end

  def state(status) = STATES.fetch(status.to_s, [status.to_s.capitalize, :mute])

  # The sessions of space (its own and those under it; nil: every one), the host's only: a
  # headless one is anfsd's, its page is elsewhere
  def sessions(result, space = nil)
    rows(result, Session).reject(&:headless?).select do |row|
      space.nil? || row.space == space || row.space.to_s.start_with?("#{space}/")
    end
  end

  # The harnesses agm can start now first (agm's order: the highest priority first), then the
  # rest; the not installed apart
  def readiness(result) = rows(result, Ready)

  # A message from the box: its text, nil when there is none to send
  def text(value)
    text = value.to_s.strip
    text unless text.empty? || text.length > TEXT_MAX
  end

  def name?(value) = NAME.match?(value.to_s)
end
