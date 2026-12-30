# frozen_string_literal: true

require "json"

module Anfs
  module SDK
    # One line of a streaming call (a call.output JSON-RPC notification): out, a line of its text, or data,
    # an action's JSON object (core's log.sh: item, info, note, warning, summary, next; table.sh:
    # result); stream, the tool's stream it came on ("stdout" or "stderr"; nil from an anfs before
    # 0.52)
    Output = Data.define(:out, :data, :stream) do
      def self.from(params) = new(out: params["out"], data: params["data"], stream: params["stream"])

      def initialize(out: nil, data: nil, stream: nil) = super

      def stderr? = stream == "stderr"

      # The line the tool prints for a person at a terminal
      def line
        return out.to_s unless data
        return data.to_s unless data.is_a?(Hash)
        return "  #{data.values_at("item", "status", "detail").compact.join("  ")}" if data.key?("item")

        prefixed = %w[next warning].find { data.key?(it) }
        return "#{prefixed}: #{data[prefixed]}" if prefixed

        text = data["summary"] || data["info"] || data["note"]
        text ? text.to_s : JSON.generate(data.fetch("result", data))
      end

      def to_s = line
    end
  end
end
