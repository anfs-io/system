# frozen_string_literal: true

# Every path of the Agents plugin, in one place: plugin.rb's matchers and named paths call these,
# and nothing else builds a URL. The ui places each where the request is (Anfs.place: /admin/...,
# /<org>/...).
#
# Today (anfs/ui on main): the agents of every space of the page's place at /agents, one space's
# at /agents?space=<space> (the Space facet), an agent at /agents/<space>/<role>. Under anfs-r569a
# (a space's resources at /<org>/<space path>/<resource>), the ui sets the request's space and
# places /agents under it: /<org>/<space>/agents is that space's (AgmUi.space_of), and AGENT is the
# one path to change (to /agents/<role>, the space being the page's).
module AgmUi
  module Paths
    # A space's id or path (wsm's: anfs, anfs/marketing) and a role: lowercase words
    SEGMENT = "[a-z0-9][a-z0-9._-]*"
    # <space>/<role>: an agent's id (agm status's agent)
    AGENT_PATTERN = "#{SEGMENT}(?:/#{SEGMENT})+".freeze
    AGENT = /\A#{AGENT_PATTERN}\z/
    # <organisation>/<name>: a definition (agm list's agent)
    DEFINITION_PATTERN = "#{SEGMENT}/#{SEGMENT}".freeze
    HARNESS_PATTERN = SEGMENT

    # The Agents plugin's top-level paths (the plugin's name, its branch): Admin's and an
    # organisation's /agents, Admin's /harnesses
    AGENTS = "/agents"
    DEFINITIONS = "/agents/definitions"
    HARNESSES = "/harnesses"
    HOSTS = "/harnesses/hosts"
    DRIFT = "/harnesses/drift"

    module_function

    def agents(**query) = with_query(AGENTS, query)
    def agent(id) = "#{AGENTS}/#{id}"
    def definitions(**query) = with_query(DEFINITIONS, query)
    def definition(ref) = "#{DEFINITIONS}/#{ref}"
    def harnesses(**query) = with_query(HARNESSES, query)
    def harness(name) = "#{HARNESSES}/#{name}"
    def hosts(**query) = with_query(HOSTS, query)
    def drift(**query) = with_query(DRIFT, query)

    def with_query(path, query)
      query = query.compact.reject { |_, value| value.to_s.empty? }
      query.empty? ? path : "#{path}?#{URI.encode_www_form(query)}"
    end
  end
end
