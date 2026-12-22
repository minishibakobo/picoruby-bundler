require_relative "check"
require "tmpdir"

check("String#to_sym of twenty thousand names", [20_000, true, true]) do
  names = Array.new(20_000) { "scale_test_name_#{it}" }
  symbols = names.map(&:to_sym)
  [symbols.uniq.size, symbols.map(&:to_s) == names, symbols.each_index.all? { symbols[it].equal?(names[it].dup.to_sym) }]
end

GC.generational_mode = false if GC.respond_to?(:generational_mode=)
GC.interval_ratio = 108 if GC.respond_to?(:interval_ratio=)
base = Class.new
chain = Array.new(30) { Class.new(base) }
50_000.times { chain = [chain] }
check("Class#subclasses at any point of the GC", []) do
  (1..3000).reject do
    Array.new(20) { "garbage #{it}" }
    base.subclasses.size == 30
  end
end
check("Class#subclasses of a class without any", []) { Class.new.subclasses }
GC.generational_mode = true if GC.respond_to?(:generational_mode=)

Dir.mktmpdir do |directory|
  root = File.realpath(directory)
  %w[first second/nested].each { |path| Dir.mkdir(File.join(root, File.dirname(path))) unless File.exist?(File.join(root, File.dirname(path))); Dir.mkdir(File.join(root, path)) }
  File.write(File.join(root, "first/scale_plain.rb"), "$scale = [:first, __FILE__]\n")
  File.write(File.join(root, "second/scale_plain.rb"), "$scale = [:second, __FILE__]\n")
  File.write(File.join(root, "second/nested/scale_deep.rb"), "$scale = [:deep, __FILE__]\n")
  Dir.mkdir(File.join(root, "first/scale_directory.rb"))
  $LOAD_PATH.unshift(File.join(root, "first"), File.join(root, "second/"))
  check("Kernel#require of the first directory that has the file", [true, [:first, File.join(root, "first/scale_plain.rb")]]) { [require("scale_plain"), $scale] }
  check("Kernel#require below a directory", [true, [:deep, File.join(root, "second/nested/scale_deep.rb")]]) { [require("nested/scale_deep.rb"), $scale] }
  check("Kernel#require of a file loaded by another name", [false, false]) { [require("nested/../nested/scale_deep"), require(File.join(root, "second/nested/scale_deep"))] }
  check_raises("Kernel#require of a directory", LoadError, "cannot load such file -- scale_directory") { require "scale_directory" }
  check_raises("Kernel#require below a missing directory", LoadError, "cannot load such file -- nonesuch/scale_deep") { require "nonesuch/scale_deep" }
end

check_finish
