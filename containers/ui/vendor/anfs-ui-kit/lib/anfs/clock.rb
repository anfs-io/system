# frozen_string_literal: true

module Anfs
  # The time the ui waits on: the poller's reads and windows, the coalescer's, a plugin's cache.
  # Monotonic seconds (now), a sleep (nil: for ever), a wait on a queue (its item, or nil when the
  # timeout passed first) and a thread, so a test can give a clock of its own whose time it moves.
  class Clock
    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def sleep(seconds = nil) = seconds ? Kernel.sleep(seconds) : Kernel.sleep

    def pop(queue, timeout) = queue.pop(timeout:)

    def thread(&) = Thread.new(&)

    REAL = new.freeze
  end
end
