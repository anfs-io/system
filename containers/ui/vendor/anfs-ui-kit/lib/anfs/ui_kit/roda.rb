# frozen_string_literal: true

require "json"
require "roda"
require "securerandom"
require "socket"

module Anfs
  module UIKit
    TURBO_STREAM = "text/vnd.turbo-stream.html; charset=utf-8"
    LOOPBACK = ["127.0.0.1", "::1"].freeze
    # The static files: revalidated on every use (anfs-oyg9s). A browser's heuristic freshness (no
    # cache-control, an old Last-Modified) kept a module from an earlier ui for hours, beside new ones
    # it does not fit; the page links them by content as well (Anfs::Assets).
    NO_CACHE = { "cache-control" => "no-cache" }.freeze

    # What one page shows and the page updates keep current: the DOM id, the hub keys it depends on
    # (nil for all), and how to build it (nil: the page is refreshed whole)
    Watch = Data.define(:target, :keys, :content)

    # What a refused write tells the person, by its status (refuse)
    REFUSALS = {
      400 => "This could not be done: something it needs was missing or wrong.",
      403 => "Changes cannot be made from here: only from this computer, or a tailnet login the ui lets write.",
      413 => "That was too large to send.",
      422 => "This could not be done: what was sent was not accepted."
    }.freeze
    # A write whose session or CSRF token does not check: the page is from before (anfs-iwhln)
    STALE_PAGE = "This page is out of date: reload and try again."

    # The names an app answers to (a page on any website can make the browser call localhost:
    # answering only to its own names stops it reading the inventory through DNS rebinding): this
    # machine's, and ANFS_UI_HOSTS's
    def self.hosts(env = ENV)
      [
        "localhost", "127.0.0.1", "[::1]", Socket.gethostname, "#{Socket.gethostname.delete_suffix(".local")}.local",
        *Socket.ip_address_list.reject(&:ipv6?).map(&:ip_address), *env.fetch("ANFS_UI_HOSTS", "").split(",")
      ].uniq.freeze
    end
  end
end

