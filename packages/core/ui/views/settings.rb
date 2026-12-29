# frozen_string_literal: true

module Views
  module Settings
    # Core's Settings page (anfs-x3638): About and Software Update as iOS Settings groups them
    # (Views::SettingsGroup), each row from anfs updates show. A switch is a form of its own (POST
    # /settings/updates/<key>, value=), sent at once by settings--toggle, or with its Save button
    # without script; Status's buttons are forms too (Check now, Install now, Tonight, Cancel).
    class Page < Phlex::HTML
      include Views::Clock

      HINTS = { download_on: "Fetched before you install", download_off: "Fetched when you install",
                notify_on: "When a set is ready and when an upgrade ends", notify_off: "Only when an upgrade fails",
                check_off: "Off: Check now looks" }.freeze

      # update: Anfs::Updates.read's Result (its rows an Anfs::Updates::State); version: anfs
      # version show's; check: SettingsUi.check of the last Check now (nil: none since the ui
      # started); jobs: the plugin's latest job per subject (a key, check, tonight, cancel); run:
      # SettingsUi::Run of Install now, or nil; may_act: the viewer; csrf: the session's token
      def initialize(update:, version:, check:, jobs:, run:, may_act:, csrf:, now: Time.now)
        @update = update
        @version = version
        @check = check
        @jobs = jobs
        @run = run
        @may_act = may_act
        @csrf = csrf
        @now = now
      end

      def view_template
        section(id: "settings", class: "panel mx-auto w-full max-w-2xl") do
          header(class: "page-head") { h1 { "Settings" } }
          render Views::PluginFlash.new
          next unreadable unless @update.ok?

          read_only unless @may_act
          div(class: "mt-4 flex flex-col gap-6") do
            about
            software_update
          end
        end
      end

      private

      def state = @update.rows

      def unreadable
        render RubyUI::Alert.new(variant: :destructive, class: "mt-4") do
          render(RubyUI::AlertTitle.new) { "This host's update settings could not be read" }
          render(RubyUI::AlertDescription.new(class: "text-sm")) { @update.error.to_s }
        end
      end

      def read_only
        p(class: "settings-read-only mt-2 text-sm text-muted-foreground") do
          "Only this computer (or a tailnet login the writers list) changes these settings."
        end
      end

      # About ------------------------------------------------------------------------------------

      def about
        render SettingsGroup.new(title: "About", id: "about") do |g|
          g.row("anfs", id: "anfs", hint: channel_hint) do
            g.value("#{release} · #{channel}")
          end
          g.row("Host", id: "host") { g.value(state.host.to_s) }
        end
      end

      def release
        rows = @version.rows if @version.ok?
        fields = rows.respond_to?(:to_h) ? rows.to_h.transform_keys(&:to_s) : {}
        fields["release"] || fields["version"] || "unknown"
      end

      # stable: a release's tag; edge: main (the development branch), also while it waits to leave
      def channel = state.on?(:development) || state.leaves_main.to_s == "true" ? "edge" : "stable"

      def channel_hint
        return "Homebrew's: its formula follows releases" if state.layer(:development) == "brew"

        state.ref.to_s.empty? ? nil : "Runs #{state.ref}"
      end

      # Software Update ---------------------------------------------------------------------------

      def software_update
        render SettingsGroup.new(title: "Software Update", id: "software-update",
                                 footer: "anfs, the packages it installed and the software they brought. " \
                                         "The timer (anfs/updates) checks; nothing installs unless you say, " \
                                         "or Install automatically does it tonight.") do |group|
          status(group)
          found
          automatic(group)
          download = state.on?(:download)
          toggle(group, "download", "Download ahead", checked: download,
                                                      hint: HINTS[download ? :download_on : :download_off])
          toggle(group, "install", "Install automatically (tonight)",
                 checked: state.install.to_s == "tonight", on: "tonight", off: "ask", hint: install_hint)
          quiet_hours
          toggle(group, "notify", "Notify me", checked: state.on?(:notify),
                                               hint: state.on?(:notify) ? HINTS[:notify_on] : HINTS[:notify_off])
          toggle(group, "development", "Development branch (main)", checked: state.on?(:development),
                                                                    hint: development_hint,
                                                                    disabled: state.layer(:development) == "brew")
        end
      end

      # Automatic updates: on is a daily check (the default; hourly or weekly set in a terminal stay),
      # off is never
      def automatic(group)
        off = state.check.to_s == "never"
        toggle(group, "check", "Automatic updates", checked: !off, on: "daily", off: "never",
                                                    hint: off ? HINTS[:check_off] : "Checks #{state.check}")
      end

      def install_hint
        return "Off: it asks (Install now, or Tonight)" unless state.install.to_s == "tonight"

        from, till = SettingsUi.window_span(state.window)
        "A new set installs between #{from} and #{till}, never at once"
      end

      def development_hint
        return "anfs is Homebrew's: its formula follows releases" if state.layer(:development) == "brew"
        return "Follows main: each commit as it lands" if state.on?(:development)
        return "Leaves main at the next release" if state.leaves_main.to_s == "true"

        "Releases only: its checkout at a release's tag"
      end

      # Status: what is ready, scheduled or running, and its buttons -------------------------------

      def status(group)
        group.row("Status", id: "status", hint: -> { status_text }, error: status_error, **following) do
          status_buttons
        end
      end

      def following
        return {} unless @run&.running?

        { data: { controller: "restart", restart_boot_value: Anfs::UIKit.boot,
                  restart_url_value: SettingsUi.path("upgrade"), restart_wait_value: SettingsUi::RUN_WAIT,
                  restart_late_value: SettingsUi::RUN_LATE } }
      end

      # The Status row's line (written here: its times are the viewer's, Views::Clock)
      def status_text
        return plain("Installing… this page reloads when it is done") if @run&.running?
        return plain("Checking…") if @check&.running?
        return at("Installs tonight, from ", state.scheduled) if state.scheduled?
        return plain(ready_text) if state.ready?
        return plain("Up to date · not checked yet") if state.checked.to_s.empty?

        at("Up to date · checked ", state.checked)
      end

      def ready_text
        return "anfs #{@check.available} is available" if @check&.available
        return "anfs #{state.available} is available" unless state.available.to_s.empty?

        state.ready.to_i == 1 ? "An update is ready" : "#{state.ready} updates are ready"
      end

      # What the page says is wrong, most urgent first: the updater missing, a command that failed,
      # the last upgrade's failure, a host put off three nights or more
      def status_error
        refused = @check&.refused
        return refused["detail"].to_s.sub(/\A./, &:upcase) if refused

        failed = %w[check tonight cancel].lazy.filter_map { SettingsUi.error(@jobs[it]) }.first
        return failed if failed
        return "Install now did not start: #{@run.error}" if @run && @run.status == "failed" && @run.error
        return last_failed if %w[failed rolled-back].include?(state.last.to_s)

        put_off
      end

      def last_failed
        "The last upgrade #{state.last == "failed" ? "failed" : "was rolled back"} (#{state.last_at}): " \
          "anfs updates show and its log say why"
      end

      def put_off
        count = state.put_off.to_i
        return if count < 3

        "Put off #{count} nights: the host was busy in quiet hours (its agents at work). " \
          "Install now waits for them, or stop them first"
      end

      def status_buttons
        return unless @may_act
        return if @run&.running?

        if state.scheduled?
          post("upgrade/cancel", "Cancel", variant: :outline)
        elsif state.ready?
          post("upgrade", "Install now", variant: :primary)
          post("upgrade/tonight", "Tonight", variant: :outline)
        end
        post("upgrade/check", "Check now", variant: :ghost, disabled: @check&.running?)
      end

      # What the last Check now found (since the ui started): its rows, folded
      def found
        return unless @check && !@check.running? && @check.rows.any?

        div(id: "setting-found", class: "px-4 py-2.5 text-sm") do
          details do
            summary(class: "cursor-pointer text-muted-foreground") do
              "What the check found (#{@check.rows.size})"
            end
            ul(class: "mt-2 flex flex-col gap-1") { @check.rows.each { found_row(it) } }
          end
        end
      end

      def found_row(row)
        li(class: "flex flex-wrap gap-x-2 text-xs") do
          code(class: "font-medium") { row["item"].to_s }
          span(class: row["status"] == "refused" ? "text-destructive" : "text-muted-foreground") do
            "#{row["change"]} · #{row["status"]}"
          end
          span(class: "min-w-0 basis-full text-muted-foreground sm:basis-auto") { row["detail"].to_s }
        end
      end

      # A switch's row ------------------------------------------------------------------------------

      def toggle(group, key, label, checked:, hint:, on: "true", off: "false", disabled: false)
        input = "updates-#{key}"
        job = @jobs[key]
        # while its command runs, the switch says what was asked (the page is drawn again as it starts)
        pending = SettingsUi.pending(job)
        checked = pending == on unless pending.nil?
        form(method: "post", action: SettingsUi.path("updates/#{key}"), class: "m-0",
             data: { controller: "settings--toggle", action: "turbo:submit-end->settings--toggle#ended" }) do
          csrf
          group.row(label, id: key, input:, hint: job&.running? ? "Saving…" : hint, error: SettingsUi.error(job)) do
            group.switch(name: "value", id: input, checked:, disabled: disabled || !@may_act,
                         checked_value: on, unchecked_value: off, data: { action: "settings--toggle#save" })
            noscript { save }
          end
        end
      end

      # Quiet hours: the window an upgrade may run in, the host's to set (03:00 for two hours, the
      # default); its row opens into the two times
      def quiet_hours
        job = @jobs["window"]
        from, till = SettingsUi.window_span(SettingsUi.pending(job) || state.window)
        details(id: "setting-window", class: "settings-window group") do
          summary(class: "#{SettingsGroup::ROW} cursor-pointer list-none [&::-webkit-details-marker]:hidden") do
            div(class: "min-w-0 flex-1") do
              p(class: "m-0 text-sm font-medium") { "Quiet hours" }
              p(class: "settings-hint m-0 mt-0.5 text-xs text-muted-foreground") do
                job&.running? ? "Saving…" : "When an upgrade may run: Tonight, or Install automatically"
              end
              p(class: "settings-error m-0 mt-0.5 text-xs text-destructive empty:hidden", role: "alert") do
                SettingsUi.error(job).to_s
              end
            end
            span(class: "settings-value text-sm text-muted-foreground tabular-nums") { "#{from}–#{till}" }
            span(class: "text-muted-foreground transition-transform group-open:rotate-90", aria_hidden: "true") { "›" }
          end
          window_form(from, till)
        end
      end

      def window_form(from, till)
        form(method: "post", action: SettingsUi.path("updates/window"),
             class: "flex flex-wrap items-end gap-3 px-4 pt-1 pb-3") do
          csrf
          time_field("window-from", "from", "From", from)
          time_field("window-until", "until", "Until", till)
          div(class: "flex gap-2") do
            render(RubyUI::Button.new(type: :submit, size: :sm, disabled: !@may_act)) { "Save" }
            render RubyUI::Button.new(type: :submit, size: :sm, variant: :ghost, name: "default", value: "1",
                                      disabled: !@may_act) { "Default (03:00, two hours)" }
          end
        end
      end

      def time_field(id, name, label_text, value)
        div(class: "flex flex-col gap-1") do
          label(for: id, class: "text-xs text-muted-foreground") { label_text }
          render RubyUI::Input.new(type: :time, id:, name:, value:, required: name == "from", disabled: !@may_act,
                                   class: "h-9 w-32")
        end
      end

      # Parts -----------------------------------------------------------------------------------------

      def csrf = input(type: "hidden", name: "_csrf", value: @csrf)

      def save = render(RubyUI::Button.new(type: :submit, size: :sm, variant: :outline)) { "Save" }

      def post(rest, label, variant:, disabled: false)
        form(method: "post", action: SettingsUi.path(rest), class: "m-0") do
          csrf
          render(RubyUI::Button.new(type: :submit, variant:, size: :sm, disabled:)) { label }
        end
      end

      # Words, then an ISO time as the viewer's (Views::Clock: the day in words)
      def at(words, iso)
        plain words
        clock(Time.iso8601(iso.to_s), style: :day, now: @now)
      rescue ArgumentError
        plain iso.to_s
      end
    end
  end
end
