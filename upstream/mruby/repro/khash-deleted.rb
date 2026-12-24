def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
def ms = (t = clock; yield; ((clock - t) * 1000).round)
s = Set.new
a = ms { 100_000.times { |i| s << i; s.delete(i - 700) } }
b = ms { 100_000.times { |i| s.include?(-i) } }
c = ms { x = Set.new; 100_000.times { |i| x << i } }
puts "steady 700: #{a} ms, misses: #{b} ms, only adding: #{c} ms"
