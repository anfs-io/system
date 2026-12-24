# frozen_string_literal: true

module Anfs
  # A plugin's kinds (Anfs::Plugin's DSL, anfs-k61py): a list a common tool's package adds to every
  # app that loads it (pcm's containers, pmm's images and machines), as the app's own kinds are:
  # Anfs::KINDS has it once the plugin loads, so the app lists it (its page, its row actions, its
  # rail entry, its count) exactly as its own; absent (the package not installed), nothing of it is
  # shown. The block's keywords are Anfs::Kind's.
  #
  #   kind key: "containers", label: "Containers", tool: "pcm", args: %w[container list], id: "container",
  #        subjects: { "up" => :service, "down" => :service }, action: Anfs::Kind.toggle("container"),
  #        columns: { "Container" => "container" }, statuses: { good: { "running" => "Running." } }
  module PluginKinds
    def kind(**fields) = (kinds << Kind.new(**fields)).last

    # The kinds it declares, in order
    def kinds = (@kinds ||= [])
  end
end
