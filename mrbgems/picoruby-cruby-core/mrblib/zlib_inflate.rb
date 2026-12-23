class Zlib::Inflate
  alias __inflate_whole inflate

  def inflate(string = nil)
    output = __inflate_whole(string)
    return output unless block_given?
    yield output unless output.empty?
    nil
  end
end
