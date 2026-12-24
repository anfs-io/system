# frozen_string_literal: true

module Anfs
  # The kinds register (anfs-x11ls): every kind anfs knows, core's (the kernel's
  # distro/lib/anfs/kinds) and the ones the installed packages declare (package.yml's meta: kinds),
  # read through the toolkit API: `anfs kind list` (anfs.kind.list). Three classes: a
  # resource kind (a source's folder, each resource holding its manifest), a record type (dsm's
  # items, units, docs and register) and a state kind (a machine's working data: organizations,
  # sources, the ui's plugins), no space's page. The ui never reads the register's files.
  #
  #   kinds, error = Anfs::Register.read(rpc)   # [[Kind], nil], or [[], why]
  module Register
    # key: its name (people); type: resource, record or state; noun: one of them (person); tool: the tool
    # that owns it (hrm); manifest: a resource's file (person.yml), nil for a record; package: its
    # package (core for core's); flags: installed, nested, entries
    Kind = Data.define(:key, :type, :noun, :tool, :manifest, :package, :flags) do
      def resource? = type == "resource"
      def state? = type == "state"
      def core? = package == "core"
      # Whose word it is in reserved-names' terms: core's, else its tool's (dsm, agm)
      def whose = core? ? "core" : tool
      def label = key.capitalize
    end

    # [kinds, error]: the register's, else none and why
    def self.read(rpc)
      result = rpc.list("anfs.kind.list")
      return [[], result.error] unless result.ok?

      [result.rows.filter_map { kind(it) }.freeze, nil]
    end

    # A row of `anfs kind list --json` as a Kind; nil for one with no name
    def self.kind(row)
      row = row.to_h.transform_keys(&:to_s)
      key, type, noun, tool, package = row.values_at(*FIELDS).map(&:to_s)
      return if key.empty?

      Kind.new(key:, type:, noun:, tool:, package:, manifest: row["manifest"], flags: Array(row["flags"]).map(&:to_s))
    end

    # The row's text fields, in Kind's order
    FIELDS = %w[kind type noun tool package].freeze
  end
end
