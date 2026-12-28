# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0-dev.3) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # rpc: 1 method
      class Rpc < ::Anfs::SDK::Tool
        # This document: the API's methods and every tool's
        #
        # Method rpc.discover. Grant: read.
        # Experimental: it may change or go in any release.
        #
        # @return [Hash] as the JSON has it (no result declared)
        def discover
          _call("rpc.discover", {})
        end
      end
    end
  end
end
