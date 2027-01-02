require_relative "case"

HARNESS = <<~'RUBY'
  module Picotest
    class Test
      def check(good, text) = good || raise("#{text} at #{caller[1]}")

      def assert_nil(given) = check(given.nil?, "not nil: #{given.inspect}")

      def assert_true(given) = check(given == true, "not true: #{given.inspect}")

      def assert_false(given) = check(given == false, "not false: #{given.inspect}")

      def assert_equal(wanted, given) = check(wanted == given, "wanted #{wanted.inspect}, got #{given.inspect}")

      def assert_raise(kind)
        yield
      rescue kind
        true
      else
        check(false, "no #{kind}")
      end

      @kinds = []
      class << self
        attr_reader :kinds

        def inherited(kind) = Test.kinds << kind
      end
    end
  end
RUBY

Case.try("the tests of each mrbgem written here hold in what the generator makes") do |joined, _|
  files = Dir.glob(File.expand_path("../../mrbgems/*/test/*_test.rb", __dir__)).sort
  ended = files.map do |file|
    program = "#{HARNESS}\n#{File.read(file)}\nnames = Picotest::Test.kinds.flat_map { |kind| kind.instance_methods(false).grep(/\\Atest_/).map { |name| [kind, name] } }\nnames.each { |kind, name| kind.new.public_send(name) }\nputs \"held\" if names.any?\n"
    joined.run(program)
  end
  Case.expect(files.map { ["held\n", 0] }, ended) & Case.expect(true, files.any?)
end
