# frozen_string_literal: true

require_relative "register"

module Anfs
  # The kinds of the kinds register (Anfs::Register: core's and the installed packages') and their
  # resources, read through the toolkit API: `anfs kind list` (anfs.kind.list) and `anfs
  # catalog list` (anfs.catalog.list, every kind in one call: a call is ~3 s however many kinds it
  # lists, and Home's counts would ask eight at once), core's read of every organisation's
  # sources, resolved as core resolves any kind (by <org>/<name> across the organisation's sources
  # in their order; a name two of them define refused). Read only: the tool that applies them is
  # not core's. The ui lists in place every resource kind it has no page of its own for
  # (OrganizationRoutes#catalog_keys: blueprints, targets, people, reports, ...).
  #
  #   catalog = Anfs::Catalog.new(rpc:)
  #   catalog.kinds                                  # [Register::Kind], the register's order
  #   catalog.list("blueprints", "anfs")             # [Resource], by name
  #   catalog.find("blueprints", "anfs", "static-site")
  #
  # A blueprint is its contract (blueprint.yml: description, categories, inputs, outputs) beside one
  # implementation folder per provider (cloudflare/main.tf); a target its target.yml (description,
  # provider, account, config, inputs, credentials: references, shown by name only); any other
  # kind its manifest, as it says.
  class Catalog
    NAME = /\A[a-z0-9][a-z0-9._-]*\z/
    # A list is read again after TTL seconds (core reads the sources' files: ~3 s here, jersey
    # anfs-6deiy), served meanwhile (Anfs::ReadCache: stale while revalidate, as every read of a page's)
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

    def initialize(rpc: RPC.new, clock: Clock::REAL)
      @rpc = rpc
      @cache = ReadCache.new(clock:)
      @mutex = Mutex.new
      @last = {} # :kinds, the register's; :catalog, {kind => [Resource]}: the last good lists
    end

    # The register's kinds (the last good list while it cannot be read; none before)
    def kinds = @cache.cached([:kinds], TTL) { fresh_kinds }.first

    # Its resource kinds, but those given (the ui's own pages)
    def resource_kinds(except: []) = kinds.select { it.resource? && !except.include?(it.key) }

    def kind(key) = kinds.find { it.key == key.to_s }

    # An organisation's resources of a kind, by name
    def list(kind, org) = read(kind).first.select { it.org == org.to_s }.sort_by(&:name)

    def find(kind, org, name) = (list(kind, org).find { it.name == name } if NAME.match?(name.to_s))

    # Why the kind could not be read (the last good list is kept), or nil
    def error(kind) = read(kind).last

    private

    # [rows, error]: the kind's, of the one read of every kind
    def read(kind)
      by_kind, error = @cache.cached([:catalog], TTL) { fresh }
      [by_kind.fetch(kind.to_s, []), error]
    end

    def fresh_kinds
      kinds, error = Register.read(@rpc)
      return [@mutex.synchronize { @last[:kinds] } || [], error] if error

      @mutex.synchronize { @last[:kinds] = kinds }
      [kinds, nil]
    end

    # [{kind => rows}, error]: core's list of every kind, else the last good one (none) and why
    def fresh
      result = @rpc.list { it.anfs.catalog.list }
      return [@mutex.synchronize { @last[:catalog] } || {}, result.error] unless result.ok?

      by_kind = by_kind(result.rows)
      @mutex.synchronize { @last[:catalog] = by_kind }
      [by_kind, nil]
    end

    # {kind => [Resource]}
    def by_kind(rows) = Array(rows).group_by { it.kind.to_s }.to_h { |kind, of| [kind, of.map { resource(kind, it) }] }

    def resource(kind, row)
      Resource.new(kind:, name: row.name.to_s, org: row.organization.to_s, source: row.source.to_s, dir: row.path.to_s,
                   spec: mapping(row.spec), error: row.error, implementations: implementations(row.implementations))
    end

    def mapping(value) = value.is_a?(Hash) ? value : {}

    def implementations(value) = mapping(value).map { |name, files| [name.to_s, Array(files)] }.sort
  end
end
