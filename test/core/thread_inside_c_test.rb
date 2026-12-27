require_relative "check"

def inside_c = Hash.new { |hash, key| hash[key] = yield }[0]

check("Queue#pop inside a block that C calls", 42) { inside_c { queue = Queue.new; Thread.new { sleep 0.01; queue << 42 }; queue.pop } }
check("Queue#pop with a timeout inside a block that C calls", nil) { inside_c { Queue.new.pop(timeout: 0.02) } }
check("Array#sort that waits for a thread", [1, 2, 3]) { [3, 1, 2].sort { |a, b| Thread.new { a <=> b }.value } }
check("Thread#join inside a block that C calls", [6, "no"]) do
  failing = Thread.new { sleep 0.01; raise "no" }
  failing.report_on_exception = false
  [inside_c { Thread.new { 5.times { Thread.pass }; 6 }.value }, inside_c { failing.join rescue $!.message }]
end
check("threads that all wait inside a block that C calls", (0..5).to_a) do
  start = Queue.new
  threads = Array.new(6) { |index| Thread.new { start.pop; inside_c { queue = Queue.new; Thread.new { sleep 0.01 * (6 - index); queue << index }; queue.pop } } }
  inside_c { 6.times { start << true }; threads.map(&:value) }
end
check("Mutex#synchronize inside a block that C calls", 250) do
  mutex, count = Mutex.new, 0
  inside_c { Array.new(5) { Thread.new { 50.times { mutex.synchronize { read = count; Thread.pass; count = read + 1 } } } }.each(&:join) }
  count
end
check("ConditionVariable#wait inside a block that C calls", :woken) do
  mutex, condition, state = Mutex.new, ConditionVariable.new, nil
  inside_c { mutex.synchronize { Thread.new { mutex.synchronize { state = :woken; condition.signal } }; condition.wait(mutex) until state } }
  state
end
check("SizedQueue#push inside a block that C calls", 3) { queue = SizedQueue.new(1); inside_c { taking = Thread.new { count = 0; count += 1 while queue.pop != :end; count }; [1, 2, 3, :end].each { queue << it }; taking.value } }
check("Thread#raise to a thread that waits inside a block that C calls", "stop") do
  waiting = Thread.new { inside_c { Queue.new.pop } rescue $!.message }
  sleep 0.01
  waiting.raise("stop")
  waiting.value
end

check("Kernel#require of a file that another thread is loading", [1, 1, 1, 1]) { Array.new(4) { Thread.new { require_relative "thread_inside_c_fixtures/slow"; Slow.ready } }.map(&:value) }
check("Kernel#require of a file that failed in another thread", [%w[false raised true], 2]) do
  results = Array.new(3) { Thread.new { require_relative "thread_inside_c_fixtures/failing_once" rescue :raised } }.map(&:value)
  [results.map(&:to_s).sort, $loads_of_failing_once]
end

check("Thread#thread_variable_set with nil deletes the variable", [1, true, nil, false, []]) do
  Thread.new do
    thread = Thread.current
    thread.thread_variable_set(:a, 1)
    before = [thread.thread_variable_get(:a), thread.thread_variable?(:a)]
    thread.thread_variable_set(:a, nil)
    [*before, thread.thread_variable_get(:a), thread.thread_variable?("a"), thread.thread_variables]
  end.value
end
check("Thread::Monitor is Monitor", [true, 1]) { [Thread::Monitor.equal?(Monitor), Thread::Monitor.new.synchronize { 1 }] }

check_finish