class Roda
  module RodaPlugins
    # An app on the toolkit (anfs-k61py): `plugin :anfs_ui_kit` in a Roda app gives it what every
    # app shares, so its own routes are only its pages:
    #
    # - anfs's standard "Roda apps": all_verbs (PATCH and DELETE on a resource), symbol_matchers (ids
    #   by name), path (URLs from one definition), typecast_params (params typed and checked: a wrong
    #   one is a 400); the heartbeat (/up); the request log when telemetry is on; each match naming
    #   the request's span by its route (Anfs::Telemetry::Route)
    # - the guards: the host check (Anfs::UIKit.hosts), sessions with a CSRF token per session (Turbo
    #   sends the page's <meta name="csrf-token"> as X-CSRF-Token), the headers and the CSP (a nonce
    #   per page for its import map and Turbo's style), may_act? (local, or ANFS_UI_REMOTE_ACTIONS=1)
    #   and same_origin?
    # - a Phlex view returned by a route is rendered with the app as its context (context[:app])
    # - an error is recorded (the trace's span, GlitchTip) and answered by the app's failure_page
    # - kit_routes(r): the styles (/tailwind.css, /styles.css), the static files (the app's public/,
    #   then the toolkit's), a plugin's assets (/plugins/<name>/), the page updates (/updates/<show>, from
    #   the app's watch(show, params)), the stale banner's Restart (/restart), the telemetry page
    #   and its trials (<top>/telemetry)
    # - the plugins' routes (plugin_route, plugin_page, plugin_act: Anfs::PluginRoutes) and a kind's
    #   row actions (kind_writes, act)
    #
    # The app defines layout(title, show, content, updates: true), watch(show, params) (a
    # Anfs::UIKit::Watch, or nil), and opts[:plugins], opts[:jobs], opts[:hub], opts[:store] (and
    # opts[:stale], opts[:restart] for the banner).
    module AnfsUiKit
      def self.load_dependencies(app, **)
        app.plugin :heartbeat, path: "/up"
        app.plugin :all_verbs
        app.plugin :symbol_matchers
        app.plugin :path
        app.plugin :typecast_params
        app.plugin :match_hook_args
        app.plugin :custom_block_results
        app.plugin :cookies, same_site: :strict, http_only: true
      end

      # hosts: the names it answers to (default Anfs::UIKit.hosts); session_key: its session
      # cookie's name (anfs_ui.session)
      def self.configure(app, hosts: Anfs::UIKit.hosts, session_key: "anfs_ui.session")
        # The request log, with telemetry on (Anfs::Telemetry: a line per request, to stdout and
        # through OpenTelemetry's logger bridge, with the request's trace id); not the heartbeat nor
        # the page updates, as the traces
        (request_logger = Anfs::Telemetry.request_logger) && app.request_log(request_logger)
        app.include Anfs::Telemetry::Route
        app.add_match_hook { |matchers, captures| route_matched(matchers, captures) }
        # One CSRF token per session, not per path and method: a list's menus write to whichever item
        # is selected. The sessions' secret is the app's file (SessionSecret, anfs-iwhln: made once,
        # 0600, in its state), so a page open across a restart keeps its session and its token.
        app.plugin :sessions, secret: Anfs::UIKit::SessionSecret.load(Anfs::UIKit.config.session_secret_file),
                              key: session_key
        # The token from the _csrf param, else the X-CSRF-Token header (check_header: off by default).
        # A token that does not check (a page from before the secret was made again, a session that
        # ended) is answered "out of date: reload" (STALE_PAGE), which the page shows where the person
        # acted, with its Reload (public/write_errors.js)
        app.plugin :route_csrf, require_request_specific_tokens: false, check_header: true,
                                csrf_failure: ->(_r) { refuse(403, Anfs::UIKit::STALE_PAGE, reload: true) }
        app.plugin :host_authorization, hosts
        app.plugin :public, root: Anfs::UIKit.config.public_dir, headers: Anfs::UIKit::NO_CACHE
        app.plugin :default_headers, "content-type" => "text/html; charset=utf-8",
                                     "x-content-type-options" => "nosniff", "x-frame-options" => "deny",
                                     "referrer-policy" => "no-referrer"
        app.plugin :content_security_policy do |csp|
          csp.default_src :self
          csp.base_uri :none
          csp.form_action :self
          csp.frame_ancestors :none
        end
        app.handle_block_result(Phlex::SGML) { |view| render_view(view) }
        app.plugin(:not_found) { "Not found" }
        app.plugin(:error_handler) { |error| kit_error(error) }
        # There is no login. Running commands is for whoever is sitting at this machine, unless
        # this says other machines may too.
        app.opts[:remote_actions] = ENV["ANFS_UI_REMOTE_ACTIONS"] == "1"
        # In a container every request comes from podman's forwarder, never loopback, so the
        # address it is published on decides instead: published on loopback, only this machine
        # reaches it. Natively (and on the host, bundle exec puma) REMOTE_ADDR is real: never.
        app.opts[:local_only] = Anfs::UIKit.in_container? &&
                                Anfs::UIKit::LOOPBACK.include?(ENV.fetch("ANFS_UI_BIND", nil))
        # Who may change things through the tailnet's serve (Anfs::Writers: ANFS_UI_WRITERS); an
        # app may set its own (opts[:writers]) after the plugin
        app.opts[:writers] = Anfs::Writers.new
      end

      module ClassMethods
        # (the filter first: it loads common_logger again without arguments, which would drop method:)
        def request_log(logger)
          plugin(:filter_common_logger) { |_| !Anfs::Telemetry.untraced?(request.path) }
          plugin :common_logger, logger, method: :info
        end
      end

      module InstanceMethods
        include Anfs::PluginRoutes

        def render_view(view) = view.call(context: { app: self })

        private

        def plugins = opts[:plugins]
        def jobs = opts[:jobs]
        def store = opts[:store]

        # The routes every app has (see the module's comment); answers what is theirs and returns
        # nil for the rest
        def kit_routes(route)
          styles(route)
          route.public
          kit_public(route)
          route.on("plugins", String) { |name| plugin_assets(route, name) }
          route.is("restart") { restart_route(route) }
          route.get("updates", String) { |show| updates(route, show) }
          route.on(telemetry_segments) { telemetry_routes(route) }
        end

        # The Tailwind CSS bin/tailwind built (Anfs::Styles: at start, and on change in development),
        # and styles.css with its @imports of tokens.css and app.css at their versioned URLs (anfs-5w57c)
        def styles(route)
          route.get "tailwind.css" do
            next unless (file = Anfs::Styles.file)

            response["content-type"] = "text/css; charset=utf-8"
            response["cache-control"] = "no-cache"
            File.read(file)
          end
          route.get "styles.css" do
            response["content-type"] = "text/css; charset=utf-8"
            response["cache-control"] = "no-cache"
            css = File.read(Anfs::Assets.file("/styles.css", Anfs::Assets.default_roots))
            Anfs::UIKit::STYLE_IMPORTS.reduce(css) do |text, url|
              text.sub(%(url("#{url}")), %(url("#{Anfs::Assets.path(url)}")))
            end
          end
        end

        # The toolkit's static files, after the app's own (its public/: the icons, the manifest)
        def kit_public(route)
          return unless route.get? && Anfs::Assets.file(route.path, { "" => [Anfs::UIKit::PUBLIC] })

          route.halt Rack::Files.new(Anfs::UIKit::PUBLIC, Anfs::UIKit::NO_CACHE).call(env)
        end

        # A plugin's assets: its public/, same origin (the CSP holds)
        def plugin_assets(route, name)
          return unless (plugin = plugins[name]) && File.directory?(plugin.public_dir)

          route.run Rack::Files.new(plugin.public_dir, Anfs::UIKit::NO_CACHE)
        end

        # The page updates: the app's watch for the page, its show in the path (/updates/<show>:
        # which page is the path's, anfs-ucuop) and its query (the list's filter, page, order)
        def updates(route, show)
          return unless (watch = watch(show, route.GET))

          # A plugin's page: a refresh when its command ends, nothing to render here
          content = watch.content || -> {}
          route.halt [200, PageUpdates::HEADERS.dup,
                      PageUpdates.new(hub: opts[:hub], target: watch.target, keys: watch.keys,
                                      served: Anfs::UIKit.boot, &content)]
        end

        # A plugin's page has no part to render: a change is a refresh of the whole page (PageUpdates)
        def watch_plugin(show, name) = (Anfs::UIKit::Watch.new(nil, [show], nil) if plugins[name])

        # The stale banner's Restart (anfs-zpilh): POST starts it; GET is the page's poll, this
        # process and the restart's status, until another process answers
        def restart_route(route)
          route.post { restart! }
          route.get do
            response["content-type"] = "application/json"
            response["cache-control"] = "no-store"
            JSON.generate(opts[:restart].to_h)
          end
        end

        # The stale banner: Anfs::Stale's message, the restart's state, its button for a viewer who
        # may act; nil when there is nothing to say
        def stale_banner
          message = opts[:stale]&.message
          restart = opts[:restart]
          state = restart&.state
          return unless message || state

          Views::StaleBanner.new(message:, restart: state, offer: !message.nil? && restart_offered?,
                                 boot: restart&.boot)
        end

        def restart_offered? = opts[:restart]&.available? && may_act?

        # POST /restart: as a row's action is guarded (local or remote actions allowed, same origin,
        # the CSRF token), and only while the banner offers it; answered with the page refreshed,
        # which shows "Restarting…" (or why it could not start)
        def restart!
          refuse(403) unless may_act? && same_origin?
          check_csrf!
          refuse(422) unless opts[:stale]&.message && restart_offered?

          opts[:restart].start
          response["content-type"] = Anfs::UIKit::TURBO_STREAM
          PageUpdates::REFRESH
        end

        # <top>/telemetry's segments, as the route matches them
        def telemetry_segments = [*Anfs::UIKit.top.split("/").reject(&:empty?), "telemetry"].join("/")

        # Where this app's traces, request log and errors go (anfs-mszto), and a test error and a
        # slow request to prove it
        def telemetry_routes(route)
          route.get(true) { layout("Telemetry", "telemetry", telemetry_page, updates: false) }
          route.post("test-error") { test_error! }
          route.post("test-slow") { test_slow! }
        end

        # The crumb above Telemetry ([label, href]), the app's
        def telemetry_parent = nil

        def telemetry_page
          Views::Telemetry.new(status: Anfs::TelemetryStatus.from_env(ENV, version: opts[:stale]&.started_version),
                               offer: may_act?, parent: telemetry_parent)
        end

        # POST <top>/telemetry/test-error: guarded as a row's action, then raises
        # Anfs::TelemetryTestError, which the error handler records and reports as any other
        def test_error!
          refuse(403) unless may_act? && same_origin?
          check_csrf!

          raise Anfs::TelemetryTestError, "A test error, raised on purpose from Telemetry " \
                                          "(#{Anfs::UIKit.name} #{opts[:stale]&.started_version || "unknown"})"
        end

        # POST <top>/telemetry/test-slow: guarded as the test error, then answers after
        # Views::Telemetry::SLOW_SECONDS (opts[:slow_seconds], the tests'), back to the page
        def test_slow!
          refuse(403) unless may_act? && same_origin?
          check_csrf!

          sleep(opts.fetch(:slow_seconds, Views::Telemetry::SLOW_SECONDS))
          r = request
          r.redirect "#{Views::Telemetry.path}#test-slow", 303
        end

        # A row's action, the verb on the row (Kind#action_request, anfs-1kqgu)
        def kind_writes(branch, kind)
          branch.post(:row_verb) { |subject, verb| act(kind, verb, subject) unless verb == Anfs::REMOVE }
          branch.delete(:row) { |subject| act(kind, Anfs::REMOVE, subject) }
        end

        # Runs the action a row offers, and only that: the verb and subject must be what the kind
        # says can be done to a row it currently lists. Same origin, local (or remote actions
        # allowed) and the session's CSRF token (route_csrf), as a plugin's write: else 403.
        def act(kind, verb, subject)
          refuse(403) unless may_act? && same_origin?
          check_csrf!
          refuse(422) unless offered?(kind, verb, subject)

          jobs.start(kind, verb, subject)
          response["content-type"] = Anfs::UIKit::TURBO_STREAM
          acted(kind)
        end

        # What a row's action answers: the page refreshed (a morph, at its own address); an app
        # answers with a part of it instead (anfs's: its panel)
        def acted(_kind) = PageUpdates::REFRESH

        def offered?(kind, verb, subject) = store.rows(kind.key).any? { kind.offers?(it, verb, subject) }

        # The CSP's nonce for a page (its import map, Turbo's style)
        def page_nonce
          nonce = SecureRandom.base64(16)
          content_security_policy.add_style_src(:self, [:nonce, nonce])
          content_security_policy.add_script_src(:self, [:nonce, nonce])
          nonce
        end

        def kit_error(error)
          # A parameter missing or of the wrong type (typecast_params): the request's fault
          if error.is_a?(Roda::RodaPlugins::TypecastParams::Error)
            response.status = 400
            response["content-type"] = "text/plain; charset=utf-8"
            return "Bad request: #{error.param_name}"
          end
          Anfs::Telemetry.record(error)
          Anfs::ErrorReports.capture(error)
          raise error if ENV["RACK_ENV"] == "test" && !opts[:render_errors]
          # A write's error is said where the person acted (write_errors.js), not as a page in place
          # of theirs
          return write_failed(error) unless request.get? || request.head?

          failure_page(error)
        end

        # A write that raised: 500 and what broke, in a line (the log and the trace have the rest)
        def write_failed(error)
          response.status = 500
          response.headers.delete("anfs-reload")
          line = error.message.to_s.lines.first.to_s.strip[0, 200]
          message = "Something went wrong in #{Anfs::UIKit.name}#{": #{line}" unless line.empty?}. " \
                    "Try again; its log says more."
          json = request.env["HTTP_ACCEPT"].to_s.include?("application/json")
          response["content-type"] = json ? "application/json" : "text/plain; charset=utf-8"
          json ? JSON.generate("error" => message) : message
        end

        # A page that raised says what broke and what to do (Views::Failure: a plugin's names it, and
        # the restart), in the app's frame when that still renders
        def failure_page(error)
          response.status = 500
          plugin = failed_plugin
          content = Views::Failure.new(error:, plugin:)
          render_view(layout("Failed", plugin ? plugin.key : "failed", content))
        rescue StandardError
          render_view(content)
        end

        # The plugin whose page the request is: /<top>/<prefix>, /<org>/<prefix>
        def failed_plugin
          depth = Anfs::UIKit.top.empty? ? 1 : 2
          plugins&.at(request.path.split("/")[depth].to_s)&.first
        end

        # A write refused (or an error a write met), with what to tell the person (REFUSALS's for its
        # status by default): JSON ({"error": ...}) to a request that asks for it (a controller's
        # fetch), else plain text, which the page shows where the person acted (write_errors.js);
        # reload: the page must be loaded again first (its Reload: the anfs-reload header)
        def refuse(status, message = Anfs::UIKit::REFUSALS[status], reload: false)
          response.status = status
          response["anfs-reload"] = "1" if reload
          if message
            json = request.env["HTTP_ACCEPT"].to_s.include?("application/json")
            response["content-type"] = json ? "application/json" : "text/plain; charset=utf-8"
            response.write(json ? JSON.generate("error" => message) : message)
          end
          request.halt
        end

        # Whether this request may change things (anfs-0ha10). One the tailnet's serve passed on
        # (its Tailscale-User-Login header) is someone on the tailnet, whatever its address: only a
        # login Anfs::Writers lists may, and only through the serve, which proxies from this
        # computer (a header from anywhere else is not the serve's). Else this computer's own
        # browser may (loopback; in a container, published on loopback only), and another only
        # when ANFS_UI_REMOTE_ACTIONS=1.
        def may_act?
          local = Anfs::UIKit::LOOPBACK.include?(env["REMOTE_ADDR"])
          login = env["HTTP_TAILSCALE_USER_LOGIN"].to_s
          return local && opts[:writers]&.include?(login) == true unless login.empty?

          local || opts[:local_only] || opts[:remote_actions]
        end

        # The tailnet login this request came with (the serve's header), or nil
        def tailnet_login = env["HTTP_TAILSCALE_USER_LOGIN"].to_s.then { it.empty? ? nil : it }

        # A form on another site can post here too; the browser says where from.
        def same_origin? = env["HTTP_ORIGIN"] == "#{request.scheme}://#{env["HTTP_HOST"]}"
      end
    end

    register_plugin(:anfs_ui_kit, AnfsUiKit)
  end
end
