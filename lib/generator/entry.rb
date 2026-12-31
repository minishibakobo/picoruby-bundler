require_relative "answer"

class Entry
  attr_reader :name, :text

  def initialize(units, told, given, tags, types)
    @tags, @types = tags, types
    @told = told
    held = told.filter_map { |name, source| [name, Answer.plain(source)] if given[name] }.sort
    native = nil
    held.each { |_, body| native ||= yield("part_native", body) }
    function = nil
    piece = units.lazy.flat_map(&:functions).find { |item| item.source && item.origin.to_s.end_with?(".h") && (function = yield("whole_function", Answer.plain(item.source))) }
    return unless native && piece

    @name = native[:look]
    write(native, function, piece)
  end

  private

  def tag(text) = text[/\bstruct\s+(\w+)/, 1] || text.scan(/\w+/).filter_map { |word| @types[word] }.first

  def members(name) = @tags[name].to_s[/\{(.*)\}/m, 1].to_s.split(";").map(&:strip).select { |line| line.match?(/\w\s*\z/) && !line.match?(/[{}]/) }

  def write(native, function, piece)
    source = @told[@name] or return @name = nil
    entry = tag(source[/\A[^(]*/])
    inner = tag(Answer.parameters(piece.source).first.last)
    lines = members(entry)
    place = lines.find { |line| line.include?("*") && tag(line) == inner } or return @name = nil
    words = lines.reject { |line| line.equal?(place) || line[/(\w+)\z/, 1] == native[:flags] }.filter_map do |line|
      kind = line[/\b(VALUE|ID)\b/, 1] or next
      "*(#{kind} *)&made->entry.#{line[/(\w+)\z/, 1]} = #{kind == "ID" ? "id" : "home"};"
    end
    @text = <<~C
      extern int root_method(VALUE klass, ID id, void **body, VALUE *home);
      extern void *root_scrap(unsigned long size);
      #{source[/\A[^{(]*/].strip}(VALUE klass, ID id)
      {
          struct { struct #{entry} entry; struct #{inner} inner; } *made;
          void *body;
          VALUE home;
          if (!root_method(klass, id, &body, &home)) return 0;
          made = root_scrap(sizeof(*made));
          if (rb_method_basic_definition_p(klass, id)) made->entry.#{native[:flags]} |= (#{native[:mask]});
          *(struct #{inner} **)&made->entry.#{place[/(\w+)\z/, 1]} = &made->inner;
          made->inner.#{function[:kind]} = body ? #{function[:name]} : ~0;
          made->inner.#{function[:body]}.#{function[:inner]}.#{function[:place]} = body;
          #{words.join("\n    ")}
          return (void *)made;
      }
    C
  end
end
