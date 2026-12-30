require "snappy"
text = "picoruby " * 100
packed = Snappy.deflate(text)
p packed.bytesize < text.bytesize, Snappy.inflate(packed) == text, Snappy.valid?(packed), Snappy.valid?("bad!!")
begin
  Snappy.inflate("\xff\xff\xff\xff\xff\xff".b)
rescue Snappy::Error => error
  p error.class.ancestors.include?(StandardError)
end
