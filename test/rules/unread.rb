require_relative "../../lib/generator/core"
require_relative "case"

Case.plain("a function that gives the fixed definition what it does not read cannot be answered by it") do |name|
  unread = Unread.new(<<~C)
    void
    #{name}_one(VALUE own, int all, int (*body)(int, int))
    {
        if (own) { body(1, 2); }
    }
    VALUE (#{name}_two)(VALUE own, int all) { return all ? own : 0; }
  C
  given = ["#{name}_one(own, 1, 0);", "if (own) { #{name}_one(own, (true), 0); }", "#{name}_one(own, 0, 0);", "#{name}_one(1, own, 0);", "#{name}_two(own, 1);", "#{name}_three(own, 1);"]
  Case.expect([true, true, false, false, false, false], given.map { |text| unread.asked?("static VALUE #{name}(VALUE own) { #{text} return own; }") })
end
