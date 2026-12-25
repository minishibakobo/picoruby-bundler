require_relative "check"
require "ffi"

module LibC
  extend FFI::Library
  ffi_lib FFI::Library::LIBC

  class Pair < FFI::Struct
    layout :quot, :int, :rem, :int
  end

  callback :compare, [:pointer, :pointer], :int
  attach_function :strlen, [:string], :size_t
  attach_function :abs, [:int], :int
  attach_function :snprintf, [:pointer, :size_t, :string, :varargs], :int
  attach_function :qsort, [:pointer, :size_t, :size_t, :compare], :void
  attach_function :div, [:int, :int], Pair.by_value
end

check("FFI::Library#attach_function", [6, 5]) { [LibC.strlen("héllo"), LibC.abs(-5)] }
check("FFI::Library#attach_function with varargs", "42-x-1.50") do
  buffer = FFI::MemoryPointer.new(:char, 50)
  LibC.snprintf(buffer, 50, "%d-%s-%.2f", :int, 42, :string, "x", :double, 1.5)
  buffer.read_string
end
check("FFI::Library#callback", [1, 1, 3, 4]) do
  numbers = FFI::MemoryPointer.new(:int, 4).write_array_of_int([3, 1, 4, 1])
  LibC.qsort(numbers, 4, 4) { |a, b| a.read_int <=> b.read_int }
  numbers.read_array_of_int(4)
end
check("FFI::Struct", [8, [3, 1]]) { pair = LibC.div(10, 3); [LibC::Pair.size, [pair[:quot], pair[:rem]]] }
check_raises("FFI::Library#ffi_lib of a library that does not exist", LoadError) { Module.new { extend FFI::Library; ffi_lib "no_such_library" } }

check_finish
