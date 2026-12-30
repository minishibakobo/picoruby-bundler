require "skiptrace"
def fail_with(value)
  detail = value * 2
  raise ArgumentError, detail.to_s
end
begin
  fail_with(21)
rescue ArgumentError => error
  bindings = error.bindings
  p bindings.first.local_variables.include?(:detail), bindings.first.local_variable_get(:detail), bindings.first.local_variable_get(:value)
end
