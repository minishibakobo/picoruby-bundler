require_relative "check"

check("json is not in $LOADED_FEATURES after boot", []) { $LOADED_FEATURES.grep(/(\A|\/)json(\/|\.rb\z|\z)/) }

check("prism of a version other than the one in PicoRuby", ["Prism::ProgramNode", 3, "1 + 2"]) do
  require "prism"
  program = Prism.parse("1 + 2").value
  [program.class.name, program.statements.body.first.receiver.value + program.statements.body.first.arguments.arguments.first.value, program.slice]
end
check("ripper on that prism", [:program, [[:binary, [:@int, "1", [1, 0]], :+, [:@int, "2", [1, 4]]]]]) { require "ripper"; Ripper.sexp("1 + 2") }

check_finish
