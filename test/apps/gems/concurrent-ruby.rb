require "concurrent"
pool = Concurrent::FixedThreadPool.new(2)
futures = (1..5).map { |n| Concurrent::Future.execute(executor: pool) { n * n } }
p futures.map(&:value)
map = Concurrent::Map.new
p map.compute_if_absent(:a) { 1 }, map.compute_if_absent(:a) { 2 }, map.fetch(:a), map.key?(:b), map.put_if_absent(:b, 3), map.keys.sort
counter = Concurrent::AtomicFixnum.new
latch = Concurrent::CountDownLatch.new(3)
3.times { pool.post { counter.increment; latch.count_down } }
p latch.wait(5), counter.value
p Concurrent::Promises.zip(Concurrent::Promises.future { 1 }, Concurrent::Promises.future { 2 }).then { |a, b| a + b }.value!
failed = Concurrent::Promises.future { raise ArgumentError, "no" }
p failed.value, failed.reason
p Concurrent::AtomicReference.new(1).update { |n| n + 1 }
pool.shutdown
p pool.wait_for_termination(5)
