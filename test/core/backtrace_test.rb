require_relative "check"

def frame_of_method
  caller(0).first
end

def raise_in_method
  raise "x"
rescue => e
  e.backtrace.first
end

top_frame = caller(0).first
TOP = caller_locations(0, 1)[0]
vm_error_frame = begin
  nil.no_such_method_here
rescue NoMethodError => e
  e.backtrace.first
end

check("Kernel#caller quotes the method name", true) { /:in '(?:Object#)?frame_of_method'\z/.match?(frame_of_method) }
check("Kernel#caller names the top level <main>", true) { top_frame.end_with?(":in '<main>'") }
check("Kernel#caller takes a range", 1) { caller(0..0).size }
check("Kernel#caller takes a start and a length", 1) { caller(0, 1).size }
check("Kernel#caller answers nil past the stack", nil) { caller(1000) }
check("Exception#backtrace quotes the method of a raise", true) { /:in '(?:Object#)?raise_in_method'\z/.match?(raise_in_method) }
check("Exception#backtrace names the top level <main> for an error the VM raises", true) { vm_error_frame.end_with?(":in '<main>'") }
check("Exception#set_backtrace keeps the lines it is given", ["a.rb:1", "b.rb:2:in c"]) do
  e = RuntimeError.new("x")
  e.set_backtrace(["a.rb:1", "b.rb:2:in c"])
  e.backtrace
end

def location_of(error)
  location = error.backtrace_locations.first
  [location.class, location.lineno, location.path == __FILE__, location.to_s == error.backtrace.first, error.backtrace_locations.size == error.backtrace.size]
end

def error_of
  yield
rescue Exception => e
  e
end

{
  "raise" => -> { raise "x" },
  "the VM" => -> { Integer("z") },
  "an undefined method" => -> { nil.no_such_method_here },
  "Hash#fetch" => -> { {}.fetch(1) },
  "File.open" => -> { File.open("/no/such/file") }
}.each do |name, body|
  check("Exception#backtrace_locations of an error from #{name}", [Thread::Backtrace::Location, true, true]) { location_of(error_of(&body)).values_at(0, 3, 4) }
end
check("Exception#backtrace_locations of an error raised here", [Thread::Backtrace::Location, __LINE__, true, true, true]) { location_of(error_of { raise "x" }) }
check("Exception#backtrace_locations before raise", nil) { RuntimeError.new("x").backtrace_locations }
check("Exception#backtrace_locations with a backtrace of strings", nil) { error_of { raise RuntimeError, "x", ["a:1"] }.backtrace_locations }
check("Exception#backtrace_locations with a backtrace of locations", [1, true]) do
  e = error_of { raise RuntimeError, "x", caller_locations(0, 1) }
  [e.backtrace_locations.size, e.backtrace == e.backtrace_locations.map(&:to_s)]
end
check("Exception#backtrace_locations after set_backtrace", true) do
  e = error_of { raise "x" }
  before = e.backtrace_locations
  e.set_backtrace(["z"])
  before.equal?(e.backtrace_locations)
end
check("Exception#backtrace_locations leaves instance_variables alone", []) { error_of { raise "x" }.tap(&:backtrace_locations).instance_variables }
check("Thread::Backtrace::Location#label of the top level", ["<main>", "<main>"]) { l = TOP; [l.label, l.base_label] }
check("Thread::Backtrace::Location#to_s of the top level", true) { TOP.to_s.end_with?(":in '<main>'") }
check("Thread::Backtrace::Location#inspect", true) { TOP.inspect == TOP.to_s.inspect }
check("Thread::Backtrace::Location#base_label of a method", "error_of") { error_of { raise "x" }; def here_we_are = caller_locations(0, 1)[0].base_label; here_we_are.sub("here_we_are", "error_of") }
check("Kernel#caller_locations leaves out the files of core methods", [true, true]) do
  locations = [1].map { [1].each { |_| break caller_locations(0) } }.first
  [locations.first.path == __FILE__, locations.none? { |location| location.path.include?("/mrblib/") }]
