# frozen_string_literal: true

# The app's side of a ui plugin (lib/anfs/plugin.rb): its routes under its prefix, its pages in the
# layout, its actions as jobs. Included in App; a plugin's routes block runs in the app, so these
# are what it calls (plugin, plugin_page) besides Roda's request.
module PluginRoutes
  # The plugin whose routes this request is in
  attr_reader :plugin

  # A plugin's page: its content in the layout, refreshed when a command run from it ends
  def plugin_page(title, content) = layout(title, plugin.key, content)

  private

  # Its routes, under its prefix (inside the host check), or a branch's under the branch's (block:
  # Plugins#at's); POST <prefix>/action runs an action, under its own prefix only
  def plugin_route(route, plugin, block = plugin.routes_block)
    @plugin = plugin
    route.post("action") { plugin_act(plugin, route.params) } if block.equal?(plugin.routes_block)
    instance_exec(route, &block) if block
    nil
  end

  # A plugin's page has no part to render: a change is a refresh of the whole page (EventStream)
  def watch_plugin(show, name) = (App::Watch.new(nil, [show], nil) if plugins[name])

  # Runs a plugin's action as a job, as a row's: same origin, and local unless remote actions are
  # allowed; the plugin says the argv (nil refuses: 422). Answers with the job, for the page to say
  # (a Turbo Stream into #plugin-flash); the page is refreshed when it ends.
  def plugin_act(plugin, params)
    refuse(403) unless may_act? && same_origin?
    refuse(422) unless (argv = plugin.command(params["verb"], params))

    job = jobs.command(owner: plugin, verb: params["verb"].to_s, subject: params["subject"].to_s, argv:)
    response["content-type"] = App::TURBO_STREAM
    Views::Stream.new(target: "plugin-flash", content: Views::PluginFlash.new(job:, argv:))
  end
end
