module Kernel
  alias_method :__dup_engine, :dup
  alias_method :__clone_engine, :clone

  def dup
    copy = __dup_engine
    copy.__send__(:initialize_dup, self)
    copy
  end

  def clone(freeze: nil)
    unless nil == freeze || true == freeze || false == freeze
      raise ArgumentError, "unexpected value for freeze: #{freeze.class}"
    end
    copy = frozen? && (false == freeze || Kernel.instance_method(:method).bind_call(self, :initialize_clone).owner != Kernel) ? __dup_engine : __clone_engine
    nil == freeze ? copy.__send__(:initialize_clone, self) : copy.__send__(:initialize_clone, self, freeze:)
    copy.freeze if !copy.frozen? && (true == freeze || (nil == freeze && frozen?))
    copy
  end

  private

  def initialize_dup(orig) = self

  def initialize_clone(orig, freeze: nil) = self
end
