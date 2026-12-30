require "prism"
result = Prism.parse("def add(a, b = 1) = a + b\nadd(1, *[2]) # sum\n")
p result.success?, result.value.statements.body.map(&:type), result.comments.map(&:slice)
puts result.value.inspect
p Prism.lex("a = 1").value.map { |token, _| token.type }
p Prism.parse("def (").errors.map(&:type).first, Prism.parse_success?("1 +")
class Calls < Prism::Visitor
  attr_reader :names
  def initialize = @names = []
  def visit_call_node(node)
    @names << node.name
    super
  end
end
calls = Calls.new
result.value.accept(calls)
p calls.names
