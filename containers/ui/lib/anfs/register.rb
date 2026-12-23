# frozen_string_literal: true

require_relative "rpc"

module Anfs
  # The kinds register (anfs-x11ls): every kind anfs knows, core's (the kernel's
  # distro/lib/anfs/kinds) and the ones the installed packages declare (package.yml's meta: kinds),
  # read through the toolkit API: `anfs catalog kinds` (anfs.catalog.kinds). Two classes: a
  # resource kind (a source's folder, each resource holding its manifest) and a record type (dsm's
  # items, units, docs and register). The ui never reads the register's files.
  #
  #   kinds, error = Anfs::Register.read(rpc)   # [[Kind], nil], or [[], why]
  module Register
    # key: its name (people); type: resource or record; noun: one of them (person); tool: the tool
    # that owns it (hrm); manifest: a resource's file (person.yml), nil for a record; package: its
    # package (core for core's); flags: installed, nested, entries
    Kind = Data.define(:key, :type, :noun, :tool, :manifest, :package, :flags) do
      def resource? = type == "resource"
      def core? = package == "core"
      # Whose word it is in reserved-names' terms: core's, else its tool's (dsm, agm)
      def whose = core? ? "core" : tool
      def label = key.capitalize
    end

    # [kinds, error]: the register's, else none and why
    def self.read(rpc)
      result = rpc.list("anfs.catalog.kinds")
      return [[], result.error] unless result.ok?

      [result.rows.filter_map { kind(it) }.freeze, nil]
    end

    # A row of `anfs catalog kinds --json` as a Kind; nil for one with no name
    def self.kind(row)
      row = row.to_h.transform_keys(&:to_s)
      key, type, noun, tool, package = row.values_at(*FIELDS).map(&:to_s)
      return if key.empty?

      Kind.new(key:, type:, noun:, tool:, package:, manifest: row["manifest"], flags: Array(row["flags"]).map(&:to_s))
    end

    # The row's text fields, in Kind's order
    FIELDS = %w[kind class noun tool package].freeze
  end
end
