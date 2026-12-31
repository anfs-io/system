# frozen_string_literal: true

# The vendored SDK, models and ui toolkit (bin/vendor-sdk, bin/vendor-model, bin/vendor-ui-kit: no
# gem installed, the dev image not rebuilt for them) on the load path, the toolkit loaded and told
# what this app is; the models (anfs-model, keel: anfs-klmu0) loaded for the plugins whose pages
# read through them (wim's items list and an item's page), their gems the Gemfile's
$LOAD_PATH.unshift(File.expand_path("../../vendor/anfs-sdk/lib", __dir__),
                   File.expand_path("../../vendor/anfs-model/lib", __dir__),
                   File.expand_path("../../vendor/anfs-ui-kit/lib", __dir__))
require "anfs/ui_kit"
require "anfs/model"
require_relative "kept_by_version"

# Native (anfs-0ha10: the package anfs/ui, its user service, `anfs ui` runs it with _ANFS_UI_NATIVE=1):
# restarted by its own command, its version the package's, its settings its own; else the
# container's (pcm down ui, pcm up ui; container.yml; pcm's local.env), on hold
root = File.expand_path("../..", __dir__)
native = ENV["_ANFS_UI_NATIVE"] == "1"
# The sessions' secret (anfs-iwhln): _ANFS_UI_SESSION_SECRET_FILE (anfs-ui __serve's: its state's),
# else the tool's state as the paths register has it (ANFS_STATE_HOME/tools/anfs-ui/session.secret)
Anfs::UIKit.configure(
  name: "anfs-ui", brand: "anfs", service: "ui", top: Anfs::ADMIN, root:, plugins_env: "_ANFS_UI_PLUGINS",
  secret_file: ENV.fetch("_ANFS_UI_SESSION_SECRET_FILE", nil),
  **(if native
       { native: true, restart_with: [{ method: "anfs.ui.restart", params: {} }], restart_says: "anfs ui restart",
         logs_says: "anfs ui logs",
         version_at: File.expand_path("../../packages/ui/package.yml", root),
         settings_at: "~/.config/anfs/tools/anfs-ui/anfs-ui.local.env: anfs ui config set" }
     else
       {}
     end)
)
