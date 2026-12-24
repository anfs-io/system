# frozen_string_literal: true

# agm's pages in anfs-ui (anfs-1msga): a space's long-running agents, the agents the sources
# define, and this host's harnesses, session hosts and drift. Read only through the toolkit API,
# with the Ruby SDK's typed methods (plugin.read { it.agm.status }; agm's package.yml opens it,
# meta: {rpc: true}): agm.status, agm.run.list, agm.list, agm.show, agm.harness.list,
# agm.harness.show, agm.host.list, agm.validate.installed, agm.hook.list and agm.guard.show (a
# space's Hooks section), all --grant read. Written only by agm.up and agm.down, as the ui's jobs (an action's
# call, with yes), by a viewer who may act (the ui's may_act?); the toolkit API's grant decides the rest (a read grant
# refuses them). What needs a terminal (agm attach: --grant terminal) is shown as the command to
# run, never called.
#
# Every path is AgmUi::Paths' (lib/paths.rb), the matchers and named paths below its only users:
#   /<org>/<space path>/agents          a space's long-running agents (anfs-r569a: a space's
#                                       resource; /<org>/agents the root space's)
#   /<org>/<space path>/agents/<role>   one: its state, session, spend, runs; PATCH state=up|down
#   /admin/agents                       every space's (?space= one's), each linked to its space's
#                                       page; /admin/agents/<space>/<role> one in no organisation
#   /agents/definitions[/<o>/<n>]       the agents the sources define (agm list, agm show)
#   /admin/harnesses[/<name>]           this host's harnesses (agm harness list, show)
#   /admin/harnesses/hosts              the session hosts (agm host list)
#   /admin/harnesses/drift              agm validate installed's rows
require_relative "lib/agm_ui"

