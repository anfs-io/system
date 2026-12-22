# frozen_string_literal: true

require_relative "rpc"
require_relative "clock"
require_relative "read_cache"

module Anfs
  # The catalog's kinds no core tool owns (core AGENTS.md: `blueprints/` and `targets/`, paths.sh's
  # ANFS_CATALOG_KINDS), read through the toolkit API: `anfs catalog list <kind>` (anfs.catalog.list),
  # core's read of every organisation's sources, resolved as core resolves any kind (by <org>/<name>
  # across the organisation's sources in their order; a name two of them define refused). Read
  # only: the tool that applies them is not core's.
  #
  #   catalog = Anfs::Catalog.new(rpc:)
  #   catalog.list("blueprints", "anfs")             # [Resource], by name
  #   catalog.find("blueprints", "anfs", "static-site")
  #
  # A blueprint is its contract (blueprint.yml: description, categories, inputs, outputs) beside one
  # implementation folder per provider (cloudflare/main.tf); a target its target.yml (description,
  # provider, account, config, inputs, credentials: references, shown by name only).
  class Catalog
    KINDS = %w[blueprints targets].freeze
    # What a page says of each, by kind: its label, the noun of one
    LABELS = { "blueprints" => %w[Blueprints blueprint], "targets" => %w[Targets target] }.freeze
    NAME = /\A[a-z0-9][a-z0-9._-]*\z/
    # A list is read again after TTL seconds (core reads the sources' files: a fraction of a second),
    # served meanwhile (Anfs::ReadCache: stale while revalidate, as every read of a page's)
    TTL = 15

    # address: <org>/<name>; source: the source that holds it (anfs/extensions); dir: its directory;
    # spec: its file, parsed (a Hash; {} when it could not be); error: why it is refused;
    # implementations: a blueprint's folders, each [provider, [file, ...]]
    Resource = Data.define(:kind, :name, :org, :source, :dir, :spec, :error, :implementations) do
      def address = "#{org}/#{name}"
      def description = spec["description"].to_s
      def categories = Array(spec["categories"]).map(&:to_s)
      def provider = spec["provider"].to_s
      def status = error ? "refused" : "ok"
      # The keys of a mapping in its file (inputs, outputs, config, credentials): {name => Hash or value}
      def map(key) = spec[key].is_a?(Hash) ? spec[key] : {}
    end

    def self.kind?(key) = KINDS.include?(key)

    def initialize(rpc: RPC.new, clock: Clock::REAL)
      @rpc = rpc
      @cache = ReadCache.new(clock:)
      @mutex = Mutex.new
      @last = {} # kind => [Resource]: the last good list
    end

    # An organisation's resources of a kind, by name
    def list(kind, org) = read(kind).first.select { it.org == org.to_s }.sort_by(&:name)

    def find(kind, org, name) = (list(kind, org).find { it.name == name } if NAME.match?(name.to_s))

    # Why the kind could not be read (the last good list is kept), or nil
    def error(kind) = read(kind).last

    private

    # [rows, error]
    def read(kind) = @cache.cached([:catalog, kind], TTL) { fresh(kind) }

    # [rows, error]: core's list, else the last good one (none) and why
    def fresh(kind)
      result = @rpc.list { it.anfs.catalog.list(kind:) }
      return [@mutex.synchronize { @last[kind] } || [], result.error] unless result.ok?

      rows = Array(result.rows).map { resource(kind, it) }
      @mutex.synchronize { @last[kind] = rows }
      [rows, nil]
    end

    def resource(kind, row)
      Resource.new(kind:, name: row.name.to_s, org: row.organization.to_s, source: row.source.to_s, dir: row.path.to_s,
                   spec: mapping(row.spec), error: row.error, implementations: implementations(row.implementations))
    end

    def mapping(value) = value.is_a?(Hash) ? value : {}

    def implementations(value) = mapping(value).map { |name, files| [name.to_s, Array(files)] }.sort
  end
end
