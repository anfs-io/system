# frozen_string_literal: true

require_relative "lib/anfs/sdk/version"

Gem::Specification.new do |spec|
  spec.name = "anfs-sdk"
  spec.version = Anfs::SDK::GEM_VERSION
  spec.authors = ["anfs"]
  spec.summary = "anfs's toolkit API (anfs rpc) as Ruby: a JSON-RPC 2.0 client and a typed method per command"
  spec.description = "A client of anfs rpc over its socket or a pipe, with errors by code, streaming calls " \
                     "and timeouts, and a class per tool generated from the API's OpenRPC document."
  spec.homepage = "https://github.com/anfs-io/sdk"
  spec.required_ruby_version = ">= 3.4"
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["source_code_uri"] = "https://github.com/anfs-io/sdk/tree/main/ruby"
  spec.files = Dir["lib/**/*.rb", "README.md"]
  spec.require_paths = ["lib"]
end
