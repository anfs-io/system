# frozen_string_literal: true

require_relative "anfs/kit"
require_relative "anfs/kinds"
require_relative "anfs/reserved_names"
require_relative "anfs/organizations"
require_relative "anfs/stores"
require_relative "anfs/catalog"
require_relative "anfs/home_banners"
require_relative "anfs/event_log"
require_relative "anfs/container_rows"
require_relative "anfs/coordinators"
require_relative "anfs/bus_status"
require_relative "anfs/bus"
require_relative "anfs/bus_config"
require_relative "anfs/updates"
require_relative "anfs/poller"
require_relative "anfs/event_filters"
require_relative "anfs/event_description"
require_relative "anfs/help"
require_relative "anfs/about"
require_relative "anfs/warmup"
require_relative "anfs/recordings"

# What a plugin may not be called beyond the toolkit's: Admin's and an organisation's own pages
# (/admin/events, /<org>/spaces, /<org>/blueprints), and the kernel's reserved-names
Anfs::Plugins.reserved = %w[system events spaces blueprints targets telemetry recordings].freeze
Anfs::Plugins.names = Anfs::ReservedNames
