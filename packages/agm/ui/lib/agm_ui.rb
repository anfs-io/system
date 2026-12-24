# frozen_string_literal: true

# The Agents plugin's reading of agm's JSON (agm status|list|show|run list|harness list|host
# list|validate installed --json, through the toolkit API): rows as Data, the one status language, which
# agents a page shows. No logic of agm's here: what an agent is, its state and its spend are
# agm's answers; this only reads them.
# No I/O here but through the plugin's read (the toolkit API).
require "uri"
require_relative "paths"
require_relative "filters"

module AgmUi
  # A long-running agent of a space (agm status): agent is <space>/<role>
  Agent = Data.define(:agent, :status, :harness, :spent, :since, :space, :space_id, :role, :definition, :session,
                      :pid, :restarts, :reason, :spent_usd, :budget_usd, :updated) do
    # anfsd's state: the status's first word ("crashed (five ends ...)" is crashed); not started
    def state = status.to_s.sub(/ \(.*\z/, "")
    def headless? = session == "headless"
    def spend = spent_usd.to_s.empty? ? nil : spent_usd.to_f
  end

  # An agent the sources define (agm list)
  Definition = Data.define(:agent, :status, :harness, :run, :description, :organization, :name, :source, :role,
                           :model, :budget_usd, :error)

  # A run anfsd's dispatch started (agm run list)
  Run = Data.define(:run, :status, :rule, :role, :space, :harness, :job, :spent, :age, :id, :state, :reason)

  # A harness (agm harness list), a session host (agm host list), a drift row (agm validate
  # installed: thing <harness>/<scope>, * every harness, scope user or a space; rule the part)
  Harness = Data.define(:harness, :status, :package, :version, :title, :command, :adapter)
  Host = Data.define(:host, :status, :package, :current, :priority, :adapter)
  Drift = Data.define(:thing, :rule, :status, :detail, :fix) do
    def harness = thing.to_s.partition("/").first
    def scope = thing.to_s.partition("/").last
    def part = rule
  end

  # A space's event and its hooks (agm hook list)
  Hook = Data.define(:space, :event, :actions, :from, :errors)

  # Each status's tone (Views::Badge: good, warn, bad, mute), the one language every page uses:
  # anfsd's states (agm help agents), a definition's, a run's, a harness's, a host's, a drift row's
  TONES = {
    "running" => :good, "starting" => :good, "ok" => :good, "completed" => :good, "working" => :good,
    "backoff" => :warn, "budget" => :warn, "paused" => :warn, "missing" => :warn, "partial" => :warn,
    "replaced" => :warn, "no-adapter" => :warn, "held" => :warn, "warn" => :warn, "unsupported" => :mute,
    "block" => :good,
    "crashed" => :bad, "invalid" => :bad, "refused" => :bad, "failed" => :bad, "fail" => :bad,
    "down" => :mute, "off" => :mute, "not started" => :mute, "skipped" => :mute, "skip" => :mute,
    "available" => :mute
  }.freeze

  # The rail's icon: a bot (Lucide's)
  ICON = ["M12 8V4H8", "M4 8h16v12H4z", "M2 14h2", "M20 14h2", "M15 13v2", "M9 13v2"].freeze

  # The writes PATCH /agents/<space>/<role> takes (state=up, state=down): agm up and agm down
  STATES = %w[up down].freeze

  module_function

  def tone(status) = TONES.fetch(status.to_s.sub(/ \(.*\z/, "").sub(/:.*\z/, ""), :mute)

  # A result's rows as klass, whatever shape the SDK gives them (its typed result, or a Hash from an
  # SDK older than agm): its declared fields only, the rest nil
  def rows(result, klass)
    return [] unless result&.ok?

    Array(result.rows).map { row(it, klass) }
  end

  def row(value, klass)
    hash = value.respond_to?(:to_h) ? value.to_h.transform_keys(&:to_s) : {}
    klass.new(**klass.members.to_h { [it, hash[it.to_s]] })
  end

  # A detail's fields (agm show, agm harness show) as a Hash of string keys
  def detail(result)
    return {} unless result&.ok?

    value = result.rows
    value.respond_to?(:to_h) ? value.to_h.transform_keys(&:to_s) : {}
  end

  # The long-running agents a page shows: in a space's pages (/<org>/<space path>/agents) that
  # space's; else (Admin) every one
  def scoped(app, agents)
    org = app.respond_to?(:organization) ? app.organization : nil
    agents = agents.select { org.owns?(it.space.to_s) } if org
    space = space_of(app)
    space ? agents.select { it.space == space } : agents
  end

  # The space the request is in (anfs/ui's App#space, anfs-r569a: /<org>/<space path>/agents; the
  # root space at /<org>/agents): nil in Admin and outside a request
  def space_of(app) = app.respond_to?(:space) ? app.space : nil

  # The definitions a page shows: in an organisation its own
  def scoped_definitions(app, definitions)
    org = app.respond_to?(:organization) ? app.organization : nil
    org ? definitions.select { it.organization == org.name } : definitions
  end

  # An agent's runs (agm run list: its space and its role)
  def runs_of(agent, runs) = runs.select { it.space == agent.space && it.role == agent.role }

  # An agent by its id among the status rows (<space>/<role>), nil when no space runs it
  def find(agents, id) = agents.find { it.agent == id }

  # What a person runs at a terminal: agm attach is --grant terminal (never through the toolkit API)
  def attach_command(agent) = "agm attach #{agent.agent}"
  def logs_command(agent) = "agm run logs #{agent.agent} -f"

  # The agents that need someone: crashed, at their budget, invalid (the rail's count)
  def attention(agents) = agents.count { tone(it.status) == :bad || it.state == "budget" }
end
