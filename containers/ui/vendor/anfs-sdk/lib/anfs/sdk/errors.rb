# frozen_string_literal: true

require "json"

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
    # exited N > 0, streaming or not, is code N, data {"exit" => N, "command" => [...], "stderr" =>
    # its stderr} (77 adds "needs" => "terminal"); its message the reason.
    #
    # A field error (core's cli_field_err: a value the command refuses, by its field): the API
    # lifts it, message its error and data's field and code (field and field_code here: invalid,
    # required, taken, unknown, ...); a message that is still the field error's JSON object (an
    # older anfs) is read too. next_command is the tool's next: hint (data's next), stderr what
    # it printed.
    class RemoteError < Error
      attr_reader :code, :data, :field, :field_code

      def initialize(message = nil, code: nil, data: nil)
        @code = code
        @data = data.is_a?(Hash) ? data : {}
        detail = self.class.field_error(message) || {}
        @field = (detail["field"] || @data["field"])&.to_s
        @field_code = (detail["code"] || @data["code"] || @data["field_code"])&.to_s
        message = detail["error"] if detail["error"]
        super(message.to_s.empty? ? "error #{code}" : message)
      end

      def exit_code = data["exit"]
      def command = data["command"]
      def needs_terminal? = data["needs"] == "terminal"
      def next_command = data["next"]
      def stderr = data["stderr"]

      # Whether it is about one field of what was sent (a field error)
      def field? = !field.to_s.empty?

      # A message that is a field error's JSON object, as a Hash; nil for any other
      def self.field_error(message)
        text = message.to_s.strip
        return unless text.start_with?("{") && text.end_with?("}")

        object = JSON.parse(text)
        object if object.is_a?(Hash) && object.key?("error")
      rescue JSON::ParserError
        nil
      end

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
    # 66: what was asked for is not there (a record, an item, a unit named)
    class NotFound < CallFailed; end
    # 68: the store it is looked for in is not there (no document store here, none of that name)
    class NoStore < CallFailed; end
    # 69: something it needs is missing
    class Missing < CallFailed; end
    # 75: what it was to change is no longer what was read (--if <version>: core's convention, the
    # stale-edit check); read it again
    class Stale < CallFailed; end
    # 77: it needs a person at a terminal (a confirm without yes, or sudo); command is what to run
    class NeedsTerminal < CallFailed; end
    # 124: the API's timeout (ANFS_RPC_TIMEOUT) ended it
    class TimedOut < CallFailed; end

    RemoteError::CODES = {
      -32_700 => ParseError, -32_600 => InvalidRequest, -32_601 => MethodNotFound, -32_602 => InvalidParams,
      -32_001 => Unauthorized, -32_002 => Refused, -32_003 => Busy, -32_004 => NoDetachedCall,
      64 => UsedWrongly, 66 => NotFound, 68 => NoStore, 69 => Missing, 75 => Stale, 77 => NeedsTerminal, 124 => TimedOut
    }.freeze
  end
end
