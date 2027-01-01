require_relative "case"

Case.try("the end of a program costs no more than making its objects, however many they are") do |joined, _|
  text, status = joined.run(<<~RUBY)
    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    from = now
    kept, index = nil, 0
    while index < 1_000_000
      kept = [kept]
      index += 1
    end
    puts now - from, now
  RUBY
  made, at = text.lines.map(&:to_f)
  ended = Process.clock_gettime(Process::CLOCK_MONOTONIC) - at
  Case.expect(0, status) && Case.expect("as much", ended < made * 3 + 0.3 ? "as much" : "#{made.round(2)} s to make and #{ended.round(2)} s to end")
end
