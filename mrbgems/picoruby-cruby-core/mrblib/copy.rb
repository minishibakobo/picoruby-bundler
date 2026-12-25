module Kernel
  alias_method :__clone_engine, :clone

  def clone(freeze: nil)
    return __clone_engine if nil == freeze
    raise ArgumentError, "unexpected value for freeze: #{freeze.class}" unless true == freeze || false == freeze
    if Kernel.instance_method(:method).bind_call(self, :initialize_clone).owner == Kernel
      copy = frozen? && false == freeze ? dup : __clone_engine
    else
      copy = self.class.allocate
      instance_variables.each { copy.instance_variable_set(it, instance_variable_get(it)) }
      copy.__send__(:initialize_clone, self, freeze:)
    end
    true == freeze ? copy.freeze : copy
  end

  private

  def initialize_clone(orig, freeze: nil)
    initialize_copy(orig)
    self
  end
end
