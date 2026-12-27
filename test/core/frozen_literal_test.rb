# frozen_string_literal: true

require_relative "check"

def literal = "literal"
def default(text = "default") = text

check("a literal", [true, true, true, true, true]) { ["a", 'a', %q(a), ?a, ""].map(&:frozen?) }
check("literals of an Array and a Hash", [true, true, true, true]) { [*%w[a b], *{"key" => "value"}.first].map(&:frozen?) }
check("adjacent literals", [true, "abc"]) { ["a" "b" "c"].flat_map { [it.frozen?, it] } }
check("heredocs", [true, true, "a\n  b\n"]) { one = <<~ONE; two = <<~TWO; [one.frozen?, two.frozen?, two] }
  a
ONE
  a
    b
TWO
check("__FILE__ and the default of an argument", [true, true]) { [__FILE__.frozen?, default.frozen?] }
check("a literal is the same object each time", [true, true, true]) { [literal.equal?(literal), "same".equal?("same"), literal.equal?(eval("# frozen_string_literal: true\n'literal'"))] }
check("a literal with interpolation", [false, "a1b", "a1b"]) { join = -> { "a#{1}b" }; [join.call.frozen?, join.call, join.call] }
check("copies of a literal", [false, false, false]) { [+"a", "a".dup, String.new("a")].map(&:frozen?) }
check("eval does not take the comment over", [false, false, true]) { ["'a'.frozen?", "# frozen_string_literal: false\n'a'.frozen?", "# frozen_string_literal: true\n'a'.frozen?"].map { eval(it) } }
check("a backquoted command and a Regexp", [false, 1, "a1"]) { [`echo a`.frozen?, "xa1" =~ /a#{1}/, "a1"[/a#{1}/]] }
check("a Symbol of literals", :"a b1") { :"a b#{1}" }
check_raises("String#<< on a literal", FrozenError, "can't modify frozen String: \"a\"") { "a" << "b" }
check_raises("Array#<< on a frozen Array", FrozenError, "can't modify frozen Array: [1]") { [1].freeze << 2 }
check_raises("Hash#[]= on a frozen Hash", FrozenError, "can't modify frozen Hash: {a: 1}") { {a: 1}.freeze[:b] = 2 }
check("a frozen literal among many", [5000, true]) { texts = (1..5000).map { |index| eval("# frozen_string_literal: true\n'text #{index}'") }; GC.start; [texts.each_with_index.count { |text, index| text == "text #{index + 1}" }, literal == "literal"] }

check("Symbol#to_s returns a frozen String", [true, true, "a b", "é"]) { [:a.to_s.frozen?, :"a b".id2name.frozen?, :"a b".to_s, :é.to_s] }
check_raises("Symbol#to_s cannot be appended to", FrozenError, "can't modify frozen String: \"a\"") { :a.to_s << "b" }
check("Symbol in a String with interpolation", ["ab", false]) { text = "#{:a}"; [text << "b", text.frozen?] }

check_finish
