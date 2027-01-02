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
