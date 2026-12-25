require_relative "check"
require "racc/static"
require "stringio"

GRAMMAR = <<~'Y'
  class Calculator
    prechigh
      nonassoc UMINUS
      left '*' '/'
      left '+' '-'
    preclow
    options no_result_var
  rule
    target : expression | { 0 }
    expression : expression '+' expression { val[0] + val[2] }
      | expression '-' expression { val[0] - val[2] }
      | expression '*' expression { val[0] * val[2] }
      | expression '/' expression { val[2] == 0 ? yyerror : val[0] / val[2] }
      | '(' expression ')' { val[1] }
      | '(' error ')' { @recovered = true; yyerrok; -1 }
      | '-' NUMBER =UMINUS { -val[1] }
      | STOP { yyaccept }
      | NUMBER
  end
  ---- inner
    attr_reader :recovered, :errors

    def tokens(text) = text.scan(/\d+|\S/).map { |word| word.match?(/\d/) ? [:NUMBER, word.to_i] : word == "!" ? [:STOP, word] : [word, word] }

    def parse(text)
      @tokens = tokens(text)
      do_parse
    end

    def parse_each(text, finish: true)
      @text = text
      @finish = finish
      yyparse(self, :each_token)
    end

    def each_token
      tokens(@text).each { yield it }
      yield [false, "end"] if @finish
    end

    def next_token = @tokens.shift
  ---- footer
Y

def parser_class(grammar, debug: false)
  result = Racc::GrammarFileParser.parse(grammar, "calculator.y")
  states = Racc::States.new(result.grammar).nfa
  states.dfa
  parameters = result.params.dup
  parameters.filename = "calculator.y"
  parameters.debug_parser = debug
  eval(Racc::ParserFileGenerator.new(states, parameters).generate_parser, TOPLEVEL_BINDING)
  Object.send(:remove_const, :Calculator)
end

CALCULATOR = parser_class(GRAMMAR)

class Reporting < CALCULATOR
  def on_error(token, value, stack)
    (@errors ||= []) << [token_to_str(token), value, stack.dup]
  end
end

observe("Racc::Parser.racc_runtime_type") { [Racc::Parser.racc_runtime_type, Racc::Parser::Racc_Runtime_Core_Version] }
observe("Racc::Parser#do_parse") { ["1 + 2 * 3", "(1 + 2) * 3", "-4 - 5", "", "8 / 2 / 2"].map { CALCULATOR.new.parse(it) } }
observe("Racc::Parser#do_parse of a long input") { CALCULATOR.new.parse((1..3000).to_a.join(" + ")) }
observe("Racc::Parser#yyparse") { CALCULATOR.new.parse_each("1 + 2 * 3") }
observe("Racc::Parser#yyparse of tokens without an end") { CALCULATOR.new.parse_each("1 + 2", finish: false) }
observe("Racc::Parser#yyparse with an error") { Reporting.new.then { [it.parse_each("1 + + 2"), it.errors] } }
observe("Racc::Parser#on_error") { CALCULATOR.new.parse("1 + * 2") }
observe("Racc::Parser#on_error at the end of the input") { CALCULATOR.new.parse("1 +") }
observe("Racc::Parser#on_error of an unknown token") { CALCULATOR.new.parse("1 ?") }
observe("Racc::Parser#on_error that returns") { Reporting.new.then { [it.parse("(1 + * 2) + 5"), it.recovered, it.errors] } }
observe("Racc::Parser#yyerror") { Reporting.new.then { [it.parse("(1 / 0) + 5"), it.recovered, it.errors] } }
observe("Racc::Parser#yyaccept") { CALCULATOR.new.parse("7 + !") }
observe("Racc::Parser#next_token with a wrong value") { Class.new(CALCULATOR) { def next_token = :wrong }.new.then { it.do_parse } }
observe("Racc::Parser#next_token with a wrong size") { Class.new(CALCULATOR) { def next_token = [1] }.new.then { it.do_parse } }
observe("Racc::Parser#next_token with an error") { Class.new(CALCULATOR) { def next_token = raise(IOError, "no more") }.new.then { it.do_parse } }
observe("Racc::Parser#do_parse with yydebug") do
  output = StringIO.new
  debugging = parser_class(GRAMMAR, debug: true)
  debugging.class_eval do
    define_method(:initialize) do
      @yydebug = true
      @racc_debug_out = output
    end
  end
  [debugging.new.parse("1 + 2"), output.string]
end

check_finish
