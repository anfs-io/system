# frozen_string_literal: true

module Anfs
  # A plugin's navs (Anfs::Plugin's DSL, anfs-nqwgb 2): the rail's entries, each where it goes and its
  # tree. `nav` at the define block's top is an entry; in a nav's block, its child.
  module PluginNavs
    # An entry of the rail's menu (Views::Rail::Menu): its label and page, its count, the rail's section it
    # goes in (:work, :toolkit, :observe or a name of its own) and icon (Views::Rail::ICONS' name,
    # or SVG path data), and its children: Navs (a block of navs under it), or a block giving them
    # when the page is drawn (Navs, or Hashes of the same keys), for a tree that is data (cim's Clusters >
    # Networks > Hosts). A plugin whose navs name no section is one entry in Work, as before anfs/ui
    # 0.25: its label, its first page, the other navs its children.
    Nav = Data.define(:label, :path, :count, :section, :icon, :children) do
      def initialize(label:, path:, count: nil, section: nil, icon: nil, children: []) # rubocop:disable Metrics/ParameterLists
        super(label: label.to_s, path:, count:, section: section&.to_sym, icon:, children:)
      end

      def self.from(value)
        return value if value.is_a?(Nav)

        hash = value.to_h.transform_keys(&:to_sym)
        new(**hash.slice(*(members - [:children])), children: Array(hash[:children]).map { from(it) })
      end

      # Its children now: the block's answer read, else the ones declared
      def kids = children.respond_to?(:call) ? Array(children.call).map { Nav.from(it) } : children

      # It and every child declared, depth first (not a block's: they are read per page)
      def walk = [self, *(children.is_a?(Array) ? children.flat_map(&:walk) : [])]
    end

    # A nav entry; in a nav's block, its child. children: a block giving them per page (Nav#kids).
    def nav(label, path = "/#{name}", count: nil, section: nil, icon: nil, children: nil, &block) # rubocop:disable Metrics/ParameterLists
      kids = children || (block ? nested(&block) : [])
      entry = Nav.new(label:, path:, count:, section:, icon:, children: kids)
      (@nesting&.last || @entries) << entry
      entry
    end

    # The top bar's search box (anfs-hw0r8): its words go to path as ?q= (the first plugin that
    # declares one has the box); label: what the box says it searches. search alone: the one declared
    Search = Data.define(:path, :label)

    def search(path = nil, label: nil)
      return @search unless path

      @search = Search.new(path:, label: label || "Search #{self.label}")
    end

    # The top-level navs (the rail's entries), and every nav declared, depth first (counts, home)
    def entries = @entries.dup
    def navs = @entries.flat_map(&:walk)

    # Whether its navs say where they go in the rail (else one entry in Work: PluginNav)
    def sectioned? = @entries.any?(&:section)

    # A nav's children now: a block's answer kept COUNT_TTL seconds (none when it failed)
    def children(nav)
      return nav.children unless nav.children.respond_to?(:call)

      cached([:children, nav.path], Plugin::COUNT_TTL) do
        nav.kids
      rescue StandardError
        []
      end
    end

    private

    # The navs a nav's block declares
    def nested
      (@nesting ||= []) << []
      yield
      @nesting.last
    ensure
      @nesting.pop
    end
  end
end
