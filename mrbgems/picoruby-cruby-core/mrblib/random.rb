class Random
  class << self
    def new_seed = urandom(16).unpack("Q2").then { |low, high| high << 64 | low }
  end
end
