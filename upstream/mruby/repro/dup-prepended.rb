module P
  def hi = "P" + super
end
class A
  prepend P
  def hi = "A"
  def bye = "bye"
end
b = A.dup
b.class_eval { undef_method :bye }
p A.new.respond_to?(:bye), b.new.respond_to?(:bye), b.new.hi
p b.ancestors.size == A.ancestors.size
b.class_eval { def hi = "B" }
p A.new.hi, b.new.hi
m = Kernel.dup
p m.instance_methods(false).size == Kernel.instance_methods(false).size
