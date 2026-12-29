# frozen_string_literal: true

require_relative "lib/anfs/model/version"

Gem::Specification.new do |spec|
  spec.name = "anfs-model"
  spec.version = Anfs::Model::GEM_VERSION
  spec.authors = ["anfs"]
  spec.summary = "anfs's records as ActiveModel models over anfs-sdk: where, find, create, save, destroy, errors"
  spec.description = "A model per noun of anfs's toolkit API whose commands list and show it, generated from the " \
                     "API's OpenRPC document: a Relation over the list's command, its writes the commands', a " \
                     "refusal as errors, a stale edit as StaleObjectError."
  spec.homepage = "https://github.com/anfs-io/sdk"
  spec.required_ruby_version = ">= 3.4"
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["source_code_uri"] = "https://github.com/anfs-io/sdk/tree/main/model"
  spec.files = Dir["lib/**/*.rb", "README.md"]
  spec.require_paths = ["lib"]
  spec.add_dependency "activemodel", ">= 7.1"
  # an external association's value (keel: the models built from Quire's item type)
  spec.add_dependency "anfs-sdk", Anfs::Model::GEM_VERSION
  spec.add_dependency "globalid", ">= 1.2"
end
