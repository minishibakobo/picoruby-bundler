class Random
  alias __initialize_engine initialize
  alias __bytes_engine bytes
  alias __rand_engine rand
  attr_reader :seed

  def initialize(seed = Random.new_seed)
    @seed = seed.to_int
    __initialize_engine(Random.__fold(@seed))
  end

  def bytes(length) = __bytes_engine(length).b

  def rand(*limit)
    case limit[0]
    when Float then __rand_engine * limit[0]
    when Range then Random.__in_range(limit[0]) { __rand_engine(*it) }
    else __rand_engine(*limit)
    end
  end

  class << self
    alias __rand_engine rand
    alias __srand_engine srand
    alias __urandom_engine urandom

    def __fold(seed) = seed.abs.digits(1 << 32).reverse.inject { |folded, digit| (folded * 31 + digit) & 0xffffffff }

    def urandom(length) = __urandom_engine(length).b

    def bytes(length) = urandom(length)

    def rand(*limit)
      case limit[0]
      when Float then __rand_engine * limit[0]
      when Range then __in_range(limit[0]) { __rand_engine(*it) }
      else __rand_engine(*limit)
      end
    end

    def __in_range(range)
      first = range.begin
      return yield([range]) if first.nil? || range.end.nil? || Numeric === first
      width = range.end - first
      return first + yield([]) * width if Float === width
      width = width.to_int
      width -= 1 if range.exclude_end?
      raise ArgumentError, "invalid argument - #{range}" if width < 0
      first + yield([width + 1])
    end

    def new_seed = urandom(16).unpack("Q2").then { |low, high| high << 64 | low }

    def seed = @seed || srand && @seed

    def srand(value = new_seed)
      previous = @seed || new_seed
      @seed = value.to_int
      __srand_engine(__fold(@seed))
      previous
    end
  end
end

module Kernel
  alias __rand_number rand

  def rand(*limit) = Range === limit[0] ? Random.rand(*limit) : __rand_number(*limit)

  def srand(...) = Random.srand(...)

  module_function :rand, :srand
end

class Array
  alias __shuffle_engine! shuffle!
  alias __sample_engine sample

  def shuffle(random: Random) = dup.to_a.shuffle!(random:)

  def shuffle!(random: Random)
    return __shuffle_engine! if random.equal?(Random)
    return __shuffle_engine!(random:) if Random === random
    size.downto(2) do |remaining|
      i = random.rand(remaining)
      self[i], self[remaining - 1] = self[remaining - 1], self[i]
    end
    self
  end

  def sample(*count, random: Random)
    return __sample_engine(*count) if random.equal?(Random)
    return __sample_engine(*count, random:) if Random === random
    count.empty? ? self[random.rand([size, 1].max)] : shuffle(random:).first(*count)
  end
end
