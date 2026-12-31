# frozen_string_literal: true

module Anfs
  # The app's side of a ui plugin (lib/anfs/plugin.rb): its routes under its prefix, its pages in the
  # layout, its writes as jobs. In every app on the toolkit (the anfs_ui_kit Roda plugin includes
  # it); a plugin's routes block runs in the app, so these are what it calls (plugin, plugin_page,
  # plugin_act) besides Roda's request and the paths it defined (item_path: Roda's path plugin).
  module PluginRoutes
    # The plugin whose routes this request is in
    attr_reader :plugin

    # A plugin's page: its content in the layout, refreshed when a command run from it ends
    def plugin_page(title, content) = layout(title, plugin.key, content)

    # A write on one of its resources, as a job: the route maps the request (PATCH /items/:id with
    # state=done) onto one of the plugin's actions, verb, and the resource it is on, subject. Same
    # origin, the session's CSRF token (route_csrf: X-CSRF-Token, or _csrf), and local unless remote
    # actions are allowed: else 403. The action's block gets the request's params with subject, and
    # says the request (its typed call; nil refuses: 422). Answers with the job, for the page to say
    # (a Turbo Stream into #plugin-flash); the page is refreshed when it ends.
    # given: params the route knows from the path (dsm: the page's store), over the request's. With
    # a block, the block answers instead of the flash: it gets the job (nil when one is already
    # running for the subject) and the request (agm's Launch agent: its dialog follows the job).
    def plugin_act(verb, subject, given = {})
      refuse(403) unless may_act? && same_origin?
      check_csrf!
      subject = subject.to_s
      refuse(422) unless (call = plugin.action_call(verb, request.params.merge(given, "subject" => subject)))

      job = start_action(verb, subject, call)
      block_given? ? yield(job, call) : flash(job, call)
    end

    # A job of this plugin's, by its id, for its subject: nil for another's (a page following a
    # write it started)
    def plugin_job(id, subject)
      job = jobs[id.to_s]
      job if job && job.key == plugin.key && job.subject == subject.to_s
    end

    private

    def start_action(verb, subject, call) = jobs.start_call(owner: plugin, verb: verb.to_s, subject:, request: call)

    def flash(job, call)
      response["content-type"] = Anfs::UIKit::TURBO_STREAM
      Views::PageUpdate.new(target: "plugin-flash", content: Views::PluginFlash.new(job:, request: call))
    end

    # Its routes, under its prefix (inside the host check), or a branch's under the branch's (block:
    # Plugins#at's)
    def plugin_route(route, plugin, block = plugin.routes_block)
      @plugin = plugin
      instance_exec(route, &block) if block
      nil
    end
  end
end
