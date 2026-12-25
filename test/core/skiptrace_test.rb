require_relative "check"
require "bindex"

def raise_here(argument)
  local = 2
  [1].each { |item| raise "x" }
end

def call_raise
  outer = :o
  raise_here(1)
end

def undefined_method_here
  before = 5
  before.no_such_method
end

def current
  inside = 1
  current_of_callee
end

def current_of_callee = Skiptrace.current_bindings

def rescued
  yield
rescue Exception => e
  e
end

def variables(binding) = binding.local_variables.reject(&:empty?).sort
def place(binding) = [binding.source_location[0] == __FILE__, binding.source_location[1]]

ERROR = rescued { call_raise }

check("Exception#bindings of the raise", [true, 6]) { place(ERROR.bindings[0]) }
check("Exception#bindings of a block", %i[argument item local]) { variables(ERROR.bindings[0]) }
check("Exception#bindings of the method around it", %i[argument local]) { variables(ERROR.bindings[1]) }
check("Exception#bindings evaluates in the caller", [:o, 11]) { [ERROR.bindings[2].eval("outer"), ERROR.bindings[2].source_location[1]] }
check("Exception#bindings before raise", []) { RuntimeError.new.bindings }
check("Exception#bindings of an undefined method", 5) { rescued { undefined_method_here }.bindings[0].local_variable_get(:before) }
check("Exception#bindings stays over a second raise", true) { size = ERROR.bindings.size; rescued { raise ERROR }.bindings.size == size }
check("Exception#bindings leaves instance_variables alone", []) { rescued { raise "x" }.instance_variables }
check("Exception#binding_locations", 1) { ERROR.binding_locations.first.binding.local_variable_get(:argument) }
check("Skiptrace.current_bindings", [[true, 24], [true, 21]]) { current.first(2).map { |binding| place(binding) } }
check("Skiptrace.current_bindings evaluates in the caller", 1) { current[1].eval("inside") }
check("Bindex is Skiptrace", true) { Bindex.equal?(Skiptrace) }
check_finish
