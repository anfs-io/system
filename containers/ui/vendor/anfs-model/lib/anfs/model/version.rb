# frozen_string_literal: true

module Anfs
  module Model
    # In lockstep with anfs and the SDK beside it (the sdk repo's AGENTS.md, Releases: the same
    # as Anfs::SDK::VERSION, which version_test.rb holds)
    VERSION = "0.52.0"
    # The same as a RubyGems version: a pre-release's - is a .
    GEM_VERSION = VERSION.tr("-", ".")
  end
end
