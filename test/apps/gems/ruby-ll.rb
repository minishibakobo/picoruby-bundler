require "ll"
GRAMMAR = <<~'RLL'
  %name Calculator;
  %terminals T_INT T_PLUS T_OPEN T_CLOSE;
  %inner
  {
    def initialize(tokens) = @tokens = tokens
    def each_token = @tokens.each { |token| yield token }.then { yield [-1, nil] }
  }
  sum = value rest { val[0] + val[1] };
  rest = T_PLUS value rest { val[1] + val[2] } | _ { 0 };
  value = T_INT { val[0] } | T_OPEN sum T_CLOSE { val[1] };
RLL
tree = LL::Parser.new(GRAMMAR, "calculator.rll").parse
compiler = LL::GrammarCompiler.new
grammar = compiler.compile(tree)
p grammar.valid?, grammar.rules.map(&:name)
source = LL::CodeGenerator.new.generate(LL::ConfigurationCompiler.new.generate(grammar))
puts source
eval(source)
p Calculator.new([[:T_INT, 3], [:T_PLUS, "+"], [:T_OPEN, "("], [:T_INT, 4], [:T_PLUS, "+"], [:T_INT, 5], [:T_CLOSE, ")"]]).parse
begin
  Calculator.new([[:T_PLUS, "+"]]).parse
rescue LL::ParserError => error
  p error.class
end
