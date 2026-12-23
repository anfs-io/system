# frozen_string_literal: true

# Every path of the Agents plugin, in one place: plugin.rb's matchers and named paths call these,
# and nothing else builds a URL. The ui places a path that is the plugin's own (/agents/...) where
# the request is (anfs/ui's App#place_path: /admin/..., /<org>/<space path>/...); one that starts
# with a space's path (/anfs/technical/agents/x) is as it is.
#
# A space's agents are its resource (anfs-r569a: /<org>/<space path>/agents, agm's kind agents/ in
# the kinds register, agm's package.yml meta: kinds): /<org>/agents the root space's, /<org>/<space path>/agents a
# sub-space's, an agent at .../agents/<role> (PATCH state=up|down). Admin's /admin/agents is every
# space's, each agent linked to its space's page; one whose space is in no organisation the ui has
# stays Admin's, /admin/agents/<space>/<role>. The definitions are the sources' (/agents/definitions,
# an organisation's own in it); the harnesses, session hosts and drift this host's, Admin's only.
module AgmUi
  module Paths
    # A space's id or path (wsm's: anfs, anfs/marketing) and a role: lowercase words
    SEGMENT = "[a-z0-9][a-z0-9._-]*"
    # <space>/<role>: an agent's id (agm status's agent)
    AGENT_PATTERN = "#{SEGMENT}(?:/#{SEGMENT})+".freeze
    AGENT = /\A#{AGENT_PATTERN}\z/
    # A role, an agent's id inside its space's pages
    ROLE_PATTERN = SEGMENT
    # <organisation>/<name>: a definition (agm list's agent)
    DEFINITION_PATTERN = "#{SEGMENT}/#{SEGMENT}".freeze
    HARNESS_PATTERN = SEGMENT

    # The Agents plugin's top-level paths (the plugin's name, its branch): Admin's and a space's
    # /agents, Admin's /harnesses
    AGENTS = "/agents"
    DEFINITIONS = "/agents/definitions"
    HARNESSES = "/harnesses"
    HOSTS = "/harnesses/hosts"
    DRIFT = "/harnesses/drift"

    module_function

    def agents(**query) = with_query(AGENTS, query)

    # An agent's page (scope: the app answering the request, nil outside one): its role's in the
    # request's space, else at its space's path when the ui has its organisation, else Admin's
    def agent(scope, id)
      space, _, role = id.to_s.rpartition("/")
      return "#{AGENTS}/#{role}" if AgmUi.space_of(scope) == space

      addressable?(scope, space) ? "/#{space}#{AGENTS}/#{role}" : "#{AGENTS}/#{id}"
    end

    # A space's agents: at its path when the ui has its organisation, else Admin's list of it
    def space_agents(scope, space)
      return AGENTS if AgmUi.space_of(scope) == space

      addressable?(scope, space) ? "/#{space}#{AGENTS}" : agents(space:)
    end

    def definitions(**query) = with_query(DEFINITIONS, query)
    def definition(ref) = "#{DEFINITIONS}/#{ref}"
    def harnesses(**query) = with_query(HARNESSES, query)
    def harness(name) = "#{HARNESSES}/#{name}"
    def hosts(**query) = with_query(HOSTS, query)
    def drift(**query) = with_query(DRIFT, query)

    # Whether space's organisation is one the ui has (its pages are there)
    def addressable?(scope, space)
      return false unless scope.respond_to?(:organizations) && (orgs = scope.organizations)

      !orgs[Anfs::Organizations.owner(space)].nil?
    end

    def with_query(path, query)
      query = query.compact.reject { |_, value| value.to_s.empty? }
      query.empty? ? path : "#{path}?#{URI.encode_www_form(query)}"
    end
  end
end
