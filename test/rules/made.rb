require_relative "../../lib/generator/core"
require_relative "case"

Case.plain("a function that the generator answers for another way counts as made") do |name|
  brief = { "#{name}_one" => "VALUE #{name}_one(VALUE a, int b) { return a; }", "#{name}_two" => "VALUE #{name}_two(VALUE a) { return #{name}_three(0, a); }", "#{name}_three" => "VALUE #{name}_three(int a, VALUE b) { return b; }" }
  Case.expect(%W[#{name}_one #{name}_two], Core.made(Core.allocate.send(:spread, brief, brief.keys, %w[VALUE int]) { true }))
end
