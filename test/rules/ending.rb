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

Case.try("a program that an error in C ends is ended in order") do |joined, name|
  ["p #{name.upcase}", "p #{name.upcase}.constants, defined?(#{name.upcase}::A)", "def #{name}(n) = n.zero? ? Integer(\"#{name}\") : [n].each { |one| #{name}(one - 1) }\n#{name}(9)", "[3, nil].sort", "{ a: \"#{name}\" * 300 }.fetch(:b)"].map do |program|
    Case.expect(1, joined.run(program).last)
  end.all?
end

Case.same("what runs at the end of a program sees the error that the one before it raised", <<~RUBY)
  $stderr = File.open(File::NULL, "w")
  at_exit { p $!.message }
  at_exit { raise "NAME 2" }
  raise "NAME 1"
RUBY

Case.same("an error that was lent goes back also when what it was lent to rescues one of its own", <<~RUBY)
  $stderr = File.open(File::NULL, "w")
  at_exit { p $!.message }
  at_exit do
    begin
      raise "NAME 3"
    rescue => error
      [error].each { |one| p one.message, $!.message }
    end
    raise "NAME 2"
  end
  raise "NAME 1"
RUBY
