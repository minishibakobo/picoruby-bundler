require "open3"

class Unit
  Piece = Struct.new(:text, :kind, :name, :origin, :state, :source, :soft)
  Segment = Struct.new(:text, :plain, :level, :guard)
  TOKEN = /"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\n(?:\#[^\n]*)?|[A-Za-z_]\w*|\d[\w.]*|->|\+\+|--|[ \t]+|./m
  MARK = /\A\n\#\s*(\d+)\s+"([^"]*)"/
  PRAGMA = /\A\n\#\s*pragma/
  ASIDE = /\b(?:__attribute__|__asm__|asm|__declspec|_Alignas|alignas|__alignof__|_Alignof)\b/
  CONTROL = /\A(?:if|for|while|switch)\z/
  DECLARATION = /\A\s*(?:(?:static|const|volatile|struct|union|enum|unsigned|signed|extern|register|__typeof__|__extension__|_Bool|int|long|char|double|void)\b|(?!return\b|goto\b|else\b|case\b)[A-Za-z_]\w*\s*(?:\*[\s*]*|\s)(?:(?:const|volatile|restrict)\s+)*\w+\s*(?:[=;,\[]))/

  attr_reader :pieces
  attr_accessor :guided

  def self.preprocess(file, flags)
    text, error, status = Open3.capture3(*flags, "-E", file)
    abort("#{file} does not preprocess\n#{error}") unless status.success?
    new(text)
  end

  def self.parted(text)
    level = place = 0
    text.scan(TOKEN) do |word|
      return [without(text[0...place], %w[const]), text[(place + 1)..]] if word == "=" && level.zero?

      level += 1 if word.match?(/\A[(\[{]\z/)
      level -= 1 if word.match?(/\A[)\]}]\z/)
      place += word.bytesize
    end
    nil
  end

  def self.without(text, words) = text.scan(TOKEN).map { |word| words.include?(word) ? " " : word }.join

  def self.unadorned(text, names = nil)
    text.gsub(/#{ASIDE}\s*(?<round>\((?:[^()]|\g<round>)*\))/) { |part| names.nil? || names.any? { |name| part.include?(name) } ? " " : part }
  end

  def initialize(text)
    @pieces = split("\n#{text}")
  end

  def functions = pieces.select { |piece| piece.kind == :function }

  def text = pieces.each_with_index.map { |piece, index| "# 1 \"piece#{index}\"\n#{piece.text}\n" }.join

  def segment(piece)
    head, body = piece.text.match(/\A([^{]*)(\{.*)\z/m).captures
    piece.state = [Segment.new(head, head, 9), *segments(body).map { |text| Segment.new(text, text, 0) }]
    assemble(piece)
    piece.source = piece.text
  end

  def assemble(piece)
    piece.text = piece.state.map { |part| part.guard ? shielded(piece.name, part.text) : part.text }.join("\n")
  end

  def shielded(name, text)
    head = ""
    if text =~ /\A([^"]*;)\s*(absent\("\w+"\);)\z/ then head, text = $1, $2
    elsif text.match?(DECLARATION)
      whole = text
      head, text = Unit.parted(text)
      return whole if text.nil? || text.lstrip.start_with?("{") || head.match?(/\bstatic\b|[\[,]/)

      head = "#{head};"
      text = "#{head[/(\w+)\s*;\z/, 1]} = #{text}"
    end
    "#{head} { long guard[64]; if (!root_mark(root_guard(guard))) { #{text} } root_unguard(guard, \"#{name}\"); }"
  end

  def trim(flags)
    40.times do
      wrong = errors(flags)
      return self if wrong.empty?

      last = wrong.find { |place| place.last }&.first
      wrong = wrong.reject { |place| last && place.first > last }.map { |place| place[0, 3] }
      wrong.group_by(&:first).each do |index, places|
        piece = pieces.fetch(index)
        if piece.state.is_a?(Array) then places.each { |_, line, name| spread(piece, line, name) }
        else drop(piece)
        end
      end
    end
    abort("a part of the source of CRuby does not settle")
  end

  def whole
    functions.each { |piece| close(piece) if piece.state.is_a?(Array) && !yield(piece) && hopeless?(piece) }
  end

  def hopeless?(piece, wrong = /absent\("/, through = nil)
    blocks = []
    fresh = true
    before = ""
    piece.state.drop(1).each do |part|
      text = part.text.strip
      return true if blocks.size.positive? && blocks.all? && fresh && text.match?(wrong)
      return false if text.match?(/\A(?:return|goto)\b/)

      if text.end_with?("{") then blocks << (blocks.empty? || (through && before.match?(through)) || false)
      elsif text == "}" then blocks.pop
      end
      fresh = text.match?(/[;{}]\z/)
      before = text
    end
    false
  end

  def errors(flags)
    _, error, = Open3.capture3(*flags, "-Werror=implicit-function-declaration", "-Werror=int-conversion", "-Werror=incompatible-pointer-types", "-fno-diagnostics-show-caret", "-fsyntax-only", "-x", "c", "-", stdin_data: text)
    error.b.scan(/^piece(\d+):(\d+):(?:\d+:)? (?:fatal )?error:(?: \S*?(\w+)\S* undeclared| (expected) )?/).map { |index, line, name, broken| [index.to_i, line.to_i - 1, name, broken] }.uniq
  end

  def soften
    return if pieces.none?(&:soft)

    lost = functions.select { |piece| piece.text.include?("absent(\"") }.map(&:name)
    loop do
      wrong = /\b(?:#{lost.join("|")})\s*\(/
      more = functions.reject(&:soft).select { |piece| piece.state.is_a?(Array) && !lost.include?(piece.name) && piece.text.match?(wrong) && hopeless?(piece, wrong, /\A(?:for|if)\s*\(/) }.map(&:name)
      break if more.empty?

      lost |= more
    end
    wrong = /\b(?:#{lost.join("|")})\b/
    loop do
      changed = pieces.select(&:soft).sum do |piece|
        piece.state.each_index.count { |index| index.positive? && piece.state[index].level < 4 && piece.state[index].text.match?(wrong) && damage(piece, index) }
      end
      return if changed.zero?
    end
  end

  def spread(piece, line, name)
    return unless piece.state.is_a?(Array)
    return damage(piece, line) unless name

    piece.state.each_index { |index| damage(piece, index) if piece.state.is_a?(Array) && index >= line && piece.state[index].text.match?(/\b#{name}\b/) }
  end

  def drop(piece)
    piece.kind = :gone
    piece.text = ""
  end

  def close(piece)
    piece.text = "#{piece.text[/\A[^{]*/]}{ absent(\"#{piece.name}\"); }"
    piece.state = "absent"
  end

  def damage(piece, line)
    return unless piece.state.is_a?(Array)

    part = piece.state[line]
    return close(piece) if part.nil? || part.level > 3 || line.zero?

    if part.text != part.plain && part.level.zero?
      part.text = part.plain
      part.level = 1
    else
      part.level = [part.level, 1].max + 1
      part.text = (piece.soft ? softened(part.plain, part.level) : broken(piece.name, part.plain, part.level)) or return close(piece)
    end
    assemble(piece)
  end

  private

  def softened(text, level)
    case text.strip
    when /\A(if|while|switch)\s*\(/ then "#{$1} (0)"
    when /\Afor\s*\(/ then "for (; 0; )"
    when /;\z/m
      head, = Unit.parted(text) if level < 3 && text.match?(DECLARATION)
      head ? "#{head};" : ";"
    end
  end

  def broken(name, text, level)
    call = "absent(\"#{name}\")"
    case text.strip
    when /\A(if|while|switch)\s*\(/ then "#{$1} ((#{call}, 0))"
    when /\Afor\s*\(/ then "for (#{call}; 0; )"
    when /;\z/m
      return "#{call};" if level > 2 || !text.match?(DECLARATION)

      head, = Unit.parted(text)
      head ? "#{head}; #{call};" : ";"
    end
  end

  def segments(body)
    found, words = [], []
    level = 0
    control = value = false
    last = nil
    body.scan(TOKEN) do |word|
      words << (word.start_with?("\n") ? " " : word)
      next if word.match?(/\A\s/)

      if word == "{" && (value || (last == "=" && level.zero?))
        value = true
        level += 1
      elsif word.match?(/\A[(\[]\z/) then level += 1
      elsif word == "}" && value
        level -= 1
        value = false if level.zero?
      elsif word.match?(/\A[)\]]\z/)
        level -= 1
        if level.zero? && control
          found << words.join
          words, control = [], false
        end
      elsif level.zero?
        control = true if word.match?(CONTROL)
        if word.match?(/\A[;{}]\z/) || word.match?(/\A(?:else|do)\z/) || (word == ":" && words.join.match?(/\A\s*(?:case\b.*|default\s*|[A-Za-z_]\w*\s*):\z/m))
          found << words.join
          words = []
        end
      end
      last = word
    end
    found << words.join unless words.join.strip.empty?
    found
  end

  def split(text)
    found = []
    words, depth, origin, braced = [], 0, nil, false
    text.b.scan(TOKEN) do |word|
      if word.start_with?("\n")
        if (mark = MARK.match(word))
          origin = mark[2]
        elsif word.match?(PRAGMA)
          words.empty? ? found << Piece.new(word.delete_prefix("\n"), :pragma, nil, origin, nil) : words << "\n#{word.strip}\n"
        end
        words << " " unless words.empty?
        next
      end
      next if words.empty? && word.match?(/\A\s+\z/)

      words << word
      case word
      when "{", "(", "[" then depth += 1
      when "}", ")", "]" then depth -= 1
      end
      braced = true if word == "{" && depth == 1
      next unless depth.zero? && (word == ";" || (word == "}" && braced && body?(words)))

      found << describe(words.join, origin)
      words, braced = [], false
    end
    found
  end

  def body?(words)
    level = 0
    head = []
    words.each do |word|
      break if word == "{" && level.zero?

      level += 1 if word == "("
      level -= 1 if word == ")"
      head << word
    end
    plain = strip(head.join)
    plain.include?("(") && !plain.include?("=") && !plain.match?(/\A\s*(?:typedef|struct\s+\w+\s*\z|union\s+\w+\s*\z|enum\b[^(]*\z)/)
  end

  def strip(text)
    text = text.gsub(/"(?:\\.|[^"\\])*"/, "\"\"")
    Unit.unadorned(text)
  end

  def named(head) = head[/\A[^(]*\(\s*(?:(\w+)\s*\)\s*\(|\*[\s*]*(\w+)\s*\()/] ? $1 || $2 : head[/(\w+)\s*\)*\s*\(/, 1]

  def describe(text, origin)
    plain = strip(text)
    head = plain[/\A[^{=]*/]
    kind, name =
      if plain.match?(/\A(?:__extension__\s*)?typedef\b/) then [:type, plain[/(\w+)\s*(?:\[[^\]]*\]\s*)*;\z/, 1]]
      elsif text.end_with?("}") then [:function, named(head)]
      elsif plain.match?(/\A\s*(?:struct|union|enum)\s*\w*\s*(?<curl>\{(?:[^{}]|\g<curl>)*\})\s*;\z/) || plain.match?(/\A\s*(?:struct|union|enum)\s+\w+\s*;\z/) then [:tag, plain[/\A\s*\w+\s+(\w+)/, 1]]
      elsif head.include?("(") && !plain.include?("=") && !head.match?(/\(\s*\*/) then [:prototype, named(head)]
      else [:variable, head.sub(/(?:\[[^\]]*\]\s*)+;?\s*\z/, "")[/(\w+)\s*;?\s*\z/, 1]]
      end
    Piece.new(text, kind, name, origin, nil)
  end
end
