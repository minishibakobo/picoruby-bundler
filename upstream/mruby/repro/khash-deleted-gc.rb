def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
def gc = (t = clock; 10.times { GC.start }; ((clock - t) * 100).round(1))
class S < String; end
PROCS = [Array.new(100_000) { |i| proc { i } }, Array.new(100_000) { |i| proc { i } }]
def round(n, keep) = Array.new(n) { |i| s = S.new("a"); s.instance_variable_set(:@a, 1); s }
live = nil
puts "start #{gc} ms a GC"
proc {}.instance_variable_set(:@a, 1) if ARGV[0] == "proc"
[1, 20, 40, 80].each do |rounds|
  rounds.times { |i| junk = Array.new(rand(3000)) { Object.new }; live = round(700, i) ; live = nil if i.odd? }
  live = nil
  GC.start
  puts "after #{rounds} rounds of 700 Strings: #{gc}"
end
