# frozen_string_literal: true

module Anfs
  # A plugin's sections of Home's "needs you" (Anfs::Plugin's DSL): attention label, path { lines }.
  # Its paths are as it declares them (/items/waiting); what it gives a Home is placed where that
  # Home is (Anfs.place: /admin/items/waiting, /lgat/items/waiting).
  module PluginAttentions
    # A section of Home's "needs you": label, the page it links to, and a block giving its lines
    # (Lines, most urgent first; empty when nothing waits). A block that takes an argument is given
    # an organisation's name on its Home (nil on Admin's).
    def attention(label, path, &rows) = attentions << Plugin::Attention.new(label:, path:, rows:)

    def attentions = (@attentions ||= [])

    # Each attention with its lines, kept COUNT_TTL seconds; one whose block failed has none. org:
    # an organisation's name, for a block that takes one (its Home: only its own); a block that
    # takes none is every organisation's, so an organisation's Home leaves it out
    def needs_you(org = nil)
      attentions.filter_map do |attention|
        scoped = !attention.rows.parameters.empty?
        next if org && !scoped

        [attention.with(path: Anfs.place(org, attention.path)), attention_lines(attention, org, scoped)]
      end
    end

    private

    def attention_lines(attention, org, scoped)
      cached([:attention, attention.path, org], Plugin::COUNT_TTL) do
        lines = Array(scoped ? attention.rows.call(org) : attention.rows.call).grep(Plugin::Line)
        lines.map { |line| line.with(href: Anfs.place(org, line.href)) }
      rescue StandardError
        []
      end
    end
  end
end
