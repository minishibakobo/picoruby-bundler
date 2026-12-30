module Marshal
  class << self
    alias __dump_to_string dump

    def dump(object, io = nil)
      data = __dump_to_string(object)
      return data unless io
      io.write(data)
      io
    end
  end
end
