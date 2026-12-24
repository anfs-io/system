# frozen_string_literal: true

# fleet's plugin's model: what its reads answered, shaped for its views (fleet.show and fleet.node.show
# a JSON object, fleet.node.list a list: the SDK does not type them yet, their JSON as it is), and
# where this ui is on the tailnet (tsm serve list)
module FleetUi
  # A node's name in an address: what fleet node list's folders are (letters, digits, . _ -)
  NAME = /[a-z0-9][a-z0-9._-]*/i

  module_function

  # A typed object (the SDK's Result); a list is an Array of them
  OBJECT = Anfs::SDK::Result::Instance

  # The result when it is the shape asked for (OBJECT or Array; or failed), else a failure saying what it is not
  def shaped(result, shape)
    return result if !result.ok? || result.rows.is_a?(shape)

    Anfs::Result.new(rows: nil, error: "expected a JSON #{shape == Array ? "list" : "object"}", exit_code: 0)
  end

  # Where this ui is on the person's tailnet, so a phone can open it: `tsm serve list` (tsm's read)
  # is every URL tailscale serve serves from this host and the local target it reaches. The ui's own
  # are those whose target's port is the one it listens on (ANFS_UI_PORT, anfs ui's); the others (a
  # VM's ui on :8443) are listed apart. Never raises: no tsm, a refusal or no tailscale is a Snapshot
  # with its error, and nothing served is none.
  module Tailnet
    METHOD = "tsm.serve.list"

    Served = Data.define(:url, :target, :port, :host, :funnel, :online)

    # mine: this ui's URLs; others: what else this machine serves; error: why it is not known (nil
    # when it is); port: the port mine are matched by
    Snapshot = Data.define(:mine, :others, :error, :port) do
      def known? = error.nil?
      def served? = mine.any?
      def online? = mine.all?(&:online)
      def funnel? = mine.any?(&:funnel)
      def url = mine.first&.url
    end

    module_function

    def port(env = ENV) = (env["ANFS_UI_PORT"].to_s[/\A\d+\z/] || env["PORT"].to_s[/\A\d+\z/] || "9292").to_i

    def snapshot(result, port = self.port)
      return Snapshot.new(mine: [], others: [], error: result.error.to_s, port:) unless result.ok?

      mine, others = Array(result.rows).filter_map { served(it) }.partition { it.port == port }
      Snapshot.new(mine:, others:, error: nil, port:)
    end

    # A row of tsm serve list (typed by the SDK, or its JSON); nil for one that is not a web URL
    def served(row)
      row = fields(row)
      return unless row["url"].to_s.start_with?("https://", "http://")

      Served.new(url: row["url"].to_s, target: row["target"].to_s, port: row["port"]&.to_i, host: row["host"].to_s,
                 funnel: row["funnel"] == true, online: row["online"] != false)
    end

    # A row's fields as a Hash of strings (a typed row's to_h)
    def fields(row) = (row.respond_to?(:to_h) ? row.to_h : {}).transform_keys(&:to_s)
  end
end

require_relative "../views/nodes"
require_relative "../views/phone"