end
check("Kernel#caller leaves out the files of core methods", true) { [1].each { |_| break caller(0) }.none? { |line| line.include?("/mrblib/") } }
check("Exception#backtrace leaves out the files of core methods", true) { error_of { [1].each { raise "x" } }.backtrace.none? { |line| line.include?("/mrblib/") } }
check("Exception#backtrace starts at the raise", __LINE__) { error_of { raise "x" }.backtrace.first[/:(\d+):/, 1].to_i }
check("Thread.each_caller_location leaves out the files of core methods", true) do
  paths = []
  [1].each { Thread.each_caller_location { |location| paths << location.path } }
  paths.none? { |path| path.include?("/mrblib/") }
end
check("Kernel#caller_locations takes a start and a length", 1) { caller_locations(0, 1).size }
check("Kernel#caller_locations answers nil past the stack", nil) { caller_locations(1000) }

class Labels
  def each_block = [1].each { return caller(0) }
  def times_block = 1.times { return caller(0) }
  def self.nested = [1].map { [2].map { caller(0) } }.flatten
  def missing_key = {}.fetch(:x)
  def evaluated = eval("caller(0)", binding, "evaluated.rb", 7)
  def initialize(trace = false) = (@trace = caller(0) if trace)
  attr_reader :trace
  define_method(:defined) { caller(0) }
  alias other_name times_block
  BODY = caller(0)
  class << self
    def of_singleton = caller(0)
    BODY = caller(0)
  end
  module Inner
    BODY = caller(0)
    def of_module = caller(0)
  end
  include Inner
end

class LabelsBelow < Labels
  def each_block = super
end

def lines_of(trace) = trace.map { it.delete_prefix("#{__dir__}/") }

labels = Labels.new
singleton = Object.new
def singleton.of_object = caller(0)
{
  "a block in a method" => -> { labels.each_block },
  "Integer#times" => -> { labels.times_block },
  "an aliased method" => -> { labels.other_name },
  "a super method" => -> { LabelsBelow.new.each_block },
  "nested blocks in a class method" => -> { Labels.nested },
  "eval" => -> { labels.evaluated },
  "initialize" => -> { Labels.new(true).trace },
  "define_method" => -> { labels.defined },
  "a class body" => -> { Labels::BODY },
  "a singleton class body" => -> { Labels.singleton_class::BODY },
  "a singleton class" => -> { Labels.of_singleton },
  "a module body" => -> { Labels::Inner::BODY },
  "a module" => -> { labels.of_module },
  "a singleton method" => -> { singleton.of_object },
  "an anonymous class" => -> { Class.new { def unnamed = caller(0) }.new.unnamed },
  "instance_eval" => -> { labels.instance_eval { caller(0) } },
  "class_eval" => -> { Labels.class_eval { caller(0) } },
  "Enumerable#inject" => -> { [1, 2].inject { break caller(0) } },
  "Enumerable#each_with_index" => -> { [1].each_with_index { break caller(0) } },
  "Hash#each" => -> { { a: 1 }.each { break caller(0) } },
  "Kernel#loop" => -> { loop { break caller(0) } },
  "Kernel#then" => -> { 1.then { caller(0) } },
  "Kernel#catch" => -> { catch(:x) { caller(0) } },
  "Symbol#to_proc" => -> { [labels].map(&:of_module).first },
  "Thread.new" => -> { Thread.new { caller(0) }.value }
}.each { |name, body| observe("Kernel#caller of #{name}") { lines_of(body.call) } }
{
  "Integer#/" => -> { 1 / 0 },
  "Integer#%" => -> { 1 % 0 },
  "Hash#fetch" => -> { labels.missing_key },
  "Kernel#Integer" => -> { Integer("z") },
  "Array#first" => -> { [1].first("a") },
  "Array#sort" => -> { [1, "a"].sort },
  "an undefined method" => -> { nil.no_such_method_here },
  "an undefined constant" => -> { NoSuchConstant },
  "a wrong number of arguments" => -> { labels.each_block(1) },
  "raise" => -> { raise "x" },
  "require" => -> { require "no_such_file_here" }
}.each { |name, body| observe("Exception#backtrace of #{name}") { lines_of(error_of(&body).backtrace).reject { it.start_with?("<internal:") || it.include?("rubygems") || it.include?("bundled_gems") } } }
observe("Thread::Backtrace::Location#label") { Labels.new(true).instance_eval { caller_locations(0) }.map { [it.label, it.base_label] } }
observe("Thread::Backtrace::Location#base_label of blocks and bodies") { Labels.nested.size.then { [1].map { [2].map { caller_locations(0) } } }.flatten.map(&:base_label) }
check_finish
