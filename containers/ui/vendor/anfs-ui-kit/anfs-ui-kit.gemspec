# frozen_string_literal: true

require_relative "lib/anfs/ui_kit/version"

Gem::Specification.new do |spec|
  spec.name = "anfs-ui-kit"
  spec.version = Anfs::UIKit::VERSION
  spec.authors = ["anfs"]
  spec.summary = "The toolkit anfs's uis are built on: Roda and Phlex, a plugin host, list pages, the RPC client"
  spec.description = "The parts anfs's ui and the fleet's share: the plugin host and loader, the rail and its " \
                     "navs, the list and show pages, the toolkit API's client (over either server: anfs rpc or " \
                     "anfsd's), the page updates, the reloader's hooks, the layout and theme, health and telemetry."
  spec.homepage = "https://github.com/anfs-io/sdk"
  spec.required_ruby_version = ">= 3.4"
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["source_code_uri"] = "https://github.com/anfs-io/sdk/tree/main/ui-kit"
  spec.files = Dir["lib/**/*.rb", "public/**/*", "assets/**/*", "README.md"]
  spec.require_paths = ["lib"]
  spec.add_dependency "anfs-sdk"
  spec.add_dependency "kramdown", "~> 2.5"
  spec.add_dependency "kramdown-parser-gfm", "~> 1.1"
  spec.add_dependency "pagy", "~> 43.8"
  spec.add_dependency "phlex", "~> 2.0"
  spec.add_dependency "roda", "~> 3.0"
  spec.add_dependency "ruby_ui", "~> 1.6"
  spec.add_dependency "tailwindcss-ruby", "~> 4.3"
  spec.add_dependency "tailwind_merge", "~> 1.5"
end
