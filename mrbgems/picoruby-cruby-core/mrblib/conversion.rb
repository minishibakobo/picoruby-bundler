class String
  alias __capitalize_unicode capitalize

  def capitalize(*options)
    return __capitalize_unicode if options.empty?
    self[0, 1].upcase(*options) << (self[1..] || "").downcase(*options)
  end
end

class Hash
  alias __merge_bang_without_to_hash merge!

  def merge!(*others, &block)
    return self if others.empty?
    __merge_bang_without_to_hash(*__implicit_hashes(others), &block)
  end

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
