# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

module Anfs
  module Model
    # The fleet tool's records
    module Fleet
      # A fleet's nodes: NODE OS ARCH HOST SINCE REPOSITORY (fleet node: its key node)
      class Node < ::Anfs::Model::Base
        model "fleet.node",
              key: :node,
              list: {
                method: "fleet.node.list",
                filters: %w[node os arch host joined source this path],
                options: %w[sort columns limit after offset organization]
              },
              show: {
                method: "fleet.node.show",
                key: "node",
                params: %w[yes node]
              },
              scope: [],
              version: nil

        attributes(
          :arch, :host, :joined, :node, :os, :path, :source, :this, :organizations
        )

        # A fleet's entries and its fleet.yml against their rules (fleet.node.validate)
        def self.validate(**params, &) = client.call("fleet.node.validate", wire(params), &)
      end

      # The commits that touched its records, newest first (fleet git history: its key commit)
      class GitHistory < ::Anfs::Model::Base
        model "fleet.git.history",
              key: :commit,
              list: {
                method: "fleet.git.history.list",
                filters: %w[commit date author subject records sha time trailers files],
                options: %w[
                  repo rev trailer since until sort columns limit after offset name
                ]
              },
              show: {
                method: "fleet.git.history.show",
                key: "commit",
                params: %w[repo yes commit]
              },
              scope: %w[repo],
              version: nil

        attributes(
          :author, :commit, :date, :files, :records, :sha, :subject, :time, :trailers, :body
        )
      end
    end
  end
end
