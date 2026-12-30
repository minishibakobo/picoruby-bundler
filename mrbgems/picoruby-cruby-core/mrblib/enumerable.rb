class Enumerator
  class Chain < Enumerator
    undef_method :feed, :next, :next_values, :peek, :peek_values
  end
end

module Enumerable
  alias __hash_of_elements hash
end

[Array, Hash, Struct].each do |klass|
  klass.send(:alias_method, :hash, :__hash_of_elements)
end

class Hash
  def hash
    result = size
    each { |key, value| result ^= [key, value].hash }
    result
  end
end

module Enumerable
  remove_method :hash
  remove_method :__hash_of_elements
end

class IO
  remove_method :hash
end
