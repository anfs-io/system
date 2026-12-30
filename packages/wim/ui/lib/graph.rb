# frozen_string_literal: true

module WimUi
  module_function

  # Whether wim says an open item waits on an open one (its blocked_by_ids; FORMAT.md 7.1)
  def blocked?(item) = item.blocked == true

  # The Blocked filter's value: yes or no for an open item (wim says), none for a closed one or
  # where wim says nothing
  def blocked_value(item)
    return if Workflow.closed?(item.state) || item.blocked.nil?

    blocked?(item) ? "yes" : "no"
  end

  # The entries of an item's blocked_by_ids still in its way: those whose state (states: id =>
  # state, the items the page has) is not closed (Workflow); one the page does not have counts, as
  # wim counts it (unknown is not done). Which are open is a filter, never a field (FORMAT.md 7.1)
  def in_the_way(item, states = {}) = Array(item.blocked_by_ids).reject { Workflow.closed?(states[it]) }

  # What a blocked item waits on, as its tooltip says it
  def waits_on(item, states = {}) = "Waits on #{in_the_way(item, states).join(", ")}"

  # The dependency graph of blocked_by_ids (anfs-rbv2c): wim graph show <id>|--unit <u> --json's rows
  # (one per item: depth, unblocks, state, title, blocked_by_ids, blocked, cycle, root), as the layers the
  # page lists and the Mermaid flowchart it draws (anfs/ui's Views::Markdown draws a mermaid fence:
  # anfs-zc5w2). wim's --format mermaid draws the same; the page builds its own from the rows, as
  # a read through anfs rpc is JSON.
  module Graph
    TITLE_MAX = 48
    # What a node's look says: closed faded, blocked dashed, another store's (or a missing) entry
    # dotted, the page's own item thick
    CLASSES = ["classDef done stroke-dasharray:3 3,opacity:0.6",
               "classDef blocked stroke-width:2px,stroke-dasharray:6 3",
               "classDef ext stroke-dasharray:2 2,opacity:0.7",
               "classDef cycle stroke-width:3px",
               "classDef root stroke-width:3px"].freeze

    module_function

    # Whether there is a graph to show: more than the item itself, or an entry of another store
    def any?(rows) = rows.size > 1 || rows.any? { Array(it.blocked_by_ids).any? }

    # The open items by depth (layer 0 can start; a layer's items may run side by side), then the
    # closed ones: [[depth or nil, rows]], in wim's order within each
    def layers(rows) = rows.group_by(&:depth).sort_by { |depth, _| depth.nil? ? Float::INFINITY : depth }

    # A Mermaid node's id: the item's id, every other character _
    def node(id) = id.to_s.gsub(/[^A-Za-z0-9]/, "_")

    # A label's text as Mermaid takes it in quotes: its quotes and angle brackets as entities
    def text(value) = value.to_s.gsub('"', "#quot;").gsub("<", "#lt;").gsub(">", "#gt;")

    def title(row)
      t = row.title.to_s
      t.length > TITLE_MAX ? "#{t[0, TITLE_MAX - 1]}…" : t
    end

    def label(row)
      facts = [row.state]
      if row.depth
        facts << "depth #{row.depth}"
        facts << "unblocks #{row.unblocks_count}" if row.unblocks_count.to_i.positive?
      end
      "#{text(row.id)}: #{text(title(row))}<br/>#{facts.join(", ")}"
    end

    # The entries of a row still in its way: one shown here by its row's state; one that is not (another
    # store's, or none) when wim says the row is blocked (unknown is not done)
    def in_the_way(row, rows)
      states = rows.to_h { [it.id, it.state] }
      Array(row.blocked_by_ids).select { states.key?(it) ? !Workflow.closed?(states[it]) : row.blocked == true }
    end

    # The rows as a Mermaid flowchart, left to right: an edge from what blocks to what it blocks
    def mermaid(rows)
      ids = rows.to_set(&:id)
      lines = ["flowchart LR"]
      lines.concat(rows.map { %(  #{node(it.id)}["#{label(it)}"]) })
      rows.each { |row| lines.concat(edges(row, ids)) }
      lines.concat(CLASSES.map { "  #{it}" })
      lines.concat(classes(rows))
      lines.join("\n")
    end

    # Its edges in: from each item of its blocked_by_ids shown here, or a node of its own for one that
    # is not (another store's, or none), dotted, saying whether it is in the way
    def edges(row, ids)
      Array(row.blocked_by_ids).map do |entry|
        if ids.include?(entry)
          "  #{node(entry)} --> #{node(row.id)}"
        else
          way = row.blocked == true ? "in the way" : "done"
          ext = node("x_#{entry}")
          %(  #{ext}(["#{text(entry)}: #{way}"]) -.-> #{node(row.id)}\n  class #{ext} ext)
        end
      end
    end

    # Which rows each class is for
    KINDS = { "done" => ->(row) { row.depth.nil? }, "blocked" => ->(row) { row.depth && row.blocked },
              "cycle" => lambda(&:cycle), "root" => lambda(&:root) }.freeze

    def classes(rows)
      KINDS.filter_map do |name, test|
        members = rows.select(&test)
        "  class #{members.map { node(it.id) }.join(",")} #{name}" unless members.empty?
      end
    end
  end
end
