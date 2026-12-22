# frozen_string_literal: true

module Anfs
  # A page's independent reads at once (anfs-z1jkv): each a tool behind the toolkit API (a process
  # on the host, from half a second to seconds), so a page waits for its slowest read, not their
  # sum. Threads in this process, at most LIMIT at a time; the values in the blocks' order. A read
  # fails as it always did (an Anfs::Result's error, a plugin's rescue): one that raises ends no
  # other, and is raised here once every block has ended.
  #
  #   show, questions = Anfs::Concurrent.all(-> { plugin.read { ... } }, -> { plugin.read { ... } })
  #   Anfs::Concurrent.map(plugins) { it.space_sections(space) }
  #
  # A plugin reads through Anfs::Plugin#read_all. A trace's context goes with each block, so a
  # span it opens is the request's.
  module Concurrent
    LIMIT = 8

    module_function

    def all(*blocks, limit: LIMIT) = map(blocks, limit:, &:call)

    # The block's value for each item, in order
    def map(items, limit: LIMIT, &block)
      items = items.to_a
      return items.map(&block) if items.size < 2

      results = Array.new(items.size)
      queue = Queue.new.tap { |indices| items.each_index { indices << it } }.close
      threads(queue, results, [limit, items.size].min) { block.call(items[it]) }
      values(results)
    end

    # count threads, each working through the queue's indices, until they have all ended
    def threads(queue, results, count, &)
      context = trace_context
      Array.new(count) { Thread.new { work(queue, results, context, &) } }.each(&:join)
    end

    # Each index the queue gives, its outcome: until the queue is empty
    def work(queue, results, context, &)
      while (index = queue.pop)
        results[index] = outcome(context) { yield index }
      end
    end

    def values(results)
      failed = results.find { it.first == :error }
      raise failed.last if failed

      results.map(&:last)
    end

    def outcome(context, &)
      [:ok, in_context(context, &)]
    rescue Exception => e # rubocop:disable Lint/RescueException -- raised in the caller's thread
      [:error, e]
    end

    def trace_context = (::OpenTelemetry::Context.current if defined?(::OpenTelemetry::Context))

    def in_context(context, &)
      context ? ::OpenTelemetry::Context.with_current(context, &) : yield
    end
  end
end
