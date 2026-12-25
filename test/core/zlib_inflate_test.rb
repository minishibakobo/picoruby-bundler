require_relative "check"
require "zlib"

check("Zlib::Inflate#inflate with a block", ["hello " * 1000, nil]) do
  inflate = Zlib::Inflate.new(32 + Zlib::MAX_WBITS)
  output = +""
  returned = nil
  Zlib.gzip("hello " * 1000).bytes.each_slice(20) { |part| returned = inflate.inflate(part.pack("C*")) { |chunk| output << chunk } }
  inflate.finish
  inflate.close
  [output, returned]
end
check("Zlib::Inflate#inflate without a block", "hello") { Zlib::Inflate.new.inflate(Zlib.deflate("hello")) }

check_finish
