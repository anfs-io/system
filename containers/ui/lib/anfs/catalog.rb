# frozen_string_literal: true

require "yaml"
require_relative "kinds"

module Anfs
  # The catalog's kinds no core tool owns (core AGENTS.md: `blueprints/` and `targets/`, paths.sh's
  # ANFS_CATALOG_KINDS): read here where they are, in an organisation's sources, read only. No tool
  # lists them (pim, outside core, applies them), so the ui reads each source's directory as the
  # Sources kind has it (anfs source list's path), resolved as core resolves any kind: by
  # <org>/<name> across the organisation's sources in their order, the first source holding a name
  # winning, a name two of them define refused.
  #
  #   catalog = Anfs::Catalog.new(store:)
  #   catalog.list("blueprints", "anfs")             # [Resource], by name
  #   catalog.find("blueprints", "anfs", "static-site")
  #
  # A blueprint is its contract (blueprint.yml: description, categories, inputs, outputs) beside one
  # implementation folder per provider (cloudflare/main.tf); a target its target.yml (description,
  # provider, account, config, inputs, credentials: references, shown by name only).
  class Catalog
    # A kind and the file each of its resources holds (resolve.sh's anfs_kind_marker)
    MARKERS = { "blueprints" => "blueprint.yml", "targets" => "target.yml" }.freeze
    # What a page says of each, by kind: its label, the noun of one
    LABELS = { "blueprints" => %w[Blueprints blueprint], "targets" => %w[Targets target] }.freeze
    NAME = /\A[a-z0-9][a-z0-9._-]*\z/

    # address: <org>/<name>; source: the source that holds it (anfs/extensions); dir: its directory;
    # spec: its file, parsed (a Hash; {} when it could not be); error: why it could not be read, or
    # why it is refused; implementations: a blueprint's folders, each [provider, [file, ...]]
    Resource = Data.define(:kind, :name, :org, :source, :dir, :spec, :error, :implementations) do
      def address = "#{org}/#{name}"
      def description = spec["description"].to_s
      def categories = Array(spec["categories"]).map(&:to_s)
      def provider = spec["provider"].to_s
      def status = error ? "refused" : "ok"
      # The keys of a mapping in its file (inputs, outputs, config, credentials): {name => Hash or value}
      def map(key) = spec[key].is_a?(Hash) ? spec[key] : {}
    end

    def self.kind?(key) = MARKERS.key?(key)

    # store: the Sources kind's rows (their organisation, path and order)
    def initialize(store:)
      @store = store
    end

    # An organisation's resources of a kind, by name; [] when none of its sources has the kind
    def list(kind, org)
      found = {}
      sources(org).each do |row|
        each_in(kind, row) { |name, dir| (found[name] ||= []) << [row.source, dir] }
      end
      found.sort.map { |name, held| resource(kind, org, name, held) }
    end

    def find(kind, org, name) = (list(kind, org).find { it.name == name } if NAME.match?(name.to_s))

    # Whether a source of the organisation could not be read here (a path this ui cannot reach:
    # the container mounts only the sources under the anfs data home)
    def unreadable(org) = sources(org).reject { File.directory?(it.path.to_s) }.map(&:source)

    private

    def sources(org) = @store.rows("sources").select { Anfs.org_of(it) == org.to_s }

    def each_in(kind, row)
      base = File.join(row.path.to_s, kind)
      return unless File.directory?(base)

      Dir.children(base).sort.each do |name|
        dir = File.join(base, name)
        yield name, dir if NAME.match?(name) && File.file?(File.join(dir, MARKERS.fetch(kind)))
      end
    end

    def resource(kind, org, name, held)
      source, dir = held.first
      spec, error = parse(File.join(dir, MARKERS.fetch(kind)))
      if held.size > 1
        error = "defined by two of #{org}'s sources (#{held.map(&:first).join(", ")}): core refuses the name"
      end
      Resource.new(kind:, name:, org:, source:, dir:, spec:, error:,
                   implementations: kind == "blueprints" ? implementations(dir) : [])
    end

    def parse(file)
      spec = YAML.safe_load_file(file, permitted_classes: [], aliases: false)
      spec.is_a?(Hash) ? [spec, nil] : [{}, "#{File.basename(file)} is not a mapping"]
    rescue Psych::Exception, SystemCallError => e
      [{}, "#{File.basename(file)}: #{e.message.lines.first&.strip}"]
    end

    # Each implementation folder (a provider's) and its files
    def implementations(dir)
      Dir.children(dir).sort.filter_map do |provider|
        path = File.join(dir, provider)
        next unless File.directory?(path) && NAME.match?(provider)

        files = Dir.children(path).sort.select { File.file?(File.join(path, it)) }
        [provider, files] unless files.empty?
      end
    end
  end
end
