require "zstd-ruby"
text = "picoruby " * 100
packed = Zstd.compress(text, level: 3)
p packed.bytesize < text.bytesize, Zstd.decompress(packed) == text, Zstd.zstd_version > 10_000
stream = Zstd::StreamingCompress.new
chunks = stream.compress("abc")
stream << "def"
chunks += stream.finish
reader = Zstd::StreamingDecompress.new
p reader.decompress(chunks)
begin
  Zstd.decompress("bad data")
rescue RuntimeError => error
  p error.class
end
