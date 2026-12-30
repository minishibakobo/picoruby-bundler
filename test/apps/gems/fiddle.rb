require "fiddle"
require "fiddle/import"
libc = Fiddle.dlopen(nil)
strlen = Fiddle::Function.new(libc["strlen"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_LONG)
p strlen.call("picoruby")
compare = Class.new(Fiddle::Closure) { def call(a, b) = a.to_s(1).ord <=> b.to_s(1).ord }.new(Fiddle::TYPE_INT, [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP])
text = "dbca".dup
Fiddle::Function.new(libc["qsort"], [Fiddle::TYPE_VOIDP, Fiddle::TYPE_LONG, Fiddle::TYPE_LONG, Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOID).call(text, 4, 1, compare)
p text
pointer = Fiddle::Pointer.malloc(8, Fiddle::RUBY_FREE)
pointer[0, 5] = "hello"
p pointer[0, 5], pointer.size, pointer.null?
module LibC
  extend Fiddle::Importer
  dlload Fiddle.dlopen(nil)
  extern "int abs(int)"
  Pair = struct ["int a", "double b"]
end
p LibC.abs(-3)
pair = LibC::Pair.malloc(Fiddle::RUBY_FREE)
pair.a = 4
pair.b = 2.5
p pair.a, pair.b, LibC::Pair.size
begin
  libc["nonesuch_function"]
rescue Fiddle::DLError => error
  p error.class
end
