# frozen_string_literal: true

module WimUi
  # A page's independent reads at once (the ui's Anfs::Concurrent, anfs-z1jkv: the page waits for
  # the slowest, not their sum); one after another on a ui that has none (an older ui running this
  # plugin's newer lib/, which reloads without a restart)

  module_function

  # Reads (Anfs::Plugin#read_all), each a typed call: their results in order
  def read_all(plugin, *calls)
    return plugin.read_all(*calls) if plugin.respond_to?(:read_all)

    calls.map { |call| plugin.read(&call) }
  end

  # A name's item's id, as wim show resolves the name (an active item's, else the most recently
  # closed one's), in the store repo; nil when none, or the ref is its own id
  def named(plugin, repo, ref)
    result = plugin.read { it.wim.item.show(ref:, store: repo) }
    id = result.ok? && result.rows.respond_to?(:id) ? result.rows.id.to_s : ""
    id unless id.empty? || id == ref || !REF.match?(id)
  end

  # The blocks' values, in order
  def concurrently(*blocks) = defined?(Anfs::Concurrent) ? Anfs::Concurrent.all(*blocks) : blocks.map(&:call)
end
