require_relative "check"

def threads(*names) = names.map { |name| Thread.new { [(require_relative("require_threads_fixtures/#{name}") rescue $!.class), defined?(RequireThreads::VALUE)] } }.map(&:value)

check("a thread waits for the file that another loads", [[false, "constant"], [false, "constant"], [true, "constant"]]) { threads("slow", "slow", "slow").sort_by(&:to_s) }
check("a thread loads the file when the other fails", [[IOError, true], 2]) { [threads("failing", "failing").map(&:first), $require_threads_failed] }

check_finish
