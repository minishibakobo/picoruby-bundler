require_relative "check"
require "fiddle/import"
require "tempfile"

LIBC = Fiddle.dlopen(nil)

def libc(name, arguments, result, **options) = Fiddle::Function.new(LIBC[name], arguments, result, **options)

module LibC
  extend Fiddle::Importer
  dlload Fiddle.dlopen(nil)
  extern "size_t strlen(const char *)"
  extern "int abs(int)"
  extern "void qsort(void *, size_t, size_t, void *)"
  extern "double atof(const char *)"
  Point = struct ["int x", "int y", "char name[8]"]
  Number = union ["int whole", "float part"]
end

observe("Fiddle.constants") { [Fiddle::SIZEOF_INT, Fiddle::SIZEOF_LONG, Fiddle::SIZEOF_VOIDP, Fiddle::SIZEOF_SIZE_T, Fiddle::ALIGN_DOUBLE, Fiddle::TYPE_VOIDP, Fiddle::TYPE_SIZE_T, Fiddle::TYPE_SSIZE_T, Fiddle::TYPE_INTPTR_T, Fiddle::NULL.null?, Fiddle::WINDOWS] }
observe("Fiddle::Function#call of an int") { libc("abs", [Fiddle::TYPE_INT], Fiddle::TYPE_INT).call(-5) }
observe("Fiddle::Function#call of a String") { libc("strlen", [Fiddle::TYPE_VOIDP], Fiddle::TYPE_SIZE_T).call("abc") }
observe("Fiddle::Function#call of type names") { libc("strlen", [:const_string], :size_t).call("abcd") }
observe("Fiddle::Function#call of a double") { libc("strtod", [Fiddle::TYPE_VOIDP, Fiddle::TYPE_VOIDP], Fiddle::TYPE_DOUBLE).call("2.5", nil) }
observe("Fiddle::Function#call of an unsigned long") { libc("strtoul", %i[voidp voidp int], Fiddle::TYPE_ULONG).call("18446744073709551615", nil, 10) }
observe("Fiddle::Function#call of an unsigned long long argument") do
  buffer = Fiddle::Pointer.malloc(32, Fiddle::RUBY_FREE)
  size = libc("snprintf", %i[voidp size_t const_string variadic], :int).call(buffer, 32, "%llu %s %.1f", Fiddle::TYPE_ULONG_LONG, 2**64 - 1, :const_string, "x", :double, 1.5)
  [size, buffer.to_s]
end
observe("Fiddle::Function#call of a wrong number of arguments") { libc("abs", [Fiddle::TYPE_INT], Fiddle::TYPE_INT).call }
observe("Fiddle::Function#call of a wrong type") { libc("abs", [Fiddle::TYPE_INT], Fiddle::TYPE_INT).call("x") }
observe("Fiddle::Function#to_proc") { [-1, 2, -3].map(&libc("abs", [Fiddle::TYPE_INT], Fiddle::TYPE_INT)) }
observe("Fiddle::Function#name") { libc("abs", [Fiddle::TYPE_INT], Fiddle::TYPE_INT, name: "abs").then { [it.name, it.abi == Fiddle::Function::DEFAULT, it.need_gvl?] } }
observe("Fiddle::Function.new of a wrong type") { libc("abs", [:no_such_type], Fiddle::TYPE_INT) }
observe("Fiddle.last_error") { [libc("open", %i[const_string int], :int).call("/no/such/file", 0), Fiddle.last_error] }
observe("Fiddle::Closure::BlockCaller") do
  compare = Fiddle::Closure::BlockCaller.new(:int, %i[voidp voidp]) { |a, b| a[0, 4].unpack1("l") <=> b[0, 4].unpack1("l") }
  numbers = Fiddle::Pointer[[5, 3, 9, -1].pack("l*")]
  libc("qsort", %i[voidp size_t size_t voidp], :void).call(numbers, 4, 4, compare)
  numbers[0, 16].unpack("l*")
