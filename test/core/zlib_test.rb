require_relative "check"
require "stringio"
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
check("Zlib::GzipWriter to a StringIO in UTF-8", ["é" * 100, 200]) do
  io = StringIO.new
  gzip = Zlib::GzipWriter.new(io)
  gzip.write("é" * 100)
  gzip.finish
  text = Zlib::GzipReader.new(StringIO.new(io.string)).read
  [text, text.bytesize]
end
check("Zlib::GzipReader#each_line", ["a\n", "b\n"]) { Zlib::GzipReader.new(StringIO.new(Zlib.gzip("a\nb\n"))).each_line.to_a }

check_finish
