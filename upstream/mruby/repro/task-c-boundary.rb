def fib(n) = n < 2 ? n : fib(n - 1) + fib(n - 2)
def deep(n, &b) = n == 0 ? b.call : deep(n - 1, &b)
def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)
def measure
  t = clock
  fib(29)
  ((clock - t) * 1000).round
end
Task.new do
  [0, 100, 400].each do |depth|
    plain = through = nil
    deep(depth) { plain = measure }
    [3, 1].sort { |x, y| deep(depth) { through ||= measure }; x <=> y }
    puts "depth #{depth}: #{plain} ms, under a C function #{through} ms"
  end
end
Task.new { 2000.times { Task.pass } } if ARGV[0] == "other"
Task.run
