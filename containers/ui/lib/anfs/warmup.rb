# frozen_string_literal: true

require "rack/mock"
require "uri"

module Anfs
  # After start, the Home and each organisation's are drawn once in the background (and the pages
  # they send to), as a person would ask for them, so their reads (the places' counts, the stores,
  # the spaces) are in the cache before anyone opens a page: the first page after a restart no
  # longer waits on every tool in turn (10 s; dill anfs-l3ntf). Anything it raises is said in the
  # log, never in a page.
  module Warmup
    HOPS = 3

    module_function

    # paths: what to draw, or something that answers them when called (in the thread: the
    # organisations' homes are read there); each drawn as it comes (an Enumerator's later paths are
    # read after the first are drawn)
    def start(app, paths: ["/"], host: "127.0.0.1")
      Thread.new { (paths.respond_to?(:call) ? paths.call : Array(paths)).each { visit(app, path: it, host:) } }
    end

    # What a person opens first, first: each organisation's Home (the demo's first page, 13 s cold
    # behind the admin Home otherwise: jersey anfs-6deiy), then "/" (with no cookie, the admin's),
    # then each space of theirs and its Items (spaces: called once those are drawn, by when the
    # poller has read them): a space's page was 10.9 s and an item's 7.2 s the first time after a
    # restart, under load (harvest, anfs-qypns); its Items builds its store's models, an item's
    # page's first reads
    def paths(organizations, spaces: -> { [] })
      Enumerator.new do |out|
        homes = organizations.all
        [*homes.map(&:path), "/"].each { out << it }
        space_paths(homes, spaces.call).each { out << it }
      end
    end

    # Each space below an organisation's root, of the organisations given: its page, then its Items
    def space_paths(homes, spaces)
      names = homes.map { it.path.delete_prefix("/") }
      ids = Array(spaces).map(&:to_s).select { |id| id.include?("/") && names.include?(id.split("/").first) }
      ids.uniq.flat_map { ["/#{it}", "/#{it}/items"] }
    end

    # The paths it drew, following at most HOPS redirects
    def visit(app, path: "/", host: "127.0.0.1")
      seen = []
      HOPS.times do
        seen << path
        break unless (path = draw(app, path, host))
      end
      seen
    rescue StandardError => e
      warn "anfs-ui: warm-up: #{e.class}: #{e.message}"
      seen
    end

    # One page drawn: where it redirects to (its path and query), or nil
    def draw(app, path, host)
      env = Rack::MockRequest.env_for(path, "HTTP_HOST" => host, "HTTP_ACCEPT" => "text/html")
      status, headers, body = app.call(env)
      body.close if body.respond_to?(:close)
      location = headers["location"] || headers["Location"]
      return unless (300..399).cover?(status.to_i) && location

      uri = URI(location)
      [uri.path, uri.query].compact.join("?")
    end
  end
end
