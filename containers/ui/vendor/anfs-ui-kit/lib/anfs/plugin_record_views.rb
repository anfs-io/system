# frozen_string_literal: true

module Anfs
  # A package's own pages for a schema's records (beret, 1z8u88k7lm, T048): every kind has the
  # ui's generic pages from its schema (dsm's ui: a list, a record's page), and a plugin claims a
  # schema's with its own, shown only where the store has the schema (dsm schema list --store):
  #
  #   record_view "anfs/report" do |record, context|    # a record's page: an Anfs::Report
  #     Views::Reports::Show.new(record:, context:)     # a Phlex component, or nil: the generic page
  #   end
  #   record_list "anfs/report", label: "Reports" do |records, context|   # its list: the records
  #     Views::Reports::List.new(records:, context:)
  #   end
  #
  # The schema is its address (<source>/<schema>); the host (the generic pages) asks the plugins
  # for a record's claim with the store's schemas (Plugins#record_view, #record_list): a claim of
  # a schema the store does not have is none there, and a store with the schema and no claim gets
  # the generic page. context: what the host gives (its store, the request's place), the block's
  # own to read. Two plugins claiming one schema's view (or list): the first loaded, the second
  # refused as it loads (Plugins: a claim is one plugin's).
  module PluginRecordViews
    ADDRESS = %r{\A[a-z][a-z0-9-]*/[a-z][a-z0-9-]*\z}
    # A plugin's page for a schema's records: its schema's address, :view or :list, its label (a
    # list's heading, a tab's name), the block, and the plugin
    Claim = Data.define(:schema, :page, :label, :block, :plugin) do
      # The component its block answers for what (a record, or a list's records), nil: none
      def render(what, context) = block.call(what, context)
    end

    def record_view(schema, label: nil, &block) = claim(schema, :view, label, block)
    def record_list(schema, label: nil, &block) = claim(schema, :list, label, block)

    # Its claims, in order
    def record_claims = (@record_claims ||= [])

    private

    def claim(schema, page, label, block)
      schema = schema.to_s
      raise Plugin::Error, "record_#{page} #{schema.inspect}: a schema's address, <source>/<schema>" unless
        ADDRESS.match?(schema)
      raise Plugin::Error, "record_#{page} #{schema}: a block answering a component" unless block

      twice = record_claims.any? { it.schema == schema && it.page == page }
      raise Plugin::Error, "record_#{page} #{schema}: claimed twice" if twice

      (record_claims << Claim.new(schema:, page:, label:, block:, plugin: name)).last
    end

    # The plugins' side: whose claim a store's record has
    module Host
      # The claim of a record's page for a schema (its most specific first: a kind's, then its
      # type's, ["anfs/report", "anfs/document"]), where the store has it (schemas: the store's
      # addresses); nil: the generic page
      def record_view(addresses, schemas:) = record_claim(:view, addresses, schemas)
      def record_list(addresses, schemas:) = record_claim(:list, addresses, schemas)

      # Every claim, each [claim], the plugins' order
      def record_claims = flat_map(&:record_claims)

      private

      def record_claim(page, addresses, schemas)
        held = Array(schemas).map(&:to_s)
        Array(addresses).map(&:to_s).each do |address|
          next unless held.include?(address)

          claim = record_claims.find { it.page == page && it.schema == address }
          return claim if claim
        end
        nil
      end

      # A plugin whose claim another loaded plugin holds is refused (raised as it loads)
      def record_claims_free(plugin)
        plugin.record_claims.each do |claim|
          holder = find { it != plugin && it.record_claims.any? { it.schema == claim.schema && it.page == claim.page } }
          next unless holder

          raise Plugin::Error, "record_#{claim.page} #{claim.schema}: #{holder.name}'s already"
        end
      end
    end
  end
end
