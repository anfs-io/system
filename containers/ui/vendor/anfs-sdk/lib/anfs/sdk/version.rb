# frozen_string_literal: true

module Anfs
  module SDK
    # anfs's release (core's releases/anfs/release.yml): the SDK is released in lockstep with it
    VERSION = "0.51.0-dev.1"
    # The same as a RubyGems version: a pre-release's - is a .
    GEM_VERSION = VERSION.tr("-", ".")

    # Whether this SDK may talk to an anfs: the contract's rule (core AGENTS.md, "The toolkit API").
    # The same MAJOR.MINOR as the schema it was generated from (SCHEMA_VERSION), a pre-release
    # (0.51.0-dev.3) and a leading v compared on its base (0.51.0).
    module Compatibility
      PATTERN = /\Av?(\d+)\.(\d+)\.(\d+)(?:[-.+].*)?\z/

      module_function

      # MAJOR.MINOR of a version, or nil when it is not one
      def line(version)
        m = PATTERN.match(version.to_s.strip)
        m && "#{m[1]}.#{m[2]}"
      end

      def compatible?(needs, server) = !line(needs).nil? && line(needs) == line(server)
    end
  end
end
