# frozen_string_literal: true

# Where n threads meet: each that arrives waits for the rest, a few real seconds at most. True when
# all n arrived in time: they ran at the same time (one after another, the first waits alone).
class Latch
  def initialize(count, timeout: 2)
    @count = count
    @timeout = timeout
    @arrived = 0
    @mutex = Mutex.new
    @all = ConditionVariable.new
  end

  def meet
    @mutex.synchronize do
      @arrived += 1
      @all.broadcast
      deadline = now + @timeout
      @all.wait(@mutex, deadline - now) while @arrived < @count && now < deadline
      @arrived >= @count
    end
  end

  private

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
end
