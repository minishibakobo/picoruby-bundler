require_relative "check"
require "securerandom"

def draws(random) = [random.rand, random.rand(100), random.rand(2.5), random.rand(3..9), random.rand(1.0..2.0), random.rand(2**70), random.bytes(7)]

[0, 1, 42, 2**32, 2**64 + 2**33, -42, 5.9].each do |seed|
  check("Random#rand of the seed #{seed} is repeated", [true, seed.to_i]) { [draws(Random.new(seed)) == draws(Random.new(seed)), Random.new(seed).seed] }
end
check("Random#rand of other seeds differs", 5) { [0, 1, 2**32, 2**33, 2**64 + 1].map { Random.new(it).rand }.uniq.size }
check("Random#rand stays in its range", [true] * 5) do
  random = Random.new(7)
  draw = ->(*limit) { Array.new(200) { random.rand(*limit) } }
  [draw.().all?(0.0...1.0), draw.(3).uniq.sort == [0, 1, 2], draw.(2.5).then { |all| all.all?(0.0...2.5) && all.any? { it % 1 != 0 } }, draw.(3..5).uniq.sort == [3, 4, 5], draw.(1.0..2.0).all?(1.0..2.0)]
end
check("Random.rand of a Float", [Float, true]) { Random.rand(0.5).then { [it.class, it < 0.5] } }
check("Random#bytes", [7, Encoding::BINARY]) { Random.new(1).bytes(7).then { [it.bytesize, it.encoding] } }
check("Random.bytes", [7, Encoding::BINARY]) { Random.bytes(7).then { [it.bytesize, it.encoding] } }
check("Random.new_seed", [true, true]) { [Random.new_seed.is_a?(Integer), Random.new_seed != Random.new_seed] }
check("Random.srand returns the seed before", [5, 6, true]) do
  Random.srand(5)
  first = Random.rand
  before = Random.srand(6)
  now = Random.seed
  Random.srand(5)
  [before, now, first == Random.rand]
end
check("Kernel#srand repeats rand and shuffle", true) do
  results = Array.new(2) do
    srand(9)
    [rand, rand(10), [*1..9].shuffle, [*1..9].sample]
  end
  results.uniq.size == 1
end
[Random, Random.new(3), SecureRandom].each do |random|
  name = random.is_a?(Module) ? random.name : "a Random"
  check("Array#shuffle with #{name}", [*1..20]) { [*1..20].shuffle(random:).sort }
  check("Array#sample with #{name}", [true, 3, 3]) { [[1, 2].include?([1, 2].sample(random:)), [*1..9].sample(3, random:).size, [1, 2, 3].sample(9, random:).size] }
end
last = Object.new
def last.rand(limit) = limit - 1
check("Array#shuffle with an object that has rand", [1, 2, 3]) { [1, 2, 3].shuffle(random: last) }
check("Array#sample of an empty Array", [nil, [], 9]) { [[].sample, [].sample(3), [9].sample] }

Day = Struct.new(:number) do
  include Comparable

  def -(other) = number - other.number
  def +(count) = Day.new(number + count)
  def <=>(other) = number <=> other.number
end
check("rand of a Range that is not of numbers", [[1, 2, 3], 1, 1, true]) do
  first = Day.new(1)
  times = Time.at(0)..Time.at(10)
  [Array.new(100) { Random.rand(first..Day.new(3)).number }.uniq.sort, Random.new(1).rand(first...Day.new(2)).number, Kernel.rand(first..first).number, times.cover?(Random.rand(times))]
end

check("Random.urandom", [16, Encoding::BINARY, true, "", ArgumentError]) { [Random.urandom(16).bytesize, Random.urandom(16).encoding, Random.urandom(16) != Random.urandom(16), Random.urandom(0), (Random.urandom(-1) rescue $!.class)] }
check("Array#shuffle!", [true, [1, 2, 3, 4], [2, 3, 4, 1], FrozenError]) do
  list = [1, 2, 3, 4]
  first = Object.new
  def first.rand(_limit) = 0
  [list.shuffle!.equal?(list), list.sort, [1, 2, 3, 4].shuffle!(random: first), ([1, 2].freeze.shuffle! rescue $!.class)]
end

check_finish
