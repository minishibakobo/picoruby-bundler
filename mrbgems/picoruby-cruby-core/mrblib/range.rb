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
