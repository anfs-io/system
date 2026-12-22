# frozen_string_literal: true

require "digest"

module Anfs
  # Home's banner (anfs-nqwgb point 4, after Tailscale's "Did you know"): one line from the toolkit's
  # state, with a button that goes where it is dealt with, and a dismiss. Never marketing: a check
  # failing, what waits on the person, a newer version to update to.
  #
  # key: what it is about ([a-z0-9-], stable: "bus-down", "items-waiting"); text: the line; href and
  # button: where the button goes and what it says; tone: :bad, :warn or :info, which orders them
  # (Banners.ordered: the first not dismissed is shown); icon: one of ICONS (else the tone's).
  #
  # Its id is the key with a digest of its text and href: a dismissed banner that changes (another
  # count, another failed command) is a new id, and comes back.
  class Banner < Data.define(:key, :text, :href, :button, :tone, :icon)
    TONES = %i[bad warn info].freeze
    ICONS = %i[alert inbox update info].freeze
    TONE_ICON = { bad: :alert, warn: :inbox, info: :info }.freeze

    def initialize(key:, text:, href:, button: "Open", tone: :info, icon: nil) # rubocop:disable Metrics/ParameterLists
      tone = :info unless TONES.include?(tone)
      icon = TONE_ICON.fetch(tone) unless ICONS.include?(icon)
      super(key: key.to_s.downcase.gsub(/[^a-z0-9-]+/, "-"), text:, href:, button:, tone:, icon:)
    end

    def id = "#{key}-#{Digest::SHA1.hexdigest("#{text}\0#{href}")[0, 8]}"
  end

  # The banners Home can show, and which one it does
  module Banners
    # The cookie the page keeps dismissed ids in (public/banner.js writes it: a session cookie, so a
    # dismiss lasts until the browser closes; the page reads it too, so the first render is right)
    COOKIE = "anfs_ui_banners"
    KEEP = 20

    module_function

    # Most urgent first; within a tone, in the order given
    def ordered(banners) = banners.each_with_index.sort_by { |n, i| [Banner::TONES.index(n.tone), i] }.map(&:first)

    # The dismissed ids a cookie's value holds
    def dismissed(value) = value.to_s.split(".").grep(/\A[a-z0-9-]+\z/).last(KEEP)

    # The one to show: the first whose id is not dismissed, or nil
    def pick(banners, dismissed) = banners.find { !dismissed.include?(it.id) }

    # The ui's own, from what Home has: the bus down, a plugin that did not load, commands failed today,
    # a kind's statuses in a bad tone, packages with a newer version (a ppm list status: no daemon call)
    def core(store:, bus:, plugin_failures: [], jobs: [], now: Time.now)
      [*bus_down(bus), *plugin_failed(plugin_failures), *failed_today(jobs, now), *kinds_bad(store),
       *outdated(store)]
    end

    def bus_down(bus)
      return [] unless bus && %i[unreachable broken].include?(bus.state)

      [Banner.new(key: "bus-down", tone: :bad, text: "The bus is #{bus.state}: lists change only when polled",
                  href: "#{ADMIN}/events", button: "See why")]
    end

    def plugin_failed(failures)
      return [] if failures.empty?

      dirs = failures.map { File.basename(it.dir) }
      [Banner.new(key: "plugin-failed", tone: :bad, text: "A plugin did not load: #{dirs.join(", ")}",
                  href: "#{ADMIN}/system", button: "See the error")]
    end

    def failed_today(jobs, now)
      failed = jobs.select { it.status == Jobs::FAILED && it.started_at > now - 86_400 }
      return [] if failed.empty?

      latest = failed.max_by(&:started_at)
      text = failed.size == 1 ? "A command failed today: #{latest.title}" : "#{failed.size} commands failed today"
      [Banner.new(key: "commands-failed", tone: :bad, text:, href: "/commands/#{latest.id}",
                  button: "See the output")]
    end

    # The first kind with rows in a bad tone (a source missing): one banner, its count
    def kinds_bad(store)
      KINDS.each_value.lazy.filter_map do |kind|
        bad = tally_in(store, kind, :bad)
        next if bad.empty?

        status, count = bad.first
        Banner.new(key: "#{kind.key}-bad", tone: :bad, text: "#{kind.label}: #{count} #{status}",
                   href: "#{kind.path}?q=status:#{status.tr(" ", "-")}", button: "See them")
      end.first(1)
    end

    # Installed packages whose source has a newer version (ppm list's outdated)
    def outdated(store)
      kind = KINDS.fetch("packages")
      names = store.rows(kind.key).select { kind.status[it] == "outdated" }.map { it.public_send(kind.id) }
      return [] if names.empty?

      text = if names.size == 1
               "A newer version of #{names.first} is in its source"
             else
               "Newer versions of #{names.size} packages are in their sources"
             end
      [Banner.new(key: "packages-outdated", icon: :update, text:, href: "#{ADMIN}/packages?q=status:outdated",
                  button: names.size == 1 ? "See it" : "See them")]
    end

    # What waits on the person in a plugin: a banner per attention with lines, its count and page
    def waiting(plugin)
      plugin.needs_you.filter_map do |attention, lines|
        next if lines.empty?

        Banner.new(key: "#{plugin.name}-#{attention.path}", tone: :warn, icon: :inbox, href: attention.path,
                   text: "#{attention.label}: #{lines.size} in #{plugin.label}")
      end
    end

    def tally_in(store, kind, tone) = Anfs.tally(kind, store.rows(kind.key)).select { Anfs.tone(it.first) == tone }
  end

  # A plugin's side (Anfs::Plugin includes it): `banner { ... }` in its define block gives Home a
  # banner (an Anfs::Banner, several, or nil when there is none); banners are its attentions' and
  # those, for Banners.ordered to place with the ui's
  module PluginBanners
    def banner(&block) = (@banner_blocks ||= []) << block

    # One per attention with lines (Banners.waiting), then its blocks', each kept COUNT_TTL
    # seconds; a block that raised gives none
    def banners
      Banners.waiting(self) + (@banner_blocks || []).each_with_index.flat_map do |block, i|
        cached([:banner, i], self.class::COUNT_TTL) do
          Array(block.call).grep(Banner).map { it.with(href: Anfs.place(nil, it.href)) }
        rescue StandardError
          []
        end
      end
    end
  end
end
