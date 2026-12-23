# frozen_string_literal: true

module Anfs
  # anfs's Home's own banners, beside the toolkit's (Anfs::Banners: a plugin that did not load,
  # commands failed today, a kind in a bad tone): the bus down, packages with a newer version
  module Banners
    module_function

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
  end
end
