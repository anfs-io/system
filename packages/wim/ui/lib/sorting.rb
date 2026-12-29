# frozen_string_literal: true

module WimUi
  # The list's order (anfs-6vcb): its columns as the ui's Anfs::Sort reads them, the default, and
  # what a column's value is (lib/wim_ui.rb's reading of wim's JSON, continued)

  module_function

  # When an item last changed, as far as wim list says: closed_at, else created_at (ISO times)
  def updated(item) = [item.closed_at, item.created_at].compact.map { iso(it) }.max

  # The list's columns, each sortable by its header on the server (Anfs::Sort, anfs-6vcb): the state
  # by the board's order (active, ready, draft, done, dropped), the priority as a number (none last
  # either way), who it waits on (you), updated by date
  STATE_RANK = GROUP_ORDER.each_with_index.to_h
  SORT_COLUMNS = [
    Anfs::Sort::Column.new(key: "id", label: "ID", value: lambda(&:id)),
    Anfs::Sort::Column.new(key: "title", label: "Title", value: lambda(&:title)),
    Anfs::Sort::Column.new(key: "state", label: "State", type: "number",
                           value: ->(item) { STATE_RANK.fetch(column(item), GROUP_ORDER.size).to_s }),
    Anfs::Sort::Column.new(key: "kind", label: "Kind", value: lambda(&:kind)),
    Anfs::Sort::Column.new(key: "priority", label: "Priority", type: "number",
                           value: ->(item) { item.priority&.to_s }),
    Anfs::Sort::Column.new(key: "unit", label: "Unit", value: lambda(&:unit_id)),
    Anfs::Sort::Column.new(key: "waiting", label: "Waiting on", value: ->(item) { waiting_on(item) }),
    Anfs::Sort::Column.new(key: "updated", label: "Updated", type: "time", value: ->(item) { updated(item) })
  ].freeze
  # The default: the most urgent first, then (the list's tie-break) the latest changed
  SORT_DEFAULT = %w[priority asc].freeze

  # Who an item waits on: you (needs person); nil, nobody said
  def waiting_on(item) = ("you" if item.needs == "person")

  # The list in the order its header asks (sort: an Anfs::Sort over SORT_COLUMNS), ties the latest
  # changed first, then by id
  def ordered(items, sort)
    sort.apply(items.sort_by { [-date(updated(it)), it.id.to_s] })
  end
end
