require "picotest"

errors = Dir[File.join(__dir__, "*", "test")].sort.sum { |place| Picotest::Runner.new(place).run }
exit(errors.zero? ? 0 : 1)
