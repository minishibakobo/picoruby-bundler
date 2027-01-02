require_relative "case"

Case.same("a method of a class that CRuby leaves to what the class inherits is the one that is inherited", <<~'RUBY')
  p 1.step(10, 3), 1.step(10, 3).size, 1.step(10, 3) == 1.step(10, 3), 1.0.step(2.0, 0.5), 1.0.step(2.0, 0.5).size
  p 7.quo(2), 7.quo(2.0), 7.5.div(2), -7.5.remainder(2), 7.5.div(0.5)
  p [3, 1, 2].sort_by { |one| -one }, [1, 2].entries, [1, 2].member?(2)
  p 7.hash == 7.hash, { 7 => 1, 7.0 => 2 }.size, [1, 1.0, 1].uniq
RUBY

Case.same("a method that CRuby gives a class itself stays with the class", <<~'RUBY')
  p proc { |one| one * 2 } === 4, :a.to_s, 1.to_int, -1.5.abs, [1, 2].first, [1, 2].first(1)
  p [Integer === 1, (case 3 when proc { |one| one == 3 } then :proc end)]
  p Binding.instance_method(:local_variables).owner, Refinement.instance_method(:target).owner
  class Module
    def told = name.to_s
  end
  p Comparable.told
RUBY

Case.same("a method that CRuby writes in Ruby is the one of CRuby when its part in C works, as one in C is", <<~'RUBY')
  p [3, 1, 2].then.inspect, 7.then.inspect, [1, 2].fetch_values(0, 1), 5.ceildiv(2), 3.bit_length
  p Marshal.load(Marshal.dump([1, "a", :b, { c: 2.5 }, 2**70, nil])), (Marshal.load("\x04\x08i") rescue $!.class)
  p [1, 2, 3].pack("Cn*"), [65, 66].pack("U*").encoding, "\x01\x00\x02".unpack("Cn"), "abc".unpack1("@1a")
  p Integer("0x1f", 16), Integer("z", exception: false), Float("1.5"), nil.to_i, -3.abs, 2.5.abs
  taken = Queue.new
  reader = Thread.new { 3.times.map { taken.pop } }
  3.times { |one| taken << one }
  p reader.value, Mutex.new.synchronize { 4 }
RUBY

Case.same("a class that CRuby makes whole takes the place that CRuby gives it, and there is one state of random numbers", <<~'RUBY')
  p Random.superclass, Random.new(42).rand(100), Random.new(3) == Random.new(3), Random.new(5).dup.rand(1000)
  srand(5)
  p rand(100), [1, 2, 3, 4].shuffle, [1, 2, 3, 4].sample, Random.rand(3.0), Random.seed, Random.bytes(3)
  p [1, 2, 3].shuffle(random: Random.new(1)), [1, 2, 3].sample(2, random: Random.new(1))
  class Given < Random
    def rand(*) = super
  end
  p Given.new(4).rand(1000), Given.instance_method(:seed).owner, Marshal.load(Marshal.dump(Random.new(3))).rand(9)
RUBY
