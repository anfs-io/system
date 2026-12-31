# frozen_string_literal: true

require_relative "../lib/agm_ui"
require_relative "harnesses"

module Views
  # A space's agents for a person with no terminal (rugby, anfs-0pksx): on the space's page a
  # Launch agent button and dialog (agm harness check: the ready harnesses to choose from, the
  # others with what to do), and its sessions (agm session list); a session's page (agm session
  # show, its screen from agm session logs, refreshed; a message box sending agm session send
  # --typed; Stop, agm session remove; Open in Terminal, agm session open). Every write is a job
  # of the ui's (plugin_act); nothing here decides what agm decides.
  module Sessions
    TERM = "text-muted-foreground"
    # The Turbo frames: a space's sessions, the dialog's choices, a session's screen
    LIST = "agm-sessions"
    LAUNCH = "agm-launch"
    # The Start under way, inside the dialog's frame: read again every STARTING_EVERY seconds
    STARTING = "agm-starting"
    STARTING_EVERY = 1
    SCREEN = "agm-screen"
    # How often a list and a screen are read again (seconds)
    LIST_EVERY = 5
    SCREEN_EVERY = 3

    # What the pages share: the paths, a status in plain words, a harness's name as people write it
    module Parts
      include Views::Harnesses::Parts

      def self.included(base)
        super
        base.register_element :turbo_frame
      end

      def state(status)
        word, tone = AgmUi.state(status)
        render Views::Badge.new(word, tone:, title: status.to_s)
      end

      def harness_title(name, titles) = titles.fetch(name.to_s, name.to_s)

      # Agent 2: its number in its space (its friendly name's last part)
      def agent_label(session) = "Agent #{session.session.to_s.split("/").last}"

      def refreshing_frame(id, src, every, **attrs, &)
        turbo_frame(id:, src:, data: { controller: "harnesses--refresh", harnesses__refresh_every_value: every,
                                       agm_refresh: true }, **attrs, &)
      end
    end

    # On a space's page: what an agent is, the Launch agent button and its dialog, the space's
    # sessions (a frame read again every LIST_EVERY seconds)
    class SpaceSection < Phlex::HTML
      include Parts

      def initialize(space:)
        @space = space
      end

      def view_template
        div(class: "agm-agents flex min-w-0 flex-col gap-3 text-sm", data: { controller: "harnesses--launch" }) do
          div(class: "flex flex-wrap items-center justify-between gap-3") do
            p(class: "m-0 #{TERM}") do
              "An agent is an AI assistant that works in this space. Start one, then talk to it here."
            end
            render RubyUI::Button.new(type: :button, variant: :primary, class: "agm-launch min-h-10 max-sm:min-h-11",
                                      data: { action: "harnesses--launch#open" }) { "Launch agent" }
          end
          dialog_box
          refreshing_frame(LIST, AgmUi::Paths.space_sessions(@space), LIST_EVERY) do
            p(class: "m-0 #{TERM}") { "Looking for agents…" }
          end
          render Views::PluginFlash.new
        end
      end

      private

      def dialog_box
        dialog(class: "agm-dialog m-auto w-[min(32rem,calc(100vw-2rem))] rounded-lg border border-border " \
                      "bg-background p-0 text-foreground shadow-lg backdrop:bg-black/40",
               aria_labelledby: "agm-launch-title", data: { harnesses__launch_target: "dialog" }) do
          div(class: "flex flex-col gap-4 p-5") do
            div(class: "flex items-start justify-between gap-3") do
              div do
                h2(id: "agm-launch-title", class: "m-0 text-base font-semibold") { "Launch an agent" }
                p(class: "m-0 mt-1 #{TERM}") { "It starts in this space and keeps working when you close this page." }
              end
              render RubyUI::Button.new(type: :button, variant: :ghost, size: :sm, aria_label: "Close",
                                        data: { action: "harnesses--launch#close" }) { "✕" }
            end
            turbo_frame(id: LAUNCH, src: AgmUi::Paths.launch(@space), loading: "lazy") do
              p(class: "m-0 #{TERM}") { "Checking which agents are ready…" }
            end
          end
        end
      end
    end

    # The dialog's choices (agm harness check): the ready ones to pick, the first chosen; each
    # installed one that is not, with what to do (Sign in, where agm can); those not installed
    class Launch < Phlex::HTML
      include Parts

      FORM = "agm-launch-form"

      def initialize(space:, result:)
        @space = space
        @result = result
        @rows = AgmUi.readiness(result)
      end

      def view_template
        turbo_frame(id: LAUNCH) do
          next failure(@result, "agm harness check") unless @result&.ok?

          ready = @rows.select(&:ready?)
          waiting = @rows.select { it.installed? && !it.ready? }
          absent = @rows.reject(&:installed?)
          div(class: "flex flex-col gap-4") do
            choices(ready)
            waiting.each { not_ready(it) }
            if absent.any?
              p(class: "m-0 text-xs #{TERM}") { "Not installed on this computer: #{absent.map(&:label).join(", ")}" }
            end
            start(ready)
          end
        end
      end

      private

      def choices(ready)
        if ready.empty?
          p(class: "agm-none m-0") { "No agent is ready to start yet. See below for what to do." }
          return
        end
        fieldset(class: "m-0 flex flex-col gap-2 border-0 p-0") do
          legend(class: "mb-2 font-medium") { "Choose an agent" }
          ready.each_with_index do |row, index|
            label(class: "agm-choice flex cursor-pointer items-start gap-3 rounded-md border border-border p-3 " \
                         "hover:bg-accent has-[:checked]:border-primary", data: { harness: row.harness }) do
              input(type: "radio", name: "harness", value: row.harness, form: FORM, checked: index.zero?,
                    class: "mt-1")
              span(class: "flex flex-col") do
                span(class: "font-medium") { row.label }
                span(class: "text-xs #{TERM}") { row.detail.to_s }
              end
            end
            remote_control(row)
          end
        end
      end

      # Remote Control, for a harness that declares it (agm harness check's remote_control): its
      # box, ticked when agm would turn it on (the session would take the space's coordinator),
      # the harness's words for it, and the name it goes by
      def remote_control(row)
        return unless row.remote_control?

        id = "agm-remote-control-#{row.harness}"
        div(class: "agm-remote-control -mt-1 ml-7 flex flex-col gap-1", data: { harness: row.harness }) do
          label(for: id, class: "flex min-h-9 cursor-pointer items-center gap-2 text-sm") do
            input(type: "checkbox", id:, name: "remote_control[]", value: row.harness, form: FORM,
                  checked: row.remote_control_default?, aria_describedby: "#{id}-help")
            span { row.remote_control_title.to_s.empty? ? "Remote Control" : row.remote_control_title }
          end
          p(id: "#{id}-help", class: "m-0 text-xs #{TERM}") do
            plain row.remote_control_help.to_s
            plain " It is called #{row.remote_control_name} there." unless row.remote_control_name.to_s.empty?
          end
        end
      end

      def not_ready(row)
        div(class: "agm-not-ready flex flex-col gap-2 rounded-md border border-dashed border-border p-3",
            data: { harness: row.harness, status: row.status }) do
          span(class: "font-medium") { row.label }
          span(class: "text-sm") { row.detail.to_s }
          if row.login?
            form(method: "post", action: AgmUi::Paths.login(row.harness), class: "m-0") do
              render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm,
                                        class: "min-h-9 max-sm:min-h-11") do
                "Sign in to #{row.label}"
              end
            end
            span(class: "text-xs #{TERM}") do
              "A window opens and takes you to your browser to sign in. Come back here when it says Done."
            end
          elsif !row.fix.to_s.empty?
            span(class: "text-xs #{TERM}") { "Ask whoever looks after this computer to run: #{row.fix}" }
          end
        end
      end

      def start(ready)
        form(id: FORM, method: "post", action: AgmUi::Paths.space_sessions(@space),
             class: "m-0 flex justify-end gap-2", data: { action: "turbo:submit-end->harnesses--launch#submitted" }) do
          render RubyUI::Button.new(type: :button, variant: :outline, data: { action: "harnesses--launch#close" }) { "Cancel" }
          render RubyUI::Button.new(type: :submit, variant: :primary, disabled: ready.empty?, class: "agm-start",
                                    data: { turbo_submits_with: "Starting…" }) { "Start" }
        end
      end
    end

    # Start's answer, in place of the dialog's choices: the job under way (a frame Launching fills,
    # read again until it ends); data-choices, the choices' path, which the dialog loads again when it
    # opens after the Start has ended (launch_controller.js). No job: none could be started.
    class Starting < Phlex::HTML
      include Parts

      def initialize(space:, job:, call:)
        @space = space
        @job = job
        @call = call
      end

      def view_template
        turbo_frame(id: LAUNCH, data: { choices: AgmUi::Paths.launch(@space) }) do
          next not_started unless @job

          turbo_frame(id: STARTING, src: AgmUi::Paths.launching(@space, @job.id)) do
            render Launching::Running.new(harness: @call&.params&.dig("harness"))
          end
        end
      end

      private

      def not_started
        div(class: "agm-start-failed flex flex-col gap-3", data: { launch_state: "ended" }) do
          render RubyUI::Alert.new(variant: :destructive) do
            render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { "The agent did not start" }
            render(RubyUI::AlertDescription.new { "The ui could not start it. Try again." })
          end
          render Launching::Again.new(space: @space)
        end
      end
    end

    # A Start under way (the frame Starting holds, read again every STARTING_EVERY seconds): starting,
    # with its last line; then, once it has worked, the session's page (opened: launching_controller.js)
    # or, while the list does not show it yet, that it started; or why it did not start, with its
    # output's last lines, Try again and its command's page
    class Launching < Phlex::HTML
      include Parts

      # How many of its output's last lines a failed Start shows
      LINES = 6

      def initialize(space:, job:, session: nil, titles: {})
        @space = space
        @job = job
        @session = session
        @titles = titles
      end

      def view_template
        turbo_frame(id: STARTING) do
          if @job.running? then render Running.new(harness:, line: Array(@job.output).last, every: STARTING_EVERY)
          elsif @job.status == "ok" then started
          else failed
          end
        end
      end

      private

      # The harness it starts, as people write it
      def harness
        name = @job.request&.params&.dig("harness")
        harness_title(name, @titles) if name
      end

      def started
        if @session
          path = AgmUi::Paths.session(@space, @session.name)
          opens = { launch_state: "ended", controller: "harnesses--launching", harnesses__launching_url_value: path }
          div(class: "agm-started flex flex-col gap-2", role: "status", data: opens) do
            p(class: "m-0 font-medium") { "#{agent_label(@session)} started: opening its page…" }
            a(href: path, data: { turbo_frame: "_top" }, class: "text-sm underline") { "Open it" }
          end
        else
          div(class: "agm-started flex flex-col gap-3", role: "status", data: { launch_state: "ended" }) do
            p(class: "m-0 font-medium") { "Started. It shows in this space's agents in a moment." }
            div(class: "flex justify-end") do
              render RubyUI::Button.new(type: :button, variant: :primary,
                                        data: { action: "harnesses--launch#close" }) { "Close" }
            end
          end
        end
      end

      def failed
        div(class: "agm-start-failed flex flex-col gap-3", data: { launch_state: "ended" }) do
          render RubyUI::Alert.new(variant: :destructive) do
            render RubyUI::AlertTitle.new(class: "mb-1 font-semibold") { "#{harness || "The agent"} did not start" }
            render RubyUI::AlertDescription.new do
              lines = Array(@job.output).last(LINES)
              if lines.empty?
                plain "It ended with an error, and said nothing."
              else
                pre(class: "m-0 max-h-48 overflow-auto whitespace-pre-wrap break-words text-xs") { lines.join("\n") }
              end
            end
          end
          render Again.new(space: @space, job: @job)
        end
      end

      # Starting… with a spinner, and what it said last
      class Running < Phlex::HTML
        def initialize(harness:, line: nil, every: nil)
          @harness = harness
          @line = line
          @every = every
        end

        def view_template
          data = { launch_state: "running" }
          data.merge!(controller: "harnesses--launching", harnesses__launching_every_value: @every) if @every
          div(class: "agm-starting flex items-start gap-3", role: "status", aria_live: "polite", data:) do
            span(class: "agm-spinner mt-0.5 size-4 shrink-0 animate-spin rounded-full border-2 border-border " \
                        "border-t-primary", aria_hidden: "true")
            div(class: "flex min-w-0 flex-col gap-1") do
              p(class: "m-0 font-medium") { @harness ? "Starting #{@harness}…" : "Starting the agent…" }
              p(class: "m-0 truncate text-xs #{TERM}") { @line.to_s.empty? ? "This takes a few seconds." : @line }
            end
          end
        end
      end

      # Try again (the dialog's choices, in its frame), the command's output, Close
      class Again < Phlex::HTML
        def initialize(space:, job: nil)
          @space = space
          @job = job
        end

        def view_template
          div(class: "flex flex-wrap items-center justify-end gap-2") do
            if @job
              a(href: AgmUi::Paths.command(@job.id), data: { turbo_frame: "_top" },
                class: "mr-auto text-sm underline") { "See its output" }
            end
            render RubyUI::Button.new(type: :button, variant: :outline, data: { action: "harnesses--launch#close" }) do
              "Close"
            end
            render RubyUI::Link.new(href: AgmUi::Paths.launch(@space), variant: :primary,
                                    data: { turbo_frame: LAUNCH }) { "Try again" }
          end
        end
      end
    end

    # A space's sessions (the frame's content): each a link to its page, its agent, its status in
    # plain words, how long it has run; none, what to do
    class List < Phlex::HTML
      include Parts

      # A session agm did not start (agm session list's host terminal): its name and where it is joined
      TERMINAL = "Agent started in a terminal"
      TERMINAL_HINT = "It runs in the terminal it was started in: talk to it there."

      def initialize(result:, sessions:, titles:, frame: true)
        @result = result
        @sessions = sessions
        @titles = titles
        @frame = frame
      end

      def view_template
        return turbo_frame(id: LIST) { body } if @frame

        body
      end

      private

      def body
        return failure(@result, "agm session list") unless @result&.ok?

        if @sessions.empty?
          p(class: "agm-empty m-0 #{TERM}") { "No agents are running here yet. Launch one to get started." }
          return
        end
        ul(class: "agm-sessions m-0 flex list-none flex-col gap-2 p-0") { @sessions.each { row(it) } }
      end

      # A session agm can join links to its page; one started in a terminal says where it is joined
      def row(session)
        li(class: "agm-session flex flex-wrap items-center gap-x-3 gap-y-1 rounded-md border border-border px-3 py-2",
           data: { session: session.name, host: session.host }) do
          if session.terminal?
            span(class: "font-medium", title: session.session.to_s) { TERMINAL }
          else
            a(href: AgmUi::Paths.session(session.space, session.name), data: { turbo_frame: "_top" },
              class: "font-medium underline-offset-2 hover:underline") { agent_label(session) }
          end
          span { harness_title(session.harness, @titles) }
          state(session.status)
          span(class: "text-xs #{TERM}") { "started #{session.age} ago" } unless session.age.to_s.empty?
          span(class: "text-xs #{TERM}") { "in #{session.space}" }
          span(class: "text-xs #{TERM}") { "the space's coordinator" } if session.coordinator?
          span(class: "agm-where w-full text-xs #{TERM}") { TERMINAL_HINT } if session.terminal?
        end
      end
    end

    # Every space's sessions (Admin's /sessions, an organisation's /<org>/sessions): the list, each
    # linked to its page
    class Page < Phlex::HTML
      include Parts

      ALL = "Every agent on this computer."

      def initialize(result:, sessions:, titles:, space:)
        @result = result
        @sessions = sessions
        @titles = titles
        @space = space
      end

      def view_template
        section(class: "panel agm-sessions-page flex max-w-4xl flex-col gap-4") do
          header(class: "page-head") do
            h1(class: "m-0 text-lg font-semibold") { "Agents" }
            p(class: "m-0 text-sm #{TERM}") do
              plain @space ? "The agents working in #{@space} and the spaces under it." : ALL
              plain " Launch one from a space's page."
            end
          end
          refreshing_frame(LIST, @space ? AgmUi::Paths.space_sessions(@space) : Anfs.place(nil, AgmUi::Paths::SESSIONS),
                           LIST_EVERY) do
            render List.new(result: @result, sessions: @sessions, titles: @titles, frame: false)
          end
        end
      end
    end

    # A session's page: its agent, status and start; Open in Terminal and Stop; its screen (a frame
    # read again every SCREEN_EVERY seconds, kept at its end while you read there); the message box
    class Show < Phlex::HTML
      include Parts

      def initialize(space:, name:, session:, titles:, result:)
        @space = space
        @name = name
        @session = session
        @titles = titles
        @result = result
      end

      def view_template
        section(class: "panel agm-session-page flex min-w-0 max-w-5xl flex-col gap-4", data: { session: @name }) do
          render Views::Crumbs.new(trail: [[@space, "/#{@space}"], ["Agents", AgmUi::Paths.space_sessions(@space)],
                                           [@session ? agent_label(@session) : @name, nil]])
          next gone unless @session

          head
          screen
          message
          render Views::PluginFlash.new
        end
      end

      private

      def path = AgmUi::Paths.session(@space, @name)

      def gone
        if @result && !@result.ok? && @result.exit_code != 1
          failure(@result, "agm session show")
        else
          div(class: "agm-gone flex flex-col gap-2") do
            p(class: "m-0") { "This agent is not running any more." }
            a(href: "/#{@space}", class: "underline") { "Back to #{@space}" }
          end
        end
      end

      def head
        header(class: "page-head flex flex-wrap items-start justify-between gap-3") do
          div(class: "flex flex-col gap-1") do
            h1(class: "m-0 text-lg font-semibold") do
              "#{agent_label(@session)} · #{harness_title(@session.harness, @titles)}"
            end
            p(class: "m-0 text-sm #{TERM}") do
              plain "Working in #{@space}"
              plain ", started #{@session.age} ago" unless @session.age.to_s.empty?
            end
            remote_control
          end
          div(class: "flex flex-wrap gap-2") do
            form(method: "post", action: "#{path}/terminal", class: "m-0") do
              render RubyUI::Button.new(type: :submit, variant: :outline,
                                        class: "agm-terminal min-h-10 max-sm:min-h-11",
                                        title: "agm session open #{@session.session}") { "Open in Terminal" }
            end
            form(method: "delete", action: path, class: "m-0",
                 data: { turbo_confirm: "Stop this agent? It stops working now. What it saved stays." }) do
              render RubyUI::Button.new(type: :submit, variant: :destructive,
                                        class: "agm-stop min-h-10 max-sm:min-h-11",
                                        title: "agm session remove #{@session.session}") { "Stop" }
            end
          end
        end
      end

      # Remote Control, when the session was started with it (agm session show's remote_control): the
      # name to find it by from a phone or the web
      def remote_control
        return unless @session.remote_control?

        p(class: "agm-remote m-0 text-sm", title: "Remote Control: #{@session.remote_control_name}") do
          plain "Remote Control is on: open it from your phone or the web as "
          strong { @session.remote_control_name }
        end
      end

      def screen
        div(class: "agm-screen-box h-[min(60vh,36rem)] min-h-64 overflow-auto rounded-md border border-border " \
                   "bg-muted/40",
            data: { controller: "harnesses--refresh", harnesses__refresh_every_value: SCREEN_EVERY,
                    harnesses__refresh_bottom_value: true }, aria_label: "What the agent shows", role: "log") do
          turbo_frame(id: SCREEN, src: "#{path}/screen", data: { harnesses__refresh_target: "frame" }) do
            p(class: "m-3 text-sm #{TERM}") { "Reading the agent's screen…" }
          end
        end
      end

      def message
        form(method: "post", action: "#{path}/messages", class: "agm-message m-0 flex flex-col gap-2",
             data: { controller: "harnesses--message", action: "turbo:submit-end->harnesses--message#sent" }) do
          label(for: "agm-text", class: "font-medium") { "Message the agent" }
          textarea(id: "agm-text", name: "text", rows: 3, required: true, maxlength: AgmUi::TEXT_MAX,
                   placeholder: "Ask it to do something, or answer its question…",
                   class: "w-full rounded-md border border-border bg-background p-2 text-sm",
                   data: { harnesses__message_target: "text", action: "keydown->harnesses--message#key" })
          div(class: "flex flex-wrap items-center justify-between gap-2") do
            span(class: "text-xs #{TERM}") do
              "It goes in when the agent is waiting for you. ⌘ Enter sends."
            end
            render RubyUI::Button.new(type: :submit, variant: :primary, class: "agm-send min-h-10 max-sm:min-h-11") { "Send" }
          end
        end
      end
    end

    # A session's screen (the frame's content): its status now (agm session show; none: it ended),
    # then agm session logs' text, as the agent shows it
    class Screen < Phlex::HTML
      include Parts

      def initialize(result:, session:)
        @result = result
        @session = session
      end

      def view_template
        turbo_frame(id: SCREEN) do
          div(class: "agm-screen-bar sticky top-0 flex items-center gap-2 border-b border-border bg-background/90 " \
                     "px-3 py-1.5 text-xs backdrop-blur") do
            if @session
              state(@session.status)
              span(class: TERM) { hint(@session) }
            else
              span(class: TERM) { "This agent is not running any more." }
            end
          end
          next failure(@result, "agm session logs") unless @result&.ok?

          text = @result.rows.to_s
          next p(class: "m-3 text-sm #{TERM}") { "Nothing on its screen yet." } if text.strip.empty?

          pre(class: "agm-screen m-0 whitespace-pre-wrap break-words p-3 font-mono text-xs leading-snug") { text }
        end
      end

      private

      def hint(session)
        case session.status.to_s
        when "starting" then starting(session)
        when "running" then "It is working. Your message goes in when it stops."
        when "idle" then "It has stopped and is waiting for you: send it a message below."
        when "blocked" then "It is asking you something. Answer it in the box below, or open it in Terminal."
        else ""
        end
      end

      # Its harness has not started yet (agm session show's status starting): what its screen says
      # last, the reason when it does not (a secret it waits on, its shell's error)
      def starting(session)
        why = session.why.to_s.strip
        text = "Its #{session.harness.to_s.empty? ? "harness" : session.harness} has not started yet."
        why.empty? ? text : "#{text} Its screen says: #{why}"
      end
    end
  end
end
