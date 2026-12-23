# frozen_string_literal: true

# An Anfs::Clock whose time moves only when a test says (advance): the poller's and the coalescer's
# threads run as they do for real, but every sleep and wait is on this clock's time, so a test of
# windows and intervals takes milliseconds and never depends on how loaded the machine is.
#
# A thread is settled when it waits on the clock with nothing to wake it (its time not come, its
# queue empty). advance(seconds) settles them, then moves the time to each wait's end in turn,
# letting the threads whose time came run until they wait again. A thread that never settles (it
# spins, or blocks on something else) fails the test after a few real seconds.
class ManualClock
  SETTLE = 5

  def initialize(now = 1_000.0)
    @now = now
    @mutex = Mutex.new
    @cond = ConditionVariable.new
    @threads = []
    @waiting = {} # thread => [deadline, queue]
  end

  def now = @mutex.synchronize { @now }

  def sleep(seconds = nil) = wait(seconds, nil)

  def pop(queue, timeout) = wait(timeout, queue)

  def thread(&block)
    thread = Thread.new do
      Thread.current.report_on_exception = false
      block.call
    end
    @mutex.synchronize { @threads << thread }
    thread
  end

  # Moves the time on by seconds, the threads running as it passes
  def advance(seconds)
    target = now + seconds
    loop do
      settle
      @mutex.synchronize do
        due = @waiting.values.filter_map(&:first).select { it <= target }.min
        @now = due || target
        @cond.broadcast
      end
      break if now >= target && settled?
    end
    settle
  end

  # Until every thread waits on the clock with nothing to wake it
  def settle
    limit = Process.clock_gettime(Process::CLOCK_MONOTONIC) + SETTLE
    until settled?
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > limit
        raise "ManualClock: a thread did not settle within #{SETTLE}s"
      end

      @mutex.synchronize { @cond.broadcast }
      Thread.pass
      Kernel.sleep(0.0005)
    end
  end

  # Ends its threads (a test's teardown)
  def stop = @mutex.synchronize { @threads.dup }.each(&:kill).each(&:join)

  private

  def settled?
    @mutex.synchronize do
      @threads.select!(&:alive?)
      @threads.all? { (waiting = @waiting[it]) && !ready?(*waiting) }
    end
  end

  def ready?(deadline, queue) = (queue && !queue.empty?) || (deadline && @now >= deadline)

  def wait(seconds, queue)
    @mutex.synchronize do
      deadline = seconds && (@now + seconds)
      me = Thread.current
      loop do
        return queue.pop if queue && !queue.empty?
        return nil if deadline && @now >= deadline

        @waiting[me] = [deadline, queue]
        @cond.wait(@mutex, 0.01)
      ensure
        @waiting.delete(me)
      end
    end
  end
end
