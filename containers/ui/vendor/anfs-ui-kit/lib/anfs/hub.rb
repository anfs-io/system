# frozen_string_literal: true

module Anfs
  # Fan-out of "this kind changed" to every open page's updates (PageUpdates).
  class Hub
    def initialize
      @mutex = Mutex.new
      @queues = []
    end

    def follow = Queue.new.tap { |queue| @mutex.synchronize { @queues << queue } }

    def unfollow(queue) = @mutex.synchronize { @queues.delete(queue) }

    def changed(key) = @mutex.synchronize { @queues.each { it << key } }

    def size = @mutex.synchronize { @queues.size }
  end
end
