# frozen_string_literal: true

# The vendored SDK and ui toolkit (bin/vendor-sdk, bin/vendor-ui-kit: no gem installed, the dev
# image not rebuilt for them) on the load path, the toolkit loaded and told what this app is
$LOAD_PATH.unshift(File.expand_path("../../vendor/anfs-sdk/lib", __dir__),
                   File.expand_path("../../vendor/anfs-ui-kit/lib", __dir__))
require "anfs/ui_kit"

Anfs::UIKit.configure(name: "anfs-ui", brand: "anfs", service: "ui", top: Anfs::ADMIN,
                      root: File.expand_path("../..", __dir__), plugins_env: "ANFS_UI_PLUGINS")
