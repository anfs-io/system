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
    # organisations' homes are read there)
    def start(app, paths: ["/"], host: "127.0.0.1")
      Thread.new { Array(paths.respond_to?(:call) ? paths.call : paths).each { visit(app, path: it, host:) } }
    end

    # What a person opens first, first: each organisation's Home (the demo's first page, 13 s cold
    # behind the admin Home otherwise: jersey anfs-6deiy), then "/" (with no cookie, the admin's)
    def paths(organizations) = [*organizations.all.map(&:path), "/"]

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
