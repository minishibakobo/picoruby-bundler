# ir.rb <place> : LLVM IR of every file of CRuby, as CRuby compiles it, with names of values kept and nothing optimised away across functions
require "#{ENV["S"]}/link/gen/lib/generator/core"; require "#{ENV["S"]}/link/gen/lib/generator/cruby"
Zone = Struct.new(:source, :cruby); place = ARGV[0]
cruby = Cruby.new("#{place}/source", Zone.new("#{place}/source", "#{place}/build"), "#{place}/build.log")
FileUtils.mkdir_p("#{place}/ir"); flags = cruby.flags.drop(1)
files = cruby.files
passes = "function(sroa,early-cse,instcombine<no-verify-fixpoint>,simplifycfg)"
done = Crew.map(files) do |object, file|
  out = "#{place}/ir/#{object.tr("/", "_")}"
  ok = system("clang", *flags, "-w", "-O1", "-g0", "-Xclang", "-disable-llvm-passes", "-fno-strict-aliasing", "-emit-llvm", "-c", file, "-o", "#{out}.bc", err: "#{out}.err") && system("opt", "-passes=#{passes}", "-S", "#{out}.bc", "-o", "#{out}.ll")
  [object, ok ? true : File.read("#{out}.err").lines.grep(/error/).first(2).join]
end
bad = done.reject { |_, ok| ok == true }; puts "#{done.size} files, #{bad.size} fail"; bad.first(8).each { |b| puts b.inspect[0, 300] }
