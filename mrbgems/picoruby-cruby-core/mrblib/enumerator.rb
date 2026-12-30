module Kernel
  def to_enum(method = :each, *args, **options, &size)
    enumerator = Enumerator.allocate
    enumerator.__send__(:__initialize_without_size, self, method, *args, **options)
    enumerator.__size = size
    enumerator
  end
  alias enum_for to_enum
end

class Enumerator
  alias __initialize_without_size initialize
  attr_writer :__size

  def initialize(*sizes, &block)
    raise ArgumentError, "tried to create Proc object without a block" unless block
    raise ArgumentError, "wrong number of arguments (given #{sizes.size}, expected 0..1)" if sizes.size > 1
    __initialize_without_size(&block)
    @__size = sizes[0]
  end
end

class Hash
  %i[select filter reject select! filter! reject! keep_if delete_if].each do |name|
    engine = instance_method(name)
    define_method(name) do |&block|
      block ? engine.bind_call(self) { |key, value| block.call(key, value) } : to_enum(name)
    end
  end
end
