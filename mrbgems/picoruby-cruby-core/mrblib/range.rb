class Range
  def bsearch
    return to_enum(:bsearch) unless block_given?
    low, high = self.begin, self.end
    raise NotImplementedError, "PicoRuby searches a range of two Integers only, not #{inspect}" unless Integer === low && Integer === high
    high -= 1 if exclude_end?
    found = nil
    while low <= high
      middle = (low + high) / 2
      case answer = yield(middle)
      when true
        found = middle
        high = middle - 1
      when false, nil then low = middle + 1
      when Numeric
        return middle if answer == 0
        answer < 0 ? high = middle - 1 : low = middle + 1
      else raise TypeError, "wrong argument type #{answer.class} (must be numeric, true, false or nil)"
      end
    end
    found
  end
end
