require "ffi"
module LibC
  extend FFI::Library
  ffi_lib FFI::Library::LIBC
  attach_function :strlen, [:string], :size_t
  attach_function :abs, [:int], :int
  attach_function :snprintf, [:pointer, :size_t, :string, :varargs], :int
  callback :compare, [:pointer, :pointer], :int
  attach_function :qsort, [:pointer, :size_t, :size_t, :compare], :void
  attach_function :div, [:int, :int], Class.new(FFI::Struct) { layout :quot, :int, :rem, :int }.by_value
end
p LibC.strlen("picoruby"), LibC.abs(-5)
buffer = FFI::MemoryPointer.new(:char, 32)
LibC.snprintf(buffer, 32, "%d-%s", :int, 42, :string, "x")
p buffer.read_string
numbers = FFI::MemoryPointer.new(:int, 4)
numbers.write_array_of_int([3, 1, 4, 2])
LibC.qsort(numbers, 4, 4, ->(a, b) { a.read_int <=> b.read_int })
p numbers.read_array_of_int(4)
result = LibC.div(17, 5)
p result[:quot], result[:rem]
class Point < FFI::Struct
  layout :x, :int32, :y, :double, :name, [:char, 8]
end
point = Point.new
point[:x] = 7
point[:y] = 1.5
p Point.size, point[:x], point[:y], Point.members, Point.offset_of(:y)
begin
  LibC.attach_function :nonesuch_function, [], :void
rescue FFI::NotFoundError => error
  p error.class
end
