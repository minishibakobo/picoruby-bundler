require_relative "check"
gem "prism", "2.1.0" if RUBY_DESCRIPTION.start_with?("ruby")
require "prism"

def probe(label, &block)
  GC.start
  observe(label, &block)
end

BAD = "1 +"
SELF = __FILE__
DIR = File.dirname(__FILE__)

probe("Prism::VERSION") { Prism::VERSION }
probe("Prism.parse success?") { Prism.parse("1 + 2").success? }
probe("Prism.parse call name") { Prism.parse("1 + 2").value.statements.body.first.name }
probe("Prism.parse error messages") { Prism.parse(BAD).errors.map(&:message) }
probe("Prism.parse raise_error") do
  Prism.parse(BAD, raise_error: :plain)
rescue SyntaxError => e
  [e.class, e.message]
end
probe("Prism.lex token types") { Prism.lex("1 + 2").value.map { |token, _| token.type } }
probe("Prism.parse_lex token types") { Prism.parse_lex("1 + 2").value.last.map { |token, _| token.type } }
probe("Prism.parse_comments") { Prism.parse_comments("# a\n1").map(&:slice) }
probe("Prism.parse_success?") { Prism.parse_success?(BAD) }
probe("Prism.parse_file success?") { Prism.parse_file(SELF).success? }


probe("Prism.dump") { Prism.dump("1 + 2").bytes }
probe("Prism.dump encoding") { Prism.dump("1 + 2").encoding.to_s }
probe("Prism.dump freeze") { Prism.dump("1 + 2", freeze: true).frozen? }
probe("Prism.dump raise_error") { Prism.dump(BAD, raise_error: true) }
probe("Prism.dump_file") { Prism.dump_file(SELF).bytesize }
probe("Prism.lex raise_error") { Prism.lex(BAD, raise_error: :plain) }
probe("Prism.lex success?") { Prism.lex(BAD).success? }
probe("Prism.lex_file") { Prism.lex_file(SELF).value.size }
probe("Prism.parse_lex raise_error") { Prism.parse_lex(BAD, raise_error: :plain) }
probe("Prism.parse_lex_file") { Prism.parse_lex_file(SELF).value.last.size }
probe("Prism.parse_comments raise_error") { Prism.parse_comments(BAD, raise_error: :plain) }
probe("Prism.parse_file_comments") { Prism.parse_file_comments(SELF).size }
probe("Prism.parse_failure?") { [Prism.parse_failure?("1"), Prism.parse_failure?(BAD)] }
probe("Prism.parse_success? raise_error") { Prism.parse_success?(BAD, raise_error: :plain) }
probe("Prism.parse_file_success?") { Prism.parse_file_success?(SELF) }
probe("Prism.parse_file_failure?") { Prism.parse_file_failure?(SELF) }
probe("Prism.profile") { Prism.profile("1 + 2") }
probe("Prism.profile raise_error") { Prism.profile(BAD, raise_error: :plain) }
probe("Prism.profile_file") { Prism.profile_file(SELF) }

probe("Prism.parse raise_error style") do
  Prism.parse(BAD, raise_error: :style)
rescue SyntaxError => e
  e.message
end
probe("Prism.parse raise_error color") do
  Prism.parse(BAD, raise_error: :color)
rescue SyntaxError => e
  e.message
end
probe("Prism.parse raise_error true") do
  Prism.parse(BAD, raise_error: true)
rescue SyntaxError => e
  e.message
end
probe("Prism.parse raise_error invalid symbol") { Prism.parse(BAD, raise_error: :nope) }
probe("Prism.parse raise_error invalid type") { Prism.parse(BAD, raise_error: 1) }
probe("Prism.parse raise_error filepath") do
  Prism.parse(BAD, raise_error: :plain, filepath: "a.rb")
rescue SyntaxError => e
  [e.message, e.path]
end
probe("Prism.parse raise_error argument error") { Prism.parse("def f(a, a); end", raise_error: :plain) }
probe("Prism.parse_file raise_error") { Prism.parse_file(SELF, raise_error: :plain).success? }

