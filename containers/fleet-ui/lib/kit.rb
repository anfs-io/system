# frozen_string_literal: true

# The SDK and the toolkit, vendored (bin/vendor-sdk, bin/vendor-ui-kit: no gem install, no image
# rebuild), and the fleet ui's settings: its name in telemetry, its brand, its pcm service, its
# pages at the top (no organisations: no /admin), its plugins' variable (container.yml's
# plugins: fleet.plugin, so pcm lists them in ANFS_FLEET_PLUGINS)
app = File.expand_path("..", __dir__)
%w[anfs-sdk anfs-ui-kit].each do |vendored|
  lib = File.join(app, "vendor", vendored, "lib")
  $LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
end
require "anfs/ui_kit"

Anfs::UIKit.configure(name: "fleet-ui", brand: "fleet", service: "fleet-ui", top: "", root: app,
                      plugins_env: "ANFS_FLEET_PLUGINS")
