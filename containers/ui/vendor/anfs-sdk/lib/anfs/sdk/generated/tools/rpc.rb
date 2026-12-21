# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.51.0-dev.1) by
# generator/ (bin/generate): do not edit; regenerate.

module Anfs
  module SDK
    module Tools
      # rpc: 1 method
      class Rpc < ::Anfs::SDK::Tool
        # This document: the API's methods and every tool's
        #
        # Method rpc.discover. Grant: read. Package: core/anfs.
        # Experimental: it may change or go in any release.
        #
        # @return [Hash]
        def discover
          call("rpc.discover", {})
        end
      end
    end
  end
end
