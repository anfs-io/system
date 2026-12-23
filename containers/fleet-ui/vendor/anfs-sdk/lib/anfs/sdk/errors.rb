# frozen_string_literal: true

module Anfs
  module SDK
    # Everything the SDK raises
    class Error < StandardError; end

    # The anfs reached is not one this SDK was generated for (Compatibility: the same MAJOR.MINOR):
    # "anfs-sdk 0.51.0 needs anfs 0.51.x; this anfs is 0.50.0". The client's check raises it before
    # its first call, and again on every call after; version_check: false skips the check.
    class Incompatible < Error
      attr_reader :sdk_version, :needs, :server_version

      def initialize(server_version, sdk_version: VERSION, needs: SCHEMA_VERSION)
        @sdk_version = sdk_version
        @needs = needs
        @server_version = server_version
        this = server_version.to_s.empty? ? "this anfs does not say its version" : "this anfs is #{server_version}"
        super("anfs-sdk #{sdk_version} needs anfs #{Compatibility.line(needs) || needs}.x; #{this}")
      end
    end

    # The API could not be reached, closed without a response, or responded with something that
    # is not JSON-RPC
    class ConnectionError < Error; end

    # No response within the client's timeout (a streaming call has none)
    class Timeout < ConnectionError; end

    # An error the API responded with: its JSON-RPC code, message and data. A call whose tool
    # exited N > 0 is code N, data {"exit" => N, "command" => [...]} (77 adds "needs" => "terminal").
    class RemoteError < Error
      attr_reader :code, :data

      def initialize(message = nil, code: nil, data: nil)
        super(message.to_s.empty? ? "error #{code}" : message)
        @code = code
        @data = data.is_a?(Hash) ? data : {}
      end

      def exit_code = data["exit"]
      def command = data["command"]
      def needs_terminal? = data["needs"] == "terminal"

      # The class for a response's error object ({"code", "message", "data"})
      def self.for(error)
        error = {} unless error.is_a?(Hash)
        code = error["code"]
        klass = CODES.fetch(code) { code.is_a?(Integer) && code.between?(1, 255) ? CallFailed : RemoteError }
        klass.new(error["message"], code:, data: error["data"])
      end
    end

    # JSON-RPC's
    class ParseError < RemoteError; end
    class InvalidRequest < RemoteError; end
    class MethodNotFound < RemoteError; end
    class InvalidParams < RemoteError; end

    # anfs's: the token was wrong; a write under the read grant (or plumbing, implode, anfs rpc);
    # a detached call of that name is running; there is no detached call of that name
    class Unauthorized < RemoteError; end
    class Refused < RemoteError; end
    class Busy < RemoteError; end
    class NoDetachedCall < RemoteError; end

    # A call whose tool exited N > 0 (the code)
    class CallFailed < RemoteError; end
    # 64: used wrongly
    class UsedWrongly < CallFailed; end
    # 69: something it needs is missing
    class Missing < CallFailed; end
    # 77: it needs a person at a terminal (a confirm without yes, or sudo); command is what to run
    class NeedsTerminal < CallFailed; end
    # 124: the API's timeout (ANFS_RPC_TIMEOUT) ended it
    class TimedOut < CallFailed; end

    RemoteError::CODES = {
      -32_700 => ParseError, -32_600 => InvalidRequest, -32_601 => MethodNotFound, -32_602 => InvalidParams,
      -32_001 => Unauthorized, -32_002 => Refused, -32_003 => Busy, -32_004 => NoDetachedCall,
      64 => UsedWrongly, 69 => Missing, 77 => NeedsTerminal, 124 => TimedOut
    }.freeze
  end
end
