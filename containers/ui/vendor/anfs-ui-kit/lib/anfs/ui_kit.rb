# frozen_string_literal: true

# anfs-ui-kit: the Ruby toolkit anfs's uis are built on (anfs-k61py; the gem's name is provisional,
# Claude's choice, not confirmed by the person): Roda apps with Phlex views, ruby_ui's components on
# Tailwind 4, Turbo and Stimulus. README.md says what is in it and how an app uses it.
#
#   require "anfs/ui_kit"          # the SDK (anfs/sdk) first on the load path
#   Anfs::UIKit.configure(name: "fleet-ui", brand: "fleet", service: "fleet-ui", top: "", root: __dir__)
#   class App < Roda
#     plugin :anfs_ui_kit
#     route { |r| kit_routes(r); ... }
#   end
require "phlex"

require_relative "ui_kit/version"
require_relative "ui_kit/config"
require_relative "ui_kit/session_secret"
require_relative "clock"
require_relative "concurrent"
require_relative "read_cache"
require_relative "rpc"
require_relative "writers"
require_relative "collections"
require_relative "dashboard"
require_relative "hub"
require_relative "store"
require_relative "coalescer"
require_relative "jobs"
require_relative "kind"
require_relative "record_paths"
require_relative "core_kinds"
require_relative "lister"
require_relative "banner"
require_relative "plugin"
require_relative "plugin_routes"
require_relative "page_updates"
require_relative "styles"
require_relative "assets"
require_relative "pager"
require_relative "sort"
require_relative "back"
require_relative "facets"
require_relative "graph_layout"
require_relative "scales"
require_relative "stale"
require_relative "restart"
require_relative "telemetry"
require_relative "error_reports"
require_relative "telemetry_status"
require_relative "ruby_ui"
require_relative "ui_kit/tailwind"

# The views: what every app's pages are made of
require_relative "../views/components"
require_relative "../views/pager"
require_relative "../views/sorting"
require_relative "../views/filter_sidebar"
require_relative "../views/empty"
require_relative "../views/segmented"
require_relative "../views/list_page"
require_relative "../views/graph_map"
require_relative "../views/peek"
require_relative "../views/jump"
require_relative "../views/chart_frame"
require_relative "../views/charts"
require_relative "../views/crumbs"
require_relative "../views/markdown"
require_relative "../views/failure"
require_relative "../views/plugin_nav"
require_relative "../views/rail"
require_relative "../views/collection_page"
require_relative "../views/stale_banner"
require_relative "../views/telemetry"
require_relative "../views/banner"
require_relative "../views/shell"
require_relative "../views/panel"
require_relative "../views/jobs"
require_relative "../views/row_action"

require_relative "ui_kit/roda"
