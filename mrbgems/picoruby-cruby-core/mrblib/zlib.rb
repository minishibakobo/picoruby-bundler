class Zlib::Inflate
  alias __inflate_whole inflate

  def inflate(string = nil)
    output = __inflate_whole(string)
    return output unless block_given?
    yield output unless output.empty?
    nil
  end
end

class Zlib::GzipFile
  def self.wrap(*arguments, **options, &block)
    gzip = new(*arguments, **options)
    return gzip unless block
    begin
      yield gzip
    ensure
      gzip.close unless gzip.closed?
    end
  end
end

class Zlib::GzipReader
  alias __initialize_utf8 initialize

  def initialize(io, external_encoding: nil, **options)
    @external_encoding = external_encoding && Encoding.find(external_encoding)
    __initialize_utf8(io, **options)
  end

  def external_encoding = @external_encoding || Encoding.default_external

  def __utf8(string) = string.force_encoding(external_encoding)
end
