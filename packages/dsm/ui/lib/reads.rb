# frozen_string_literal: true

module DsmUi
  # A page's independent reads at once (the ui's Anfs::Concurrent, anfs-z1jkv: the page waits for
  # the slowest, not their sum); one after another on a ui that has none (an older ui running this
  # plugin's newer lib/, which reloads without a restart)

  module_function

  # Reads (Anfs::Plugin#read_all), each a typed call: their results in order
  def read_all(plugin, *calls)
    return plugin.read_all(*calls) if plugin.respond_to?(:read_all)

    calls.map { |call| plugin.read(&call) }
  end

  # The blocks' values, in order
  def concurrently(*blocks) = defined?(Anfs::Concurrent) ? Anfs::Concurrent.all(*blocks) : blocks.map(&:call)

  # A document's path in its store, found by its name or its id (an address's, thistle anfs-mdzl4):
  # dsm record show's path, inside the store's directory (dsm store show's source); nil when the
  # store has none of that name, or it is no document's
  def document_path(plugin, repo, name)
    shown, store = read_all(plugin, ->(anfs) { anfs.dsm.record.show(ref: name, store: repo) },
                            ->(anfs) { anfs.dsm.store.show(store: repo) })
    inside(row_path(shown), row_path(store, :source)) if shown&.ok? && store&.ok?
  end

  # A read's path (its rows' path, or its rows' key's: a store's source), "" none
  def row_path(result, key = nil)
    rows = key ? result.rows.public_send(key) : result.rows
    rows&.path.to_s
  end

  # path's part inside dir, a document's (*.md); nil when it is not inside it
  def inside(path, dir)
    rel = path.delete_prefix("#{dir}/")
    rel unless dir.empty? || rel == path || !rel.end_with?(".md")
  end
end
