# frozen_string_literal: true

module Anfs
  module SDK
    # anfs's release (core's releases/anfs/release.yml): the SDK is released in lockstep with it
    VERSION = "0.51.0-dev.1"
    # The same as a RubyGems version: a pre-release's - is a .
    GEM_VERSION = VERSION.tr("-", ".")
  end
end
