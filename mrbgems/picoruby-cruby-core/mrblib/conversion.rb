class Array
  def to_ary = self
end

class Float
  def to_int = to_i
end

class Hash
  alias __merge_bang_without_to_hash merge!
  alias __merge_without_to_hash merge
  alias __replace_without_to_hash replace

  def merge!(*others, &block)
    return self if others.empty?
    __merge_bang_without_to_hash(*__implicit_hashes(others), &block)
  end

  alias update merge!

  def merge(*others, &block)
    return dup if others.empty?
    __merge_without_to_hash(*__implicit_hashes(others), &block)
  end

  def replace(other) = __replace_without_to_hash(CRubyCoreConvert.hash(other))

  private

  def __implicit_hashes(list)
    i = 0
    size = list.size
    while i < size
      item = list[i]
      list[i] = CRubyCoreConvert.hash(item) unless Hash === item
      i += 1
    end
    list
  end
end

class File
  class << self
    alias __fnmatch_without_to_str fnmatch

    def fnmatch(pattern, path, *flags) = __fnmatch_without_to_str(CRubyCoreConvert.string(pattern), CRubyCoreConvert.string(path), *flags)

    alias fnmatch? fnmatch
  end
end

class IO
  def self.try_convert(obj)
    return obj if IO === obj
    return nil unless obj.respond_to?(:to_io)
    io = obj.to_io
    return io if io.nil? || IO === io
    raise TypeError, "can't convert #{obj.class} to IO (#{obj.class}#to_io gives #{io.class})"
  end
end
