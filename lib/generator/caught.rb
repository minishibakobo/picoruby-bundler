require_relative "answer"

class Caught
  attr_reader :text

  def initialize(told, given, lost)
    pairs = told.filter_map { |name, source| given[name] && (found = yield("part_caught", Answer.plain(source))) && [name, found] }
    @text = pairs.flat_map do |name, found|
      told.filter_map { |other, source| write(other, source, name, told[name], found) if lost.include?(other) }
    end.join("\n")
  end

  private

  def write(name, source, shown, held, found)
    inner, list = source.match(/\{\s*return\s+(\w+)\s*(\(.*\))\s*;\s*\}\s*\z/m)&.captures
    return unless inner == found[:inner]

    words, given = Answer.split(list[1..-2]), Answer.split(found[:given]).map { |word| word.delete(" ") }
    place = given.index("&#{found[:state]}") or return
    state = words[place]
    names = Answer.parameters(held).map(&:first)
    values = names.map { |own| words[given.index { |word| word[/(\w+)\z/, 1] == own } || (return)] }
    head = source[/\A[^{]*/].strip
    <<~C
      struct held_#{name} { long words[#{values.size}]; };
      extern VALUE #{shown}();
      static VALUE body_#{name}(VALUE data) { long *words = ((struct held_#{name} *)data)->words; VALUE (*volatile body)(#{(["long"] * values.size).join(", ")}) = (void *)#{shown}; return body(#{values.each_index.map { |index| "words[#{index}]" }.join(", ")}); }
      #{head}
      {
          struct held_#{name} held = {{ #{values.map { |value| "(long)#{value}" }.join(", ")} }};
          int told = 0;
          VALUE result = rb_protect(body_#{name}, (VALUE)&held, &told);
          if (#{state}) *#{state} = told;
          return result;
      }
    C
  end
end
