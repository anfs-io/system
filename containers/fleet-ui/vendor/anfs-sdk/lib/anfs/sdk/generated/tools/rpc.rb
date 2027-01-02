# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # rpc: 1 method
      class Rpc < ::Anfs::SDK::Tool
        # This document: the API's methods and every tool's
        #
        # With method, only the methods it names (a name, or a glob: pcm.*, *.list), and the tools they are of
        #
        # Method rpc.discover. Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @param method [String, Array<String>] A method's name or a glob (* any characters), or a list of
        #   them: only those methods
        # @return [Hash] as the JSON has it (no result declared)
        def discover(
          method: nil
        )
          params = {
            "method" => method
          }
          _call("rpc.discover", params)
        end
      end
    end
  end
end
