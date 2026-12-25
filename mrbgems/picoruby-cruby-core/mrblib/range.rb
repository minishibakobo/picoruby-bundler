class Range
  alias __cover_value cover?
  alias __include_value include?

  def cover?(value)
    return __cover_value(value) unless Range === value
    first, last = value.begin, value.end
    return false if first.nil? && !self.begin.nil? || last.nil? && !self.end.nil?
    if first && last
      order = first <=> last
      return false if order.nil? || order > 0 || order == 0 && value.exclude_end?
    end
    return false unless first.nil? || __cover_value(first)
    return true if last.nil? || self.end.nil?
    order = self.end <=> last
    return false if order.nil?
    return order >= 0 if exclude_end? == value.exclude_end?
    return order > 0 if exclude_end?
    return true if order >= 0
    greatest = begin
      value.max
    rescue TypeError
      nil
    end
    !greatest.nil? && (self.end <=> greatest) >= 0
  end

  def include?(value)
    return __include_value(value) unless String === value && String === self.begin && String === self.end
    return __include_value(value) if value.size == 1 && self.begin.size == 1 && self.end.size == 1
    self.begin.upto(self.end, exclude_end?) { return true if it == value }
    false
  end

  alias member? include?
end

module RangeSearch
  LEAST = -1 << 63

  def self.between(low, high)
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

  def self.above(low, &block)
    step = 1
    loop do
      answer = yield(low + step)
      return low + step if answer == 0
      return between(low, low + step, &block) if answer == true || Numeric === answer && answer < 0
      low += step
      step *= 2
    end
  end

  def self.below(high, &block)
    step = 1
    loop do
      answer = yield(high - step)
      return high - step if answer == 0
      return between(high - step, high, &block) if !answer || Numeric === answer && answer > 0
      high -= step
      step *= 2
    end
  end

  def self.place(float)
    bits = [float == 0 ? 0.0 : float].pack("G").unpack1("q>")
    bits < 0 ? LEAST - bits : bits
  end

  def self.float(place) = [place < 0 ? LEAST - place : place].pack("q>").unpack1("G")
end

class Range
  alias __minmax_of_elements minmax
  alias __count_of_elements count

  def minmax(&block) = block ? __minmax_of_elements(&block) : [min, max]

  def count(*object, &block)
    return __count_of_elements(*object, &block) if block || !object.empty?
    return Float::INFINITY if self.begin.nil? || self.end.nil? || self.end == Float::INFINITY
    Integer === self.begin && Integer === self.end ? size : __count_of_elements
  end

  def bsearch(&block)
    return to_enum(:bsearch) unless block
    low, high = self.begin, self.end
    if Float === low || Float === high
      low = RangeSearch.place((low || -Float::INFINITY).to_f)
      high = RangeSearch.place((high || Float::INFINITY).to_f)
      high -= 1 if exclude_end?
      found = RangeSearch.between(low, high) { yield RangeSearch.float(it) }
      return found && RangeSearch.float(found)
    end
    raise TypeError, "can't do binary search for #{(low.nil? ? high : low).class}" unless (Integer === low || low.nil?) && (Integer === high || high.nil?) && (low || high)
    return RangeSearch.above(low, &block) if high.nil?
    high -= 1 if exclude_end?
    low.nil? ? RangeSearch.below(high, &block) : RangeSearch.between(low, high, &block)
  end
end
