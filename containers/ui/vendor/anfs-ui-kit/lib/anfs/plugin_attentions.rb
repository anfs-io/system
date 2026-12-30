# frozen_string_literal: true

module Anfs
  # A plugin's sections of Home's "needs you" (Anfs::Plugin's DSL): attention label, path { lines }.
  # Its paths are as it declares them (/items/waiting); what it gives a Home is placed where that
  # Home is (Anfs.place: /admin/items/waiting, /lgat/items/waiting), a path of its own (its first
  # segment one of its prefixes) only: another is a space's (/anfs/items/x, anfs-r569a), as it is.
  module PluginAttentions
    # A section of Home's "needs you": label, the page it links to, and a block giving its lines
    # (Lines, most urgent first; empty when nothing waits). A block that takes an argument is given
    # an organisation's name on its Home (nil on Admin's).
    def attention(label, path, &rows) = attentions << Plugin::Attention.new(label:, path:, rows:)

    def attentions = (@attentions ||= [])

    # Each attention with its lines, kept COUNT_TTL seconds; one whose block failed has none. org:
    # an organisation's name, for a block that takes one (its Home: only its own); a block that
    # takes none is every organisation's, so an organisation's Home leaves it out
    # The attentions' lines are read at once (Anfs::Concurrent)
    def needs_you(org = nil)
      shown = attentions.filter_map do |attention|
        scoped = !attention.rows.parameters.empty?
        [attention, scoped] unless org && !scoped
      end
      Concurrent.map(shown) do |attention, scoped|
        [attention.with(path: Anfs.place(org, attention.path)), attention_lines(attention, org, scoped)]
      end
    end

    # A group of figures on an organisation's Home (dill anfs-l3ntf: wim's Items, its stats now):
    # label, the page it links to, and a block given the organisation's name answering Figures,
    # most telling first (none: the group is not shown)
    def figures(label, path, &rows) = figure_groups << Plugin::Figures.new(label:, path:, rows:)

    def figure_groups = (@figure_groups ||= [])

    # Each group with its figures for an organisation's Home, kept COUNT_TTL seconds, read at once;
    # one whose block failed or answered none is left out. Its own paths placed at the organisation
    def home_figures(org)
      Concurrent.map(figure_groups) do |group|
        figures = cached([:figures, group.path, org], Plugin::COUNT_TTL) do
          Array(group.rows.call(org)).grep(Plugin::Figure).map do |figure|
            figure.with(href: figure.href && own_path?(figure.href) ? Anfs.place(org, figure.href) : figure.href)
          end
        rescue StandardError
          []
        end
        [group.with(path: Anfs.place(org, group.path)), figures]
      end.reject { it.last.empty? }
    end

    # Whether path is one of its own (/items/x: its name's or a branch's), which the ui places
    def own_path?(path) = prefixes.include?(path.to_s[%r{\A/([^/?#]+)}, 1])

    private

    def attention_lines(attention, org, scoped)
      cached([:attention, attention.path, org], Plugin::COUNT_TTL) do
        lines = Array(scoped ? attention.rows.call(org) : attention.rows.call).grep(Plugin::Line)
        lines.map { |line| line.with(href: own_path?(line.href) ? Anfs.place(org, line.href) : line.href) }
      rescue StandardError
        []
      end
    end
  end
end
