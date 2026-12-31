require_relative "unit"

class Casts
  BYTES = /\A\(\s*(?:(?:const|unsigned|volatile)\s+)*char\s*\*\s*\)\z/
  WORD = /\A[A-Za-z_]\w*\z/
  KIND = /\A\s*(?:(?:const|volatile|struct|union|enum|unsigned|signed|long|int|short|char|void|double|float|_Bool|restrict|__restrict)\s*|\w+(?:_t|_struct)\b\s*|VALUE\s*|ID\s*)[\w\s*]*\z/

  def self.tags(units, base, made: false)
    texts = units.flat_map { |unit| unit.pieces.select { |piece| %i[tag type].include?(piece.kind) } }.map(&:text).uniq
    found = [*base, *(marked(units, texts) if made)].to_h { |name| [name, true] }
    loop do
      size = found.size
      texts.each do |text|
        first = text[/\{\s*(?:const\s+)?struct\s+(\w+)\s+\w+\s*;/m, 1]
        next unless first && found[first]

        [text[/\bstruct\s+(?:__attribute__\s*\(\(.*?\)\)\s*)?(\w+)\s*\{/m, 1], (text[/\}\s*(\w+)\s*;\s*\z/, 1] if text.match?(/\A(?:__extension__\s*)?typedef\b/))].compact.each { |name| found[name] = true }
      end
      texts.each { |text| found[$2] = true if text =~ /\Atypedef\s+(?:const\s+)?struct\s+(\w+)\s+(\w+)\s*;\z/ && found[$1] }
      return found.keys if found.size == size
    end
  end

  def self.marked(units, texts)
    heads = texts.filter_map { |text| text[/\bstruct\s+(\w+)\s*\{\s*(?:const\s+)?VALUE\s+flags\s*;/, 1] }
    named = texts.filter_map { |text| [$2, $1] if text =~ /\Atypedef\s+(?:const\s+)?struct\s+(\w+)\s+(\w+)\s*;\z/ && heads.include?($1) }.to_h
    makers = {}
    casts = units.flat_map do |unit|
      unit.functions.flat_map do |piece|
        makers[piece.name] = true if piece.text.match?(/\A[^{(]*\bVALUE\s+#{piece.name}\s*\(/)
        piece.text.scan(/\(\s*(?:const\s+)?(?:struct\s+)?(\w+)\s*(?:const\s*)?\*\s*\)\s*\(*\s*(\w+)\s*\(/)
      end
    end.uniq
    casts.filter_map { |tag, maker| (named[tag] || (tag if heads.include?(tag))) if makers[maker] }.uniq
  end

  def self.heads(unit, base) = unit.pieces.filter_map { |piece| piece.text[/\{\s*(?:const\s+)?struct\s+#{base}\s+(\w+)\s*;/, 1] if %i[tag type].include?(piece.kind) }.uniq

  def initialize(tags, noted, hidden = [], heads = [])
    @head = /\A[\s)]*->\s*(?:#{heads.join("|")})\b/ if heads.any?
    @hidden = hidden.to_h { |name| [name, true] }
    @noted = noted.to_h { |name| [name, true] }
    @beyond = /\A\s*\+\s*(?<past>(?:sizeof|__builtin_offsetof)\s*(?<round>\(\s*(?:struct\s+)?(?:#{tags.join("|")})\b(?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)))/
    @passed = /(\b(?:struct\s+)?(?:#{tags.join("|")})\s*\*)(\s*(?:(?:const|restrict|__restrict)\s+)*\w+\s*=\s*)\(\s*(?:const\s+)?void\s*(?:const\s*)?\*\s*\)/
    @open = /\A\(\s*(?:(?:const|volatile)\s+)*(?:struct\s+)?(#{tags.join("|")})\s*(?:const\s*)?\*\s*(?:(?:const|restrict|__restrict)\s*)*\)\z/
  end

  def rewrite(text, values = {})
    @values = values
    @words = text.gsub(@passed) { "#{$1}#{$2}(#{$1})" }.scan(Unit::TOKEN)
    sequence(0, @words.size)
  end

  private

  def sequence(from, to)
    done = +""
    place = from
    while place < to
      text, place = step(place, to)
      done << text
    end
    done
  end

  def step(place, to)
    word = @words[place]
    return [word, place + 1] unless word == "("

    last = pair(place, to)
    inner = @words[place..last].join
    kind = inner.match(@open)
    if inner.match?(BYTES) && (stop = operand(last + 1, to)) && @values[@words[(last + 1)...stop].join.delete("() ")]
      return ["(#{inner}root_view(#{@words[(last + 1)...stop].join}, sizeof(struct #{Core.base}) + 1))", stop]
    end
    if inner[1..-2].match?(KIND) && !inner.include?("*") && (stop = operand(last + 1, to)) && @values[@words[(last + 1)...stop].join.delete("() ")] && (past = @words[stop...to].join[@beyond, :past])
      return ["(#{inner}root_view(#{@words[(last + 1)...stop].join}, #{past} + 1))", stop]
    end
    if (kind || inner.match?(/\A\(\s*VALUE\s*\)\z/)) && (stop = operand(last + 1, to))
      body = sequence(last + 1, stop)
      return ["#{inner}#{body}", stop] if body.match?(/\A\s*\(*\s*-?\d\w*\s*\)*\s*\z/)
      return ["(#{inner}#{@noted[kind[1]] ? "root_note" : "root_view"}((unsigned long)(#{body}), #{@hidden[kind[1]] ? 0 : @head&.match?(@words[stop, 12].join) ? "sizeof(struct #{Core.base})" : "sizeof(#{inner[1..-2].sub(/\*[^*]*\z/, "")})"}))", stop] if kind
      return ["root_name((unsigned long)(#{body}))", stop]
    end
    ["(#{sequence(place + 1, last)})", last + 1]
  end

  def pair(place, to)
    level = 0
    place.upto(to - 1) do |index|
      level += 1 if @words[index] == "("
      level -= 1 if @words[index] == ")"
      return index if level.zero?
    end
    to - 1
  end

  def skip(place, to)
    place += 1 while place < to && @words[place].match?(/\A\s/)
    place
  end

  def operand(place, to)
    place = skip(place, to)
    return if place >= to

    word = @words[place]
    if word.match?(/\A(?:&|\*|-|~|!|\+\+|--)\z/)
      return if %w[& * -].include?(word) && place.positive? && false

      return operand(place + 1, to)
    end
    if word == "("
      last = pair(place, to)
      inner = @words[(place + 1)...last].join
      return operand(last + 1, to) || last + 1 if inner.match?(KIND)

      return postfix(last + 1, to)
    end
    return operand_sizeof(place, to) if word == "sizeof"
    return postfix(place + 1, to) if word.match?(WORD) || word.match?(/\A[\d"']/)

    nil
  end

  def operand_sizeof(place, to)
    after = skip(place + 1, to)
    @words[after] == "(" ? pair(after, to) + 1 : after + 1
  end

  def postfix(place, to)
    loop do
      after = skip(place, to)
      return place if after >= to

      case @words[after]
      when "(" then place = pair(after, to) + 1
      when "["
        level = 0
        after.upto(to - 1) do |index|
          level += 1 if @words[index] == "["
          level -= 1 if @words[index] == "]"
          break place = index + 1 if level.zero?
        end
      when "->", "." then place = skip(after + 1, to) + 1
      when "++", "--" then place = after + 1
      else return place
      end
    end
  end
end