Anfs::Plugin.define("agents", label: "Agents") do
  # The rail: Agents in Work (the count: agents that need someone, crashed or at their budget),
  # Harnesses in Toolkit (Admin's: this host's)
  nav "Agents", AgmUi::Paths::AGENTS, section: :work, icon: AgmUi::ICON,
                                      count: -> { AgmUi.attention(AgmUi.rows(read { it.agm.status }, AgmUi::Agent)) } do
    nav "Definitions", AgmUi::Paths::DEFINITIONS
  end
  nav "Harnesses", AgmUi::Paths::HARNESSES, section: :toolkit, icon: :hosts do
    nav "Session hosts", AgmUi::Paths::HOSTS
    nav "Drift", AgmUi::Paths::DRIFT
  end

  # A space's long-running agents on its page (anfs/ui's space_section; none for a space that runs none)
  if respond_to?(:space_section)
    space_section("Agents") do |space|
      id = space.respond_to?(:space) ? space.space : space.to_h.transform_keys(&:to_s)["space"]
      agents = AgmUi.rows(read { it.agm.status }, AgmUi::Agent).select { it.space == id }
      Views::Agents::SpaceSection.new(space: id, agents:) unless agents.empty?
    end

    # Its lifecycle hooks (anfs-1msga: agm hook list, each event's actions and layer) and its guard
    # (anfs-1cmao: agm guard show, the before-edit hook's level, repositories, a live skip; a skip
    # is a terminal's, shown as the command)
    space_section("Hooks") do |space|
      id = space.respond_to?(:space) ? space.space : space.to_h.transform_keys(&:to_s)["space"]
      hooks = AgmUi.rows(read { it.agm.hook.list }, AgmUi::Hook).select { it.space == id }
      Views::Hooks::SpaceSection.new(space: id, hooks:, guard: read { it.agm.guard.show(space: id) })
    end
  end

  matcher :agent_ref, /(#{AgmUi::Paths::AGENT_PATTERN})/
  matcher :agent_role, /(#{AgmUi::Paths::ROLE_PATTERN})/
  matcher :agent_definition, /(#{AgmUi::Paths::DEFINITION_PATTERN})/
  matcher :harness_name, /(#{AgmUi::Paths::HARNESS_PATTERN})/
  path(:agents) { |**query| AgmUi::Paths.agents(**query) }
  path(:agent) { |id| AgmUi::Paths.agent(self, id) }
  path(:space_agents) { |space| AgmUi::Paths.space_agents(self, space) }
  path(:agent_definitions) { |**query| AgmUi::Paths.definitions(**query) }
  path(:agent_definition) { |ref| AgmUi::Paths.definition(ref) }
  path(:harnesses) { |**query| AgmUi::Paths.harnesses(**query) }
  path(:harness) { |name| AgmUi::Paths.harness(name) }
  path(:session_hosts) { |**query| AgmUi::Paths.hosts(**query) }
  path(:harness_drift) { |**query| AgmUi::Paths.drift(**query) }

  routes do |r|
    may_act = may_act?
    status = -> { plugin.read { it.agm.status } }
    agents = -> { AgmUi.scoped(self, AgmUi.rows(status.call, AgmUi::Agent)) }

    r.is do
      result = status.call
      filters = AgmUi::AgentFilters.parse(r.query_string, AgmUi.scoped(self, AgmUi.rows(result, AgmUi::Agent)))
      plugin_page("Agents", Views::Agents::List.new(result:, filters:, params: r.GET,
                                                    space: AgmUi.space_of(self)))
    end

    r.on "definitions" do
      r.is do
        result = plugin.read { it.agm.list }
        rows = AgmUi.scoped_definitions(self, AgmUi.rows(result, AgmUi::Definition))
        filters = AgmUi::DefinitionFilters.parse(r.query_string, rows)
        plugin_page("Definitions", Views::Agents::Definitions.new(result:, filters:, params: r.GET))
      end
      r.get :agent_definition do |ref|
        next if organization && !ref.start_with?("#{organization.name}/")

        result = plugin.read { it.agm.show(agent: ref) }
        plugin_page(ref, Views::Agents::Definition.new(result:, ref:, resident: agents.call.map(&:agent)))
      end
    end

    # One agent: in a space's pages by its role; in Admin by its id, at its space's page when the
    # ui has the space's organisation (its page is there)
    agent_page = lambda do |id|
      r.get do
        result = status.call
        agent = AgmUi.find(agents.call, id)
        next unless agent || !result.ok?

        runs = plugin.read { it.agm.run.list }
        plugin_page(id, Views::Agents::Show.new(result:, agent:, id:, runs:, may_act:))
      end
      # Up or down (state=up, state=down), as a job: agm up or agm down for its space and role
      r.patch { plugin_act(typecast_params.nonempty_str("state"), id) }
    end

    if (here = AgmUi.space_of(self))
      r.is(:agent_role) { |role| agent_page.call("#{here}/#{role}") }
    else
      r.is :agent_ref do |id|
        space = id.rpartition("/").first
        r.redirect(AgmUi::Paths.agent(self, id)) if r.get? && AgmUi::Paths.addressable?(self, space)
        agent_page.call(id)
      end
    end
  end

  # This host's harnesses, its session hosts, the drift (agm validate installed): Admin's (no
  # organisation has them)
  branch "harnesses" do |r|
    r.is do
      result = plugin.read { it.agm.harness.list }
      filters = AgmUi::HarnessFilters.parse(r.query_string, AgmUi.rows(result, AgmUi::Harness))
      plugin_page("Harnesses", Views::Harnesses::List.new(result:, filters:, params: r.GET))
    end
    r.get "hosts" do
      result = plugin.read { it.agm.host.list }
      filters = AgmUi::HostFilters.parse(r.query_string, AgmUi.rows(result, AgmUi::Host))
      plugin_page("Session hosts", Views::Harnesses::Hosts.new(result:, filters:, params: r.GET))
    end
    r.get "drift" do
      # by its name: the SDK's typed agm.validate.installed comes with its next build (anfs-ts6zw)
      result = plugin.read { it.call("agm.validate.installed") }
      filters = AgmUi::DriftFilters.parse(r.query_string, AgmUi.rows(result, AgmUi::Drift))
      plugin_page("Drift", Views::Harnesses::Drift.new(result:, filters:, params: r.GET))
    end
    r.get :harness_name do |name|
      result = plugin.read { it.agm.harness.show(harness: name) }
      plugin_page(name, Views::Harnesses::Show.new(result:, name:))
    end
  end

  # agm up <space> --agent <role>, agm down <space> --agent <role> (with yes, as every job): only for
  # an agent agm status lists, so a request names no other
  %w[up down].each do |verb|
    action verb do |params, anfs|
      next unless AgmUi::STATES.include?(params["state"]) && params["state"] == verb

      agent = AgmUi.find(AgmUi.rows(read { it.agm.status }, AgmUi::Agent), params["subject"].to_s)
      next unless agent

      anfs.agm.public_send(verb, space: agent.space, agent: agent.role)
    end
  end

  # Inside an organisation too: /<org>/agents, its spaces' agents and its own definitions
  organization_pages "agents" if respond_to?(:organization_pages)
end