probe("Prism.parse unknown keyword") { Prism.parse("1", nope: 1) }
probe("Prism.parse_file missing file") { Prism.parse_file("#{DIR}/prism_missing_file.rb") }
probe("Prism.parse_file directory") { Prism.parse_file(DIR) }
probe("Prism.parse_file filepath") { Prism.parse_file(SELF).source.slice(0, 20) }

probe("Prism.parse options line") { Prism.parse("a\nb", line: 5).value.statements.body.map { |n| n.location.start_line } }
probe("Prism.parse options filepath") { Prism.parse("a", filepath: "x.rb").value.location.start_line }
probe("Prism.parse options frozen_string_literal") { Prism.parse("'a'", frozen_string_literal: true).value.statements.body.first.frozen? }
probe("Prism.parse options command_line") { Prism.parse("1", command_line: "pe").success? }
probe("Prism.parse options version") { %w[3.3 3.4 3.5 4.0 4.1 latest nearest current].map { |v| Prism.parse("it", version: v).value.statements.body.first.class } }
probe("Prism.parse options version invalid") { Prism.parse("1", version: "1.0") }
probe("Prism.parse options encoding") { Prism.parse("a", encoding: "UTF-8").success? }
probe("Prism.parse options encoding false") { Prism.parse("a", encoding: false).success? }
probe("Prism.parse options main_script") { Prism.parse("1", main_script: true).success? }
probe("Prism.parse options partial_script") { Prism.parse("return", partial_script: true).success? }
probe("Prism.parse options freeze") { Prism.parse("1 + 2", freeze: true).value.frozen? }
probe("Prism.parse options attach_comments") { Prism.parse("# a\nb", attach_comments: true).value.statements.body.first.location.leading_comments.map(&:slice) }
probe("Prism.parse options scopes") { Prism.parse("a", scopes: [[:a]]).value.statements.body.first.class }
probe("Prism.parse options scopes Prism::Scope") { Prism.parse("a", scopes: [Prism::Scope.new([:a], [])]).value.statements.body.first.class }
probe("Prism.parse options scopes forwarding") { Prism.parse("foo(*, **, &, ...)", scopes: [Prism::Scope.new([], [:*, :**, :&, :"..."])]).success? }
probe("Prism.parse options scopes forwarding invalid") { Prism.parse("1", scopes: [Prism::Scope.new([], [:x])]) }
probe("Prism.parse options scopes type") { Prism.parse("1", scopes: [1]) }

probe("Prism.parse tree") { Prism.parse("class A; def f(x) = x + 1; end").value.statements.body.first.inspect }
probe("Prism.parse multibyte") { Prism.parse("あ = 'い'").value.statements.body.first.name.to_s }
probe("Prism.parse multibyte offsets") { Prism.parse("'あ' + 1").value.statements.body.first.receiver.location.then { |l| [l.start_offset, l.end_offset, l.start_column, l.end_column] } }
probe("Prism.parse binary source") { Prism.parse("a = \"\xff\"".b).success? }
probe("Prism.parse empty") { Prism.parse("").value.statements.body }
probe("Prism.parse heredoc") { Prism.parse("<<~A\n  x\n  y\nA\n").value.statements.body.first.parts.map(&:unescaped) }
probe("Prism.parse regexp") { Prism.parse("/(?<a>b)/ =~ c").value.statements.body.first.class }
probe("Prism.parse warnings") { Prism.parse("a = 1; a = 1; if (a = 1); end").warnings.map(&:message) }
probe("Prism.parse magic comment") { Prism.parse("# frozen_string_literal: true\n'a'").magic_comments.map { |c| [c.key, c.value] } }
probe("Prism.parse data loc") { Prism.parse("1\n__END__\nabc").data_loc.then { |l| l && [l.start_offset, l.length] } }
probe("Prism.lex tokens") { Prism.lex("a = [1, :b]").value.map { |token, state| [token.type, token.value, state] } }
probe("Prism.parse_lex pair") { Prism.parse_lex("a").value.map(&:class) }
probe("Prism.parse_comments freeze") { Prism.parse_comments("# a", freeze: true).first.frozen? }
probe("Prism.parse_comments types") { Prism.parse_comments("# a\n=begin\nb\n=end\n").map { |c| [c.class, c.trailing?] } }

check_finish
