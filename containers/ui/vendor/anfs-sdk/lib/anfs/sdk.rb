# frozen_string_literal: true

require_relative "sdk/version"
require_relative "sdk/errors"
require_relative "sdk/output"
require_relative "sdk/transport"
require_relative "sdk/result"
require_relative "sdk/page"
require_relative "sdk/cache"
require_relative "sdk/tool"
require_relative "sdk/generated/tools"
require_relative "sdk/request"
require_relative "sdk/client"

# anfs's toolkit API as Ruby: Anfs.client.wim.item.list(state: "draft")
module Anfs
  # A client (Anfs::SDK::Client's options: transport:, url:, token:, token_file:, exec:, socket:,
  # grant:, timeout:, env:)
  def self.client(**) = SDK::Client.new(**)
end
