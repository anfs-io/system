# frozen_string_literal: true

require_relative "catalog"
require_relative "skill_filters"

module Anfs
  # An organisation's catalog lists (anfs-ky0g6: /<org>/packages, /<org>/containers, /<org>/images,
  # /<org>/skills, then a list per resource kind of the kinds register the ui has no page of its
  # own for: /<org>/blueprints, /<org>/targets, /<org>/people, ...), one model for each kind: an
  # Anfs::Facets over the kind's rows in the organisation's namespace (a polled kind's, KINDS here:
  # Anfs::KINDS; any other read in place, Anfs::Catalog), each as a Row: its name (the address
  # without the organisation), its status, what it says of itself, its tags (a package's or a
  # resource's categories, a target's provider).
  #
  #   rows = Anfs::CatalogFilters.rows("packages", "anfs", store:, catalog:)
  #   filters = Anfs::CatalogFilters.for("packages").parse(request.query_string, rows)
  #
  #   /anfs/packages?status=installed&tag=pde&q=ruby&sort=name&dir=asc
  class CatalogFilters < Facets
    # The polled kinds an organisation's pages list (in the rail's order, the catalog's after them),
    # those of them this ui has (a plugin's, pcm's containers and pmm's images, only when its package
    # is installed), and the facet a kind has for its tags
    POLLED = %w[packages containers images skills].freeze
    def self.kinds = POLLED.select { Anfs::KINDS.key?(it) }
    TAGS = { "packages" => "Category", "blueprints" => "Category", "targets" => "Provider" }.freeze

    # name: its address without the organisation; address: the whole (anfs/ruby); record: the
    # kind's row (a polled kind's) or the catalog's Resource
    Row = Data.define(:key, :name, :address, :status, :description, :tags, :record)

    # The kind's label: a polled kind's, else its name capitalised (the register's kinds)
    def self.label(key) = kinds.include?(key) ? Anfs::KINDS.fetch(key).label : key.capitalize

    # Whether the kind is read in place (Anfs::Catalog), not polled
    def self.catalog?(key) = !kinds.include?(key)

    # The organisation's rows of a kind
    def self.rows(key, org, store:, catalog:)
      return catalog.list(key, org).map { of_resource(it) } if catalog?(key)

      store.rows(key).filter_map { of_row(key, it, org.to_s) if owner(key, it) == org.to_s }
    end

    def self.of_row(key, row, org)
      kind = Anfs::KINDS.fetch(key)
      address = row.public_send(kind.id).to_s
      Row.new(key:, name: address.delete_prefix("#{org}/"), address:, status: kind.status[row].to_s,
              description: describe(key, row), tags: tags(key, row), record: row)
    end

    # A skill's organisation is its source's (a linked one's address; an npx skill is a repo's,
    # never an organisation's); any other kind's its address's first segment
    def self.owner(key, row)
      return SkillFilters.source(row) if key == "skills" && row.how != "npx"
      return nil if key == "skills"

      Organizations.owner(row.public_send(Anfs::KINDS.fetch(key).id))
    end

    def self.describe(key, row)
      case key
      when "packages", "containers" then row.description.to_s
      when "images" then [row.arch, row.backend].compact.join(", ")
      when "skills" then row.how.to_s
      else ""
      end
    end

    def self.tags(key, row) = key == "packages" ? Array(row.categories).map(&:to_s) : []

    def self.of_resource(res)
      tags = res.kind == "targets" ? [res.provider].reject(&:empty?) : res.categories
      Row.new(key: res.kind, name: res.name, address: res.address, status: res.status,
              description: res.description, tags:, record: res)
    end

    # The model for a kind: its tags facet labelled as the kind names them
    def self.for(key)
      @for ||= {}
      @for[key] ||= Class.new(self) do
        facet "status", "Status", order: :count
        facet "tag", TAGS[key], value: :tags.to_proc if TAGS.key?(key)
        sorts COLUMNS, default: %w[name asc]
      end
    end

    COLUMNS = [
      Sort::Column.new(key: "name", label: "Name", value: :name.to_proc),
      Sort::Column.new(key: "status", label: "Status", value: :status.to_proc),
      Sort::Column.new(key: "description", label: "About", value: :description.to_proc)
    ].freeze

    # The rows the facets and the search match, in the order asked for
    def apply = @apply ||= sort.apply(super.sort_by { it.name.to_s })

    private

    def text(row) = [row.address, row.description, *row.tags, row.status].join(" ").downcase
  end
end
