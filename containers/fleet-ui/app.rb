# frozen_string_literal: true

require "roda"
require "phlex"

require_relative "lib/kit"
require_relative "lib/fleet/nodes"
require_relative "lib/fleet/tailnet"
require_relative "views/layout"
require_relative "views/fleet_card"
require_relative "views/home"
require_relative "views/nodes"
require_relative "views/phone"

# The fleet's ui (anfs-k61py): this node in its fleet, the fleet's nodes, this machine's tools'
# kinds (ppm's packages and anfs's sources, which core has; pcm's, pmm's and any common tool's
# through their packages' plugins, when installed), its tailnet, the ui's performance. It talks to
# the tools through the toolkit API alone (`anfs rpc`, or anfsd's server when it runs): no bus,
# no anfsd needed, so a node with core and the fleet tool can run it.
class App < Roda
  # The toolkit (anfs-ui-kit): the Roda conventions, the guards, the static files, the page updates,
  # the plugins' routes, the restart, Telemetry
  plugin :anfs_ui_kit, session_key: "fleet_ui.session"
  HOSTS = Anfs::UIKit.hosts

  # The core tools' kinds this ui lists (the toolkit's); a plugin's join them as it loads
  Anfs::CoreKinds.register("packages", "sources")

  opts[:store] = Anfs::Store.new
  opts[:hub] = Anfs::Hub.new
  opts[:rpc] = Anfs::RPC.new
  opts[:jobs] = Anfs::Jobs.new(hub: opts[:hub])
  # The installed common tools' pages and kinds (ANFS_FLEET_PLUGINS, pcm's plugins: fleet.plugin)
  opts[:plugins] = Anfs::Plugins.new(reloader: defined?(Unreloader) ? Unreloader : nil)
  opts[:nodes] = Fleet::Nodes.new(rpc: opts[:rpc])
  # Where this ui is on the tailnet (tsm serve list): Home's "Open on your phone"
  opts[:tailnet] = Anfs::Tailnet.new(rpc: opts[:rpc], hub: opts[:hub])
  opts[:stale] = Anfs::Stale.new
  opts[:restart] = Anfs::Restart.new(rpc: opts[:rpc])

  symbol_matcher(:node, /(#{Fleet::Nodes::NAME})/)
  symbol_matcher(:row, /(#{Anfs::ROW_SUBJECT})/)
  symbol_matcher(:row_verb, %r{(#{Anfs::ROW_SUBJECT})/(#{Anfs::ROW_VERB})})

  # A command's page, from its row and Home: under Home
  Views::JobPanel.list = ["Home", "/"]

  opts[:plugins].mount(self)

  route do |r|
    check_host_authorization!
    plugins.refresh
    kit_routes(r)

    r.root { page("Home", "home") }
    r.on "nodes" do
      # read when the page is (the fleet's clone changes by a command, not an event): no page updates
      r.get(true) { layout("Nodes", "nodes", Views::Nodes.new(result: nodes.list), updates: false) }
      r.get(:node) { |name| layout(name, "node", Views::Node.new(name:, result: nodes.show(name)), updates: false) }
    end
    r.get("commands", String) { |id| page("Command", "job:#{id}") }

    # A plugin's pages, else a kind's
    r.on String do |key|
      next plugin_route(r, *plugins.at(key)) if plugins.at(key)
      next unless (kind = Anfs::KINDS[key])

      r.get(true) { page(kind.label, key) }
      kind_writes(r, kind)
    end
  end

  def nodes = opts[:nodes]
  def tailnet = opts[:tailnet]

  def layout(title, show, content, updates: true)
    nav = Views::PluginNav.new(plugins:, path: request.path)
    Views::Layout.new(title:, show:, nonce: page_nonce, content:, nav:, query: request.query_string,
                      stale: stale_banner, updates:)
  end

  # What a page follows (the page updates): Home, a kind's panel, a command, a plugin's page
  def watch(show, params = {})
    case show
    when "home" then Anfs::UIKit::Watch.new("home", [*Anfs::KINDS.keys, Anfs::Tailnet::KEY, *plugins.map(&:key)],
                                            -> { home })
    when /\Ajob:(\h+)\z/ then watch_job(show, Regexp.last_match(1))
    when /\Aplugin:([a-z0-9-]+)\z/ then watch_plugin(show, Regexp.last_match(1))
    else watch_kind(Anfs::KINDS[show], params)
    end
  end

  private

  def page(title, show)
    return unless (watch = watch(show, request.GET))

    content = watch.content.call
    if (kind = Anfs::KINDS[show])
      content = Views::KindPage.new(kind:, panel: content, query: request.params["q"].to_s)
    end
    layout(title, show, content)
  end

  def home
    tiles = Anfs::TelemetryStatus.from_env(opts.fetch(:env, ENV)).tiles
    Views::Home.new(store:, fleet: nodes.fleet, plugin_failures: plugins.failures, tailnet: tailnet.current,
                    hosts: opts.fetch(:hosts, HOSTS), tiles:)
  end

  def watch_job(show, id)
    Anfs::UIKit::Watch.new("job-#{id}", [show], -> { Views::JobPanel.new(job: jobs[id]) }) if jobs[id]
  end

  def watch_kind(kind, params)
    return unless kind

    latest = -> { jobs.latest(kind.key) if may_act? }
    Anfs::UIKit::Watch.new("panel-#{kind.key}", [kind.key],
                           -> { Views::Panel.new(kind:, snapshot: store[kind.key], jobs: latest.call, params:) })
  end
end
