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
end
