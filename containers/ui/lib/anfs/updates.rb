# frozen_string_literal: true

module Anfs
  # The host's updates as the ui shows them (anfs-x3638): core's Settings page (anfs/core's plugin,
  # packages/core/ui) and, on every page, the logo's dot and the banner when a set is ready. Read
  # only from `anfs updates show` (anfs.updates.show, grant read) through the settings plugin's read
  # (kept as a plugin's reads are, forgotten when a command run from it ends and on the bus's
  # upgrade.* events: config.ru); its writes are the plugin's routes (PATH's).
  module Updates
    # The plugin that owns the page, and its paths (placed in Admin: /admin/settings)
    PLUGIN = "settings"
    PATH = "/settings"
    UPGRADE = "#{PATH}/upgrade".freeze
    METHOD = "anfs.updates.show"
    # The hub key the banner follows (the poller's on an upgrade.* event)
    KEY = "updates"
    # Later: the ready set this browser put off, until another one is ready (a year's cookie)
    LATER_COOKIE = "anfs_ui_update_later"
    LATER_AGE = 365 * 86_400

    # anfs updates show's fields (string keys, whatever the SDK gives: a Hash, or a typed Data once
    # the method's detail is in its schema)
    State = Data.define(:host, :version, :available, :check, :download, :install, :window, :notify, :development,
                        :ref, :leaves_main,
                        :layers, :checked, :scheduled, :put_off, :last, :last_at, :ready) do
      def self.of(rows)
        h = (rows.respond_to?(:to_h) ? rows.to_h : {}).transform_keys(&:to_s)
        new(**members.to_h { [it, h[it.to_s]] })
      end

      def ready? = ready.to_i.positive?
      def scheduled? = !scheduled.to_s.empty?
      def on?(key) = public_send(key).to_s == "true"
      def layer(key) = (layers.respond_to?(:to_h) ? layers.to_h.transform_keys(&:to_s) : {})[key.to_s]

      # What this ready set is, for Later: the release the last check found (anfs's own), else how
      # many are ready (sources and packages only)
      def set_id = available.to_s.empty? ? "ready-#{ready.to_i}" : "anfs-#{available}"
    end

    module_function

    # The settings plugin, when the ui loaded it (nil: no page, no banner, no dot)
    def plugin(plugins) = plugins[PLUGIN]

    # A plugin's read of anfs updates show, as a Result whose rows are a State
    def read(plugin)
      result = plugin.read(METHOD)
      result.ok? ? result.with(rows: State.of(result.rows)) : result
    end

    # The banner's and the dot's: the State when the settings plugin is loaded and it was read,
    # else nil
    def state(plugins)
      found = plugin(plugins)
      return unless found

      result = read(found)
      result.rows if result.ok?
    end

    # Whether a set is ready (the logo's dot)
    def ready?(state) = !state.nil? && state.ready?

    # Whether this browser put this set off (Later)
    def later?(state, cookie) = !state.nil? && cookie.to_s == state.set_id

    # Whether the banner shows: a set ready, none scheduled, not put off here
    def banner?(state, cookie) = !state.nil? && state.ready? && !state.scheduled? && !later?(state, cookie)
  end
end
