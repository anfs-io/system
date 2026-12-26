# frozen_string_literal: true

module Views
  # The banner under the top bar while the code on disk is not what is running (Anfs::Stale), with
  # its Restart (Anfs::Restart, anfs-zpilh): a form POST /restart, confirmed first, offered to a
  # viewer who may act (as a row's Reinstall is) when the toolkit API can run it. While the restart
  # runs, "Restarting…" and the restart controller, which polls GET /restart until another process
  # answers (or the run ended), then reloads the page. A restart that failed says so, with its
  # last error line, and offers Restart again.
  #
  #   render Views::StaleBanner.new(message: stale.message, restart: restart.state, offer: true, boot:)
  class StaleBanner < Phlex::HTML
    def self.confirm = "Restart #{Anfs::UIKit.name}? The page reloads when it is back."

    # What the page says once it has waited Anfs::UIKit.config.restart_wait seconds (it still
    # reloads when the app answers)
    def self.late
      config = Anfs::UIKit.config
      "#{config.name} has not come back: run #{config.restart_command} in a terminal " \
        "(#{config.logs_command} says why)"
    end

    # message: Anfs::Stale's, or nil; restart: Anfs::Restart#state (running, failed) or nil; offer:
    # whether to show the button (stale, the viewer may act, the API can run it); boot: this process
    def initialize(message:, restart: nil, offer: false, boot: nil)
      @message = message
      @restart = restart
      @offer = offer
      @boot = boot
    end

    def render? = !@message.nil? || !@restart.nil?

    def view_template
      div(role: "status", class: "stale bg-warning text-warning-foreground", **running_data) do
        div(class: "mx-auto flex max-w-[1400px] flex-wrap items-center gap-x-3 gap-y-1 px-4 py-2 text-sm " \
                   "font-medium sm:px-6") do
          p { @message } if @message
          if @restart&.running?
            p(class: "restarting", data: { restart_target: "status" }) { "Restarting…" }
          else
            failure
            button if @offer
          end
        end
      end
    end

    private

    def running_data
      return {} unless @restart&.running?

      { data: { controller: "restart", restart_boot_value: @boot, restart_url_value: "/restart",
                restart_wait_value: Anfs::UIKit.config.restart_wait, restart_late_value: self.class.late } }
    end

    def failure
      return unless @restart&.failed?

      p(class: "restart-failed") do
        plain "The restart failed"
        plain ": #{@restart.error}" if @restart.error && !@restart.error.empty?
      end
    end

    def button
      form(method: "post", action: "/restart", class: "restart", data: { turbo_confirm: self.class.confirm }) do
        render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm,
                                  class: "h-7 border-current bg-transparent px-2.5") { "Restart" }
      end
    end
  end
end
