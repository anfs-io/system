# frozen_string_literal: true

require "digest"

module Views
  # Notifications (anfs-k8nhl): this host's push notifications, the ui of `anfs notification send`'s web-push
  # channel. What waits on the person (messages, approvals) reaches every browser that asked for it
  # here, a phone's Home Screen app too, through the host's `anfs notification send` (anfsd's notify sink runs it
  # for what a space's anfsd.routes turn on; ANFS_NOTIFY=off stops it). The page reads `anfs notification send
  # show` (whether push is ready: the host's key, from its secrets manager) and `anfs notification send
  # subscription list`; "Notify me here" is the toolkit's push controller (the browser's own
  # prompt, then its subscription written through the toolkit API: anfs subscription
  # create), Remove a row's DELETE (anfs subscription remove). Only a viewer who may act
  # turns it on or removes one.
  class Notifications < Phlex::HTML
    PATH = "#{Anfs::ADMIN}/notifications".freeze
    SUBSCRIPTIONS = "#{PATH}/subscriptions".freeze
    TITLE = "Notifications"
    # The guide in Help: installing the app, then notifications
    GUIDE = "guides/dashboard-app"

    # A subscription's id as anfs subscription names it: the first 12 hex of its endpoint's SHA-256
    def self.id_of(endpoint) = Digest::SHA256.hexdigest(endpoint.to_s)[0, 12]

    def self.subscription_path(id) = "#{SUBSCRIPTIONS}/#{id}"

    # show: anfs.notification.show's Result; list: anfs.subscription.list's; may_act: the viewer
    def initialize(show:, list:, may_act:)
      @show = show
      @list = list
      @may_act = may_act
    end

    def view_template
      section(id: "notifications", class: "panel max-w-3xl") do
        header(class: "page-head") { h1 { TITLE } }
        p(class: "text-sm text-muted-foreground") do
          plain "Messages and approvals waiting on you, as a notification in every browser that asks for them " \
                "here, your phone's Home Screen app too. "
          a(href: Anfs::Help.path(GUIDE), class: "text-primary") { "How to install the app and set this up" }
        end
        state
        subscriptions
      end
    end

    private

    # anfs notification show's web_push and public_key (its typed object), "" when it could not be read
    def web_push = @show.ok? ? @show.rows.web_push.to_s : ""
    def public_key = @show.ok? ? @show.rows.public_key.to_s : ""

    def ready? = web_push == "ready" && !public_key.empty?

    def state
      return failure("This host's notifications could not be read: #{@show.error}") unless @show.ok?
      return not_ready unless ready?
      return notify_here if @may_act

      p(class: "mt-4 text-sm") do
        "Only a writer turns notifications on: this computer, or a tailnet login the writers list."
      end
    end

    def not_ready
      render RubyUI::Alert.new(variant: :warning, class: "push-not-ready mt-4") do
        render(RubyUI::AlertTitle.new) { "Push is not set up on this host" }
        render RubyUI::AlertDescription.new(class: "text-sm") do
          plain "#{why}. "
          plain "Its key pair is the person's to make, in the secrets manager: "
          a(href: Anfs::Help.path(GUIDE), class: "text-primary") { "the steps" }
          plain "."
        end
      end
    end

    # anfs notification show's web_push when it is not ready: why
    def why
      said = web_push
      said.empty? ? "This host says nothing of it" : said.sub(/\A./, &:upcase)
    end

    # The toolkit's push controller: hidden until it knows this browser
    def notify_here
      div(class: "notify-here mt-4 flex flex-wrap items-center gap-3",
          data: { controller: "push", push_key_value: public_key, push_url_value: SUBSCRIPTIONS }) do
        render RubyUI::Button.new(type: :button, size: :sm, hidden: true, disabled: true,
                                  data: { push_target: "button", action: "push#toggle" }) { "Notify me here" }
        p(class: "text-sm text-muted-foreground", role: "status", data: { push_target: "status" }) do
          "Looking at this browser…"
        end
      end
    end

    def subscriptions
      h2(class: "mt-6 text-base font-semibold") { "Notified here" }
      return failure("The list could not be read: #{@list.error}") unless @list.ok?

      rows = Array(@list.rows)
      return p(class: "text-sm text-muted-foreground") { "No browser is notified yet." } if rows.empty?

      div(class: "scroll") do
        table(class: "notify-subscriptions") do
          thead do
            tr do
              %w[Browser Service Since].each { |name| th { name } }
              th { span(class: "sr-only") { "Remove" } } if @may_act
            end
          end
          tbody { rows.each { row(it) } }
        end
      end
    end

    def row(sub)
      tr(id: "subscription-#{sub.id}") do
        td { sub.label.to_s.empty? ? "A browser" : sub.label.to_s }
        td { sub.service.to_s }
        td { sub.created.to_s }
        td { remove(sub) } if @may_act
      end
    end

    def remove(sub)
      form(method: "delete", action: self.class.subscription_path(sub.id),
           data: { turbo_confirm: "Stop notifying #{sub.label.to_s.empty? ? "this browser" : sub.label}?" }) do
        render RubyUI::Button.new(type: :submit, variant: :outline, size: :sm, class: "h-7 px-2.5 text-destructive") do
          "Remove"
        end
      end
    end

    def failure(text)
      render RubyUI::Alert.new(variant: :destructive, class: "failure mt-4") do
        render(RubyUI::AlertDescription.new(class: "text-sm")) { text }
      end
    end
  end
end
