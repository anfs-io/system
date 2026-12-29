# frozen_string_literal: true

# Core's Settings (anfs-x3638, anfs-0ha10: core adds plugins for what it owns, the host's updates
# among them): the host's page, phone first as iOS Settings. About (anfs's version, stable or edge,
# the host) and Software Update (Status with Check now and what the check found; Automatic updates,
# Download ahead, Install automatically, Quiet hours, Notify me, Development branch). It only calls
# the CLI through the toolkit API (CLI first): anfs updates show (read) for every row, anfs updates
# set for a row's change, anfs upgrade for Check now (-n --fetch), Tonight and Cancel, each the ui's
# job (plugin_act: same origin, the session's CSRF token, a viewer who may act); Install now is
# anfs upgrade -y as a detached call (anfs.call.create), the page following it until the ui answers
# again. Every form is a POST the server answers without script too (Settings again); with it, a
# switch posts at once (public/index.js, settings--toggle). The banner on every page and the logo's dot are the
# ui's (Anfs::Updates, Views::UpdateBanner), reading through this plugin's read.
require_relative "lib/settings_ui"

Anfs::Plugin.define("settings", label: "Settings") do
  nav "Settings", "/settings", section: :toolkit, icon: SettingsUi::ICON

  matcher :setting, /(#{SettingsUi::KEYS.join("|")})/
  matcher :upgrade_verb, /(#{SettingsUi::VERBS.join("|")})/

  routes do |r|
    r.is do
      r.get do
        update = Anfs::Updates.read(plugin)
        version = plugin.read("anfs.version.show")
        latest = jobs.latest(plugin.key)
        plugin_page("Settings", Views::Settings::Page.new(
                                  update:, version:, check: SettingsUi.check(latest["check"]), jobs: latest,
                                  run: SettingsUi.run(opts[:rpc]), may_act: may_act?, csrf: csrf_token
                                ))
      end
    end

    # A row's change: anfs updates set KEY=VALUE, as a job
    r.post("updates", :setting) { |key| SettingsUi.answer(self, r, plugin_act("set", key)) }

    r.on "upgrade" do
      r.is do
        # The detached run's state, for the page's poll (the restart controller: another boot, or
        # the run no longer running, and the page reloads)
        r.get do
          response["content-type"] = "application/json"
          response["cache-control"] = "no-store"
          JSON.generate(boot: Anfs::UIKit.boot, status: SettingsUi.run(opts[:rpc])&.status)
        end
        # Install now
        r.post do
          refuse(403) unless may_act? && same_origin?
          check_csrf!
          SettingsUi.install!(opts[:rpc])
          r.redirect(SettingsUi.path, 303)
        end
      end
      # Later: this browser puts the ready set off until another one is ready
      r.post "later" do
        check_csrf!
        state = Anfs::Updates.read(plugin).rows
        if state.is_a?(Anfs::Updates::State)
          response.set_cookie(Anfs::Updates::LATER_COOKIE, value: state.set_id, path: "/", same_site: :lax,
                                                           max_age: Anfs::Updates::LATER_AGE, httponly: true)
        end
        r.redirect(SettingsUi.back(r.params), 303)
      end
      # Check now, Tonight, Cancel: anfs upgrade's, as jobs; Settings again (the banner sends them too)
      r.post(:upgrade_verb) do |verb|
        plugin_act(verb, verb)
        response.headers.delete("content-type")
        r.redirect(SettingsUi.path, 303)
      end
    end
  end

  action("set") do |params, anfs|
    assignment = SettingsUi.assignment(params["subject"], params)
    anfs.call("anfs.updates.update", assignment: [assignment]) if assignment
  end
  action("check") { |_, anfs| anfs.call("anfs.upgrade", dry_run: true, fetch: true) }
  action("tonight") { |_, anfs| anfs.call("anfs.upgrade", tonight: true) }
  action("cancel") { |_, anfs| anfs.call("anfs.upgrade", cancel: true) }
end
