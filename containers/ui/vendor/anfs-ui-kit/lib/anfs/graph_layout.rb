# frozen_string_literal: true

# Ported from Backlog.md 2.1.1's layoutFlow (src/web/lib/flow-layout.ts; elk, anfs-m8uj0, Q6),
# under its licence:
#
#   MIT License
#
#   Copyright (c) 2025 Backlog.md
#
#   Permission is hereby granted, free of charge, to any person obtaining a copy of this software
#   and associated documentation files (the "Software"), to deal in the Software without
#   restriction, including without limitation the rights to use, copy, modify, merge, publish,
#   distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
#   Software is furnished to do so, subject to the following conditions:
#
#   The above copyright notice and this permission notice shall be included in all copies or
#   substantial portions of the Software.
#
#   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING
#   BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
#   NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
#   DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
#   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

module Anfs
  # Where the item graph's cards and edges go (Views::GraphMap draws them): the open items as
  # columns of distance (a node's step, wim's depth: the longest chain of open items before it; 0
  # can start now), each chain of dependent items in its own band of rows, so unrelated chains never
  # interleave (the recommended item's chain first); a fork reserves rows for its children side by
  # side; an edge a cubic curve from a card's right edge to the next card's left, one that skips a
  # column and would cross a card dropping to a free row under its chain. Server-side, so the page
  # reads with no script, on a fixed grid.
  #
  #   layout = Anfs::GraphLayout.new(nodes, recommended: "anfs-a1")  # nodes: [Node], by step
  #   layout.positions["anfs-a1"]  # => Position(x: 0, y: 36)
  #   layout.links                 # => [Link(from:, to:, line: "M194,78 C...", x:, y:)]
  #   layout.path("anfs-a2")       # => the node, its ancestors and its descendants (no siblings)
  #
  # A node's blockers are the ids in its way that are nodes here (an entry of another store's, or
  # closed, is not). Apart from the map: independent (no edge either way, step 0) and unresolved
  # (no step: a cycle; or a step with no edge in the map, its blocker outside it).
  class GraphLayout
    CARD_WIDTH = 194
    CARD_HEIGHT = 84
    GAP = 40
    COLUMN = CARD_WIDTH + GAP
    ROW = CARD_HEIGHT + 14
    HEADER = 36

    Node = Data.define(:id, :step, :blockers) do
      def initialize(id:, step:, blockers: []) = super(id: id.to_s, step:, blockers: Array(blockers).map(&:to_s))
    end
    Position = Data.define(:x, :y)
    Link = Data.define(:from, :to, :line, :x, :y)

    attr_reader :positions, :links, :independent, :stalled, :height, :recommended

    def initialize(nodes, recommended: nil)
      # by step, the unresolved last, otherwise in the order given (as Backlog.md's are sorted)
      @nodes = nodes.each_with_index.sort_by { |node, index| [node.step || Float::INFINITY, index] }.map(&:first)
      @recommended = recommended&.to_s
      @parents = @nodes.to_h { [it.id, it.blockers] }
      @children = {}
      @positions = {}
      @links = []
      @columns = {}
      layout
    end

    # { step => [ids] }, by step
    def columns = @columns.sort.to_h

    def steps = @columns.keys.sort

    def width = @columns.empty? ? 0 : ((steps.max + 1) * COLUMN) - GAP

    def ancestors(id) = reachable(id, @parents)
    def descendants(id) = reachable(id, @children)

    # Each direction walked alone, so selecting an item never lights its siblings
    def path(id) = Set[id.to_s] | ancestors(id) | descendants(id)

    def children(id) = @children.fetch(id.to_s, [])

    private

    def layout
      rows = reserve_rows
      connected = classify
      @height = HEADER
      until connected.empty?
        chain = chain_of(connected.values.first, connected)
        place(chain, rows)
        connect(chain)
      end
    end

    # A fork needs enough rows to show its children side by side: walking the nodes in reverse, a
    # parent's rows are the sum of its single-parent children's
    def reserve_rows
      @nodes.reverse_each.with_object({}) do |node, rows|
        node.blockers.each do |id|
          (@children[id] ||= []) << node.id
          rows[id] = rows.fetch(id, 0) + rows.fetch(node.id, 1) if node.step && node.blockers.size == 1
        end
      end
    end

    # The connected nodes (any edge), the recommended first; the rest independent or unresolved
    def classify
      @independent = []
      @stalled = []
      first = @nodes.each_with_index.sort_by { |node, index| [node.id == @recommended ? 0 : 1, index] }.map(&:first)
      first.each_with_object({}) do |node, connected|
        edges = node.blockers.any? || @children.key?(node.id)
        if node.step && edges then connected[node.id] = node
        elsif node.step&.zero? then @independent << node.id
        else @stalled << node.id
        end
      end
    end

    # A connected component, both ways, taken out of connected
    def chain_of(first, connected)
      ids = [first.id]
      seen = Set[first.id]
      chain = []
      ids.each do |id| # grows as it walks
        node = connected.delete(id) or next
        chain << node
        (node.blockers + children(id)).each { ids << it if seen.add?(it) }
      end
      chain.each_with_index.sort_by { |node, index| [node.step || 0, index] }.map(&:first)
    end

    # Each card's y centred on its parents', below the next free row of its column
    def place(chain, rows)
      top = @height
      next_row = {}
      chain.each do |node|
        step = node.step || 0
        offset = ((rows.fetch(node.id, 1) - 1) * ROW) / 2.0
        parent_y = node.blockers.map { @positions[it]&.y || top }
        center = parent_y.empty? ? top : (parent_y.min + parent_y.max) / 2.0
        parent = node.blockers.first
        lone = parent && parent_y.size == 1
        first_row = lone ? center - (((rows.fetch(parent, 1) - 1) * ROW) / 2.0) : center - offset
        y = [next_row.fetch(step, top), first_row].max + offset
        @positions[node.id] = Position.new(x: step * COLUMN, y: tidy(y))
        next_row[step] = y + offset + ROW
        @height = [@height, tidy(y + offset + ROW)].max
        (@columns[step] ||= []) << node.id
      end
    end

    def connect(chain)
      chain.each do |node|
        finish = @positions.fetch(node.id)
        node.blockers.each do |from|
          start = @positions[from] or next
          @links << Link.new(from:, to: node.id, line: connector(start, finish),
                             x: finish.x - 3, y: tidy(finish.y + (CARD_HEIGHT / 2.0)))
        end
      end
    end

    # A dependency can skip a whole step: its long segment stays horizontal, and when that would
    # cross a card it runs in the free row under the chain
    def connector(start, finish)
      x = start.x + CARD_WIDTH
      y = tidy(start.y + (CARD_HEIGHT / 2.0))
      dest = tidy(finish.y + (CARD_HEIGHT / 2.0))
      bend = finish.x - GAP
      line = "M#{x},#{y}"
      if x < bend
        crosses = @positions.values.any? do |p|
          p.x > start.x && p.x < finish.x && y >= p.y && y <= p.y + CARD_HEIGHT
        end
        return "#{line} h16 V#{tidy(@height - 7)} H#{bend} h16 V#{dest} H#{finish.x - 3}" if crosses

        line += " H#{bend}"
      end
      "#{line} C#{bend + 24},#{y} #{finish.x - 24},#{dest} #{finish.x - 3},#{dest}"
    end

    def reachable(id, edges)
      queue = edges.fetch(id.to_s, []).dup
      found = Set.new(queue)
      queue.each { |next_id| edges.fetch(next_id, []).each { queue << it if found.add?(it) } } # grows as it walks
      found.delete(id.to_s)
      found
    end

    # A coordinate as the SVG writes it: a whole number without its .0
    def tidy(value) = value == value.to_i ? value.to_i : value.round(1)
  end
end