end
observe("Fiddle::Closure#call") do
  adder = Class.new(Fiddle::Closure) { def call(a, b) = a + b }
  Fiddle::Closure.create(:int, %i[int int]) { |closure| [closure.ctype, closure.args, closure.freed?] }.then do |attributes|
    closure = adder.new(Fiddle::TYPE_INT, [Fiddle::TYPE_INT, Fiddle::TYPE_INT])
    [attributes, Fiddle::Function.new(closure, [Fiddle::TYPE_INT, Fiddle::TYPE_INT], Fiddle::TYPE_INT).call(2, 3), closure.free, closure.freed?]
  end
end
observe("Fiddle::Closure with an error in the block") do
  compare = Fiddle::Closure::BlockCaller.new(:int, %i[voidp voidp]) { |_, _| raise IOError, "in the block" }
  libc("qsort", %i[voidp size_t size_t voidp], :void).call(Fiddle::Pointer["abcd"], 4, 1, compare)
end
observe("Fiddle::Pointer.[]") { Fiddle::Pointer["hello"].then { [it.size, it.to_s, it.to_str, it[1], it[1, 3], (it + 2).to_s, it.to_s(2), it.null?] } }
observe("Fiddle::Pointer#[]=") { Fiddle::Pointer.malloc(8, Fiddle::RUBY_FREE).then { |pointer| pointer[0, 8] = "abcdefg\0"; pointer[1] = 66; [pointer.to_s, pointer.size, pointer.free.class] } }
observe("Fiddle::Pointer.malloc with a block") { Fiddle::Pointer.malloc(4, Fiddle::RUBY_FREE) { |pointer| pointer[0, 4] = "xyz\0"; pointer.to_s } }
observe("Fiddle::Pointer#==") { Fiddle::Pointer.new(16).then { [it == Fiddle::Pointer.new(16), it <=> Fiddle::Pointer.new(8), it.to_i, (it - 8).to_i, it.ref.ptr == it] } }
observe("Fiddle::Pointer#inspect") { Fiddle::Pointer.new(16).inspect.sub(/:0x\h+/, "") }
observe("Fiddle::Pointer.to_ptr") { [Fiddle::Pointer.to_ptr("x").to_s] }
observe("Fiddle::Pointer.to_ptr of an Object") { Fiddle::Pointer.to_ptr(Object.new) }
observe("Fiddle::Pointer of a File") { Tempfile.create("fiddle") { |file| Fiddle::Pointer.to_ptr(file).null? } }
observe("Fiddle.malloc") { address = Fiddle.malloc(4); [address.class, Fiddle.free(address)] }
observe("Fiddle.dlopen") { Fiddle.dlopen("/no/such/library.so") }
observe("Fiddle::Handle#sym") { [LIBC.sym("strlen") == LIBC["strlen"], LIBC.sym_defined?("strlen") == LIBC["strlen"], LIBC.sym_defined?("no_such_function")] }
observe("Fiddle::Handle#[]") { LIBC["no_such_function"].then { it } }
observe("Fiddle::Handle.new") { Fiddle::Handle.new.then { [it.close_enabled?, it.enable_close, it.close_enabled?, it.close] } }
observe("Fiddle::Pinned#ref") { Fiddle::Pinned.new("x").then { [it.ref, it.clear.class, it.cleared?] } }
observe("Fiddle::Importer.extern") { [LibC.strlen("four"), LibC.abs(-7), LibC.atof("1.25")] }
observe("Fiddle::Importer.struct") do
  LibC::Point.malloc(Fiddle::RUBY_FREE) do |point|
    point.x = 3
    point.y = -4
    point.name = [97, 98, 0, 0, 0, 0, 0, 0]
    [LibC::Point.size, point.x, point.y, point.name, point.to_ptr[0, 8].unpack("l*")]
  end
end
observe("Fiddle::Importer.union") { LibC::Number.malloc(Fiddle::RUBY_FREE) { |number| number.part = 1.0; [LibC::Number.size, number.whole] } }
observe("Fiddle::Importer.sizeof") { [LibC.sizeof("int"), LibC.sizeof("char *"), LibC.sizeof(LibC::Point)] }

check_finish
