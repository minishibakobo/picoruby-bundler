require_relative "case"

Case.same("what an object costs does not grow with the number of objects that live", <<~'RUBY')
  all = []
  spans = Array.new(12) do
    at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    held, index = [], 0
    while index < 1_000_000
      held << [[], [], [], [], [], [], [], [], [], []]
      index += 10
    end
    all << held
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - at
  end
  few, many = [spans.first(4), spans.last(4)].map { |list| list.sort[2] }
  puts many < few * 2 ? "same" : spans.map { |span| (span * 1000).round }.inspect
RUBY
