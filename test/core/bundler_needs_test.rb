require_relative "check"
require "digest"
require "pathname"
require "stringio"
require "zlib"

WRAPPED = File.expand_path("bundler_needs_fixtures/wrapped.rb", __dir__)

{
  "of Integers" => -> { [(0..100).bsearch { it >= 42 }, (0...42).bsearch { it >= 42 }, (0..100).bsearch { 50 <=> it }, (3..1).bsearch { true }, (2**70..2**80).bsearch { it >= 2**75 }] },
  "without an end" => -> { [(0..).bsearch { it >= 1_000_000 }, (0..).bsearch { 99 <=> it }, (..0).bsearch { it >= -12_345 }, (..0).bsearch { -99 <=> it }] },
  "of Floats" => -> { [(0.0..100.0).bsearch { it >= Math::PI }, (0.0..Float::INFINITY).bsearch { Math.log(it) >= 0 }, (-1.0...0.0).bsearch { it >= -0.5 }, (0..2.5).bsearch { it >= 2 }] },
  "of Strings" => -> { ("a".."c").bsearch { true } }, "with a String as the answer" => -> { (0..3).bsearch { "x" } }, "without a block" => -> { (0..4).bsearch.class }
}.each { |name, call| observe("Range#bsearch #{name}") { call.call } }

check("File.expand_path with nil", true) { File.expand_path("a", nil) == File.join(Dir.pwd, "a") }
check("Pathname#expand_path with nil", true) { Pathname("a").expand_path(nil).to_s == File.join(Dir.pwd, "a") }
check("Kernel#Digest", "ca978112") { Digest(:SHA256).hexdigest("a")[0, 8] }

check("Kernel#load with true", [true, nil, true]) { [load(WRAPPED, true), defined?(::Wrapped), $wrapped_name.end_with?("::Wrapped")] }
check("Kernel#load with a module", [true, true]) { made = Module.new; load(WRAPPED, made); [made.const_defined?(:Wrapped, false), made.private_method_defined?(:wrapped_method) || made.method_defined?(:wrapped_method)] }

def output_of
  reader, writer = IO.pipe
  child = fork do
    $stdout.reopen(writer)
    yield
  end
  writer.close
  Process.wait(child)
  [reader.read, $?.exitstatus]
end

check("Kernel#exec with a program and its name", [["a b $c\n", 0], ["", 1]]) { [output_of { exec(%w[echo x], "a b", "$c", close_others: true) }, output_of { exec(%w[false x]) }] }
check_raises("Kernel#exec with a missing program and its name", Errno::ENOENT, "No such file or directory - /nonexistent/x") { exec(["/nonexistent/x", "x"]) }

check("Zlib::GzipReader.wrap with external_encoding:", [Encoding::BINARY, Encoding::UTF_8]) do
  packed = Zlib.gzip("あ")
  [Zlib::GzipReader.wrap(StringIO.new(packed), external_encoding: Encoding::BINARY) { it.read.encoding }, Zlib::GzipReader.wrap(StringIO.new(packed)) { it.read.encoding }]
end
LONG = "A" * 40 + "/plugins/bundler_plugin"

check("ENV#[]= with a part of a longer String", [41, true, 0]) do
  ENV["PICORUBY_PART"] = LONG[0, 40]
  name = "PICORUBY_#{"N" * 60}"[0, 43]
  ENV[name] = "1"
  size = `echo $PICORUBY_PART`.size
  set = `env`.include?("#{name}=1\n")
  ENV.delete("PICORUBY_#{"N" * 90}"[0, 43])
  [size, set, `env`.scan("PICORUBY_N").size]
end
check("ENV#[]= keeps a copy", ["abc", true]) { given = +"abc"; ENV["PICORUBY_COPY"] = given; given << "d"; [ENV["PICORUBY_COPY"], ENV["PICORUBY_COPY"].frozen?] }
check("Kernel#system with a part of a longer String", true) { system({ "PICORUBY_PART" => LONG[0, 40] }, "test ${#PICORUBY_PART} = 40") }
check_raises("ENV#[]= with a null byte in the name", ArgumentError, "bad environment variable name: contains null byte") { ENV["a\0b"] = "1" }
check_raises("ENV#[]= with a null byte in the value", ArgumentError, "bad environment variable value: contains null byte") { ENV["a"] = "1\0" }
check_raises("ENV#[]= with = in the name", Errno::EINVAL, "Invalid argument - setenv(a=b)") { ENV["a=b"] = "1" }

check("Range#minmax", [[1, Float::INFINITY], [1, 3], [nil, nil], %w[a c], [3, 1]]) { [(1..Float::INFINITY).minmax, (1...4).minmax, (3..1).minmax, ("a".."c").minmax, (1..3).minmax { |a, b| b <=> a }] }
check("Range#count", [Float::INFINITY, Float::INFINITY, 5, 2, 1, 5, 0]) { [(1..Float::INFINITY).count, (1..).count, (1..5).count, (1...5).count(&:even?), (1..5).count(3), ("a".."e").count, (5..1).count] }
check("Range#hash", [true, false, Integer]) { [(1..Float::INFINITY).hash == (1..Float::INFINITY).hash, (1..2).hash == (1...2).hash, (1..10**12).hash.class] }

check("$LOAD_PATH.resolve_feature_path", [nil, [:rb, "optparse.rb"]]) { [$LOAD_PATH.resolve_feature_path("picoruby_no_such_feature"), $LOAD_PATH.resolve_feature_path("optparse").then { |type, path| [type, File.basename(path)] }] }
check("Time._load by way of send", Time.utc(2020, 1, 2, 3, 4, 5)) { Time.__send__(:_load, Marshal.dump(Time.utc(2020, 1, 2, 3, 4, 5)).b[/Time\r(.{8})/mn, 1]) }

check_finish
