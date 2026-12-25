module GC
  class << self
    alias __stat stat

    def stat(key = nil)
      return __stat if key.nil?
      return key.merge!(__stat) if Hash === key
      __stat.fetch(key) { raise ArgumentError, "unknown key: #{key}" }
    end
  end
end
