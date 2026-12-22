# frozen_string_literal: true

module DsmUi
  # A request's projects, a failed read, and the one it is about: [projects, failed, project].
  # In Admin ?repo=, else the cookie's, else the first. In an organisation (its stores only) the
  # store its place reads (anfs-r569a: /anfs/items the root space's, /anfs/technical/items
  # technical's: its own, or the one above it it uses, as dsm store show --space says), ?repo= an
  # override (a space with more than one store); the request keeps the place's (carry's links)
  def self.context(plugin, request, scope = nil)
    org = org(scope)
    projects, failed = projects(plugin, org&.name)
    return [projects, failed, choose(projects, request.params["repo"] || request.cookies[COOKIE])] unless org

    [projects, failed, in_place(plugin, request, projects, space(scope) || org.name)]
  end

  # The project a request in an organisation is about: ?repo='s, else its place's, else the first
  def self.in_place(plugin, request, projects, id)
    default = place_store(plugin, projects, id)
    request.env[PLACE_STORE] = default&.repo
    projects.find { it.repo == named(request.params["repo"]) } || default || projects.first
  end

  # The store space id reads (dsm store show --space: its own, else the nearest above it), among
  # projects; else the one of the nearest space up its path that names one
  def self.place_store(plugin, projects, id)
    shown = plugin.read { it.dsm.store.show(space: id) }
    repo = shown.ok? && shown.rows.respond_to?(:source) ? shown.rows.source&.id.to_s : ""
    found = projects.find { it.repo == repo } unless repo.empty?
    found || nearest_store(projects, id)
  end

  def self.nearest_store(projects, id)
    segments = id.split("/")
    segments.size.downto(1).each do |n|
      found = projects.find { it.space == segments.first(n).join("/") }
      return found if found
    end
    nil
  end
end
