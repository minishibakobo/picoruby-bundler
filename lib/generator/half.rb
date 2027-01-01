require_relative "unit"

class Half
  SUFFIX = "_half"
  ONLY = /\A[^{]*\{\s*return\s+(\w+)\s*\((.*)\)\s*;\s*\}\s*\z/m

  def initialize(units, given, tags, types)
    @given = given
    @tags = tags
    @types = types
    @body, @origin, @static = {}, {}, {}
    units.each do |unit|
      unit.functions.each do |piece|
        @body[piece.name], @origin[piece.name], @static[piece.name] = piece.text, piece.origin.to_s, piece.text.match?(/\A[^{]*\bstatic\b/)
      end
    end
    @maker = maker(units)
    @words = @body.transform_values { |body| body.scan(/[A-Za-z_]\w*/).uniq.select { |word| @body[word] || word == @maker } }
    near = @words.select { |_, words| words.include?(@maker) }.keys
    @makers = @words.keys.select { |name| reach(name).intersect?(near) }
    @whole = whole
    @tag = tag
  end

  def narrowed = [@tag, *kept.keys].uniq

  def kept = @kept ||= parts.to_h { |tag| [tag, members(tag) & read] }.reject { |_, names| names.empty? }

  def narrow(piece) = Half.narrow(piece, kept)

  def self.narrow(piece, kept)
    piece.source ||= piece.text if kept[piece.name]
    kept[piece.name]&.each { |name| piece.text = piece.text.sub(/[^;{}]*\b#{name}\s*(?::\s*\d+\s*)?;/, "") }
  end

  def lend(unit)
    @given.each_key do |name|
      core = @body[name]&.[](ONLY, 1)
      next if name == @whole || !@body[core] || !makes?(reach(core))

      piece = unit.functions.find { |item| item.name == core } or next
      first = parameters(piece.text).first
      kept = piece.text[/\breturn\s+(\w+)\s*;\s*\}\s*\z/, 1] or next
      inner = @words[core].select { |word| @body[word]&.match?(/\A[^{(]*\bVALUE\s+#{word}\s*\(/) && makes?(reach(word)) }
      next if inner.empty?

      set = /\b#{kept}\s*=\s*(?:#{inner.join("|")})\s*\(\s*#{first}\b/
      lent = piece.text.scan(/\b#{kept}\s*=\s*(\w+)\s*\(\s*#{first}\b/).flatten & inner
      span = around(piece.text, set) or next
      text = piece.text.dup
      text[span] = "#{kept} = #{name}(#{first});"
      text = text.gsub(/\(void\)[^;{}]*\b(?:#{inner.join("|")})\s*\(\s*(\w+)\s*\)[^;{}]*;/) { "(void)#{name}(#{$1});" }
      piece.text = text
      unit.functions.select { |item| lent.include?(item.name) && alone?(item.text) }.each do |item|
        item.text = "#{item.text[/\A[^{]*/]}{ return #{name}(#{parameters(item.text).first}); }"
      end
    end
  end

  def divide(unit)
    whole = unit.functions.find { |piece| piece.name == @whole } or return
    core = whole.text[ONLY, 1]
    return unless core && @static[core]

    names = near(core)
    others = unit.functions.select { |piece| piece.name != @whole && !@given[piece.name] && piece.text[ONLY, 1] == core }
    others.each do |piece|
      names_in = parameters(piece.text)
      piece.text = "#{piece.text[/\A[^{]*/]}{ unsigned long made = #{@whole}(#{names_in.join(", ")}); root_half_begin(#{names_in.first}); return root_half_end(made, #{core}#{SUFFIX}(#{piece.text[ONLY, 2]})); }"
    end
    place = unit.pieces.index { |piece| piece.kind == :function && (piece.name == @whole || others.include?(piece)) }
    copies = names.map { |name| copy(unit.functions.find { |piece| piece.name == name }, names) }
    unit.pieces.insert(place, *copies.map { |piece| Unit::Piece.new("#{piece.text[/\A[^{]*/]};", :prototype, piece.name, piece.origin) })
    unit.pieces.push(*copies, Unit::Piece.new(whole.text.sub(/\b#{@whole}\b/, "root_half").sub(/\b#{core}\b/, "#{core}#{SUFFIX}"), :function, "root_half", whole.origin))
  end

  private

  def single(found, what)
    found.uniq.size == 1 ? found.first : abort("the source of CRuby does not tell #{what}: #{found.uniq.join(" ")}")
  end

  def maker(units)
    found = units.flat_map(&:pieces).select { |piece| piece.kind == :prototype && @given[piece.name] && piece.origin.to_s.match?(%r{(?:\A|/)gc/[^/]+\.h\z}) }
    single(found.select { |piece| piece.text.match?(/\bVALUE\s+#{piece.name}\s*\([^)]*\bsize_t\s+\w/) }.map(&:name), "what allocates")
  end

  def whole
    found = @given.keys.select do |name|
      core = @body[name]&.[](ONLY, 1)
      core && @body[core] && parameters(@body[name]) != ["void"] && makes?(reach(core)) && @body.any? { |other, text| other != name && !@given[other] && text[ONLY, 1] == core }
    end
    single(found, "what makes a class")
  end

  def tag
    names = reach(@body[@whole][ONLY, 1])
    body = names.select { |name| @words[name].any? { |word| @origin[word] != @origin[name] && @makers.include?(word) } }
    found = body.flat_map { |name| @body[name].scan(/\bstruct\s+(\w+)/).flatten }.uniq
    single(found.select { |tag| @tags[tag] && (found - [tag]).none? { |other| @tags[tag].match?(/\bstruct\s+#{other}\s+\w+\s*;/) } }, "the content of a class")
  end

  def makes?(names) = names.any? { |name| name == @maker || @makers.include?(name) || (@words[name] || []).intersect?(@makers) }

  def parameters(text) = text[/\((.*?)\)\s*\{/m, 1].split(",").map { |item| item[/(\w+)\s*\z/, 1] }

  def alone?(text) = parameters(text).drop(1).none? { |name| text[/\{.*/m].match?(/\b#{name}\b/) }

  def around(text, set)
    first = text.index(set) or return
    last = text.rindex(set)
    spans = text.to_enum(:scan, /\bif\s*\(/).filter_map do
      start = $~.begin(0)
      stop = closed(text, $~.end(0) - 1)
      loop do
        stop = text.match(/\G\s*\{/, stop + 1) ? closed(text, $~.end(0) - 1) : text.index(";", stop)
        break unless text.match(/\G\s*else\b/, stop + 1)

        stop = $~.end(0) - 1
        stop = closed(text, $~.end(0) - 1) if text.match(/\G\s*if\s*\(/, stop + 1)
      end
      start..stop if start < first && stop > last
    end
    spans.sort_by { |span| -span.begin }.reduce do |inner, outer|
      rest = text[outer.begin...inner.begin] + text[inner.end + 1..outer.end]
      rest.match?(/\{\s*\}\s*\z/) ? outer : (break inner)
    end || (first..text.index(";", first))
  end

  def closed(text, start)
    depth = 0
    place = start
    while (found = text.match(/\G(?:"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|.)/m, place))
      depth += 1 if "({".include?(found[0])
      depth -= 1 if ")}".include?(found[0])
      return place if depth.zero?

      place = found.end(0)
    end
  end

  def copy(piece, names) = Unit::Piece.new(piece.text.gsub(/\b(?:#{names.join("|")})\b/) { |name| "#{name}#{SUFFIX}" }, :function, "#{piece.name}#{SUFFIX}", piece.origin, nil, nil, true)

  def near(name)
    found = [name]
    found.each { |item| found.concat(@words[item].select { |word| @static[word] && @origin[word] == @origin[name] && !found.include?(word) }) }
    found
  end

  def reach(name)
    found = [name]
    found.each { |item| found.concat((@words[item] || []).select { |word| @static[word] && (@origin[word].end_with?(".h") || @origin[word] == @origin[name]) && !found.include?(word) }) }
    found
  end

  def read
    @read ||= @given.keys.select { |name| @body[name] }.map { |name| reach(name) }.reject { |names| makes?(names) }.flatten.uniq.flat_map { |name| @body[name].scan(/(?:->|\.)\s*(\w+)/).flatten }.uniq
  end

  def parts
    outer = @tags.values.select { |text| text.match?(/\bstruct\s+#{@tag}\s+\w+\s*;/) }
    [@tag, *outer.flat_map { |text| text[/\{(.*)\}/m, 1].scan(/(?:\bstruct\s+)?\b(\w+)\s+\w+\s*;/).flatten.map { |name| @types.fetch(name, name) } }].uniq.select { |tag| @tags[tag] }
  end

  def members(tag)
    @tags[tag][/\{(.*)\}/m, 1].scan(/([^;{}]*?)\b(\w+)\s*(?::\s*\d+\s*)?;/).filter_map { |type, name| name if type.match?(/\*|\bVALUE\b/) || type.scan(/\w+/).any? { |word| @types[word] == :function } }
  end
end
