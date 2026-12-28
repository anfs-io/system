# frozen_string_literal: true

module Anfs
  module SDK
    # A tool, or a command group of one: the generated classes (generated/tools/) are its
    # subclasses, a method per command
    class Tool
      def initialize(client)
        @client = client
      end

      private

      # The params left out (nil) are not sent
      def _call(method, params, &) = @client.call(method, params.compact, &)
    end
  end
end
