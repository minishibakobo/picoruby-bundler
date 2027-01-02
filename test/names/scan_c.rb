require "strscan"
require_relative "finding"

class CScan
  Token = Data.define(:kind, :text, :line)
  Call = Data.define(:callee, :tokens, :line, :depth, :body)
  RESERVED = /\A(?:if|for|while|switch|return)\z/

  def initialize(text, file:, line:, cruby:, picoruby:, system: [])
    @text, @file, @line, @cruby, @picoruby, @system = text, file, line, cruby, picoruby, system
    @findings = []
  end

  def findings
    read_macros
    @tokens = tokens
    @held = held
    @calls = calls
    @own = @calls.select(&:body).map(&:callee)
    @macros = macros
    @calls.each { |call| expanded(call) }
    @calls.each { |call| call.body && call.depth.zero? ? definition(call) : use(call) }
    initializers
    declared
    @findings
  end

  private

  def known?(name) = !@system.include?(name) && (@cruby.function?(name) || @picoruby.functions.include?(name))

  def add(line, rule, detail) = @findings << Finding.new(@file, line, rule, detail)

  def read_macros
    @text.each_line.with_index(@line) do |line, number|
      name = line[/\A\s*#\s*(?:define|undef)\s+(\w+)/, 1]
      add(number, "C function defined", name) if name && known?(name)
    end
  end

  def macros
    @text.gsub(/\\\n/, " ").scan(/^\s*#\s*define\s+(\w+)\(([^)]*)\)(.*)/).to_h { |name, parameters, body| [name, [parameters.split(",").map(&:strip), body]] }
  end

  def expanded(call)
    parameters, body = @macros[call.callee]
    return unless body

    arguments = call.tokens.slice_when { |token, _| token.text == "," }.map { |part| part.reject { |token| token.text == "," }.map(&:text) }
    parameters.zip(arguments).each do |parameter, argument|
      next unless argument&.one?

      word = argument.first
      pasted = body.scan(/(\w*)\s*##\s*#{Regexp.escape(parameter)}\b(?:\s*##\s*(\w*))?|\b#{Regexp.escape(parameter)}\s*##\s*(\w+)/).map { |before, after, behind| "#{before}#{word}#{after}#{behind}" }
      pasted.select { |name| known?(name) }.each { |name| add(call.line, "C function defined", name) }
      named = body.match?(/(?<!#)#\s*#{Regexp.escape(parameter)}\b|\w*(?:SYM|intern)\w*\(\s*#{Regexp.escape(parameter)}\s*\)/) && body.scan(/(\w+)\s*\(/).flatten.any? { |callee| definer?(callee) }
      add(call.line, "name defined from C", "#{call.callee} #{word}") if named && @cruby.name?(word.delete("\""))
    end
  end

  def tokens
    scanner = StringScanner.new(@text.gsub(/\\\n/, " \n"))
    line = @line
    list = []
    until scanner.eos?
      text = scanner.scan(%r{\s+|//[^\n]*|/\*.*?\*/|^#(?:[^\n]*)}m)
      unless text
        kind, pattern = { quoted: /"(?:\\.|[^"\\])*"/m, letter: /'(?:\\.|[^'\\])*'/, word: /[A-Za-z_]\w*/, figure: /\d[\w.]*/, glyph: /./m }.find { |_, candidate| scanner.check(candidate) }
        text = scanner.scan(pattern)
        list << Token.new(kind, text, line)
      end
      line += text.count("\n")
    end
    list
  end

  def calls
    depth = 0
    @tokens.each_with_index.filter_map do |token, index|
      depth += { "{" => 1, "}" => -1 }.fetch(token.text, 0) if token.kind == :glyph
      next unless token.kind == :word && @tokens[index + 1]&.text == "(" && !token.text.match?(RESERVED)

      last = close(index + 1)
      Call.new(token.text, @tokens[(index + 2)...last], token.line, depth, @tokens[last + 1]&.text == "{")
    end
  end

  def close(index)
    level = 0
    index.upto(@tokens.size - 1) do |position|
      level += { "(" => 1, ")" => -1 }.fetch(@tokens[position].text, 0) if @tokens[position].kind == :glyph
      return position if level.zero?
    end
    @tokens.size
  end

  def definition(call)
    add(call.line, "C function defined", call.callee) if known?(call.callee)
  end

  def declared
    depth = 0
    @tokens.each_cons(2) do |token, following|
      depth += { "{" => 1, "}" => -1, "(" => 1, ")" => -1 }.fetch(token.text, 0) if token.kind == :glyph
      add(token.line, "C function defined", token.text) if token.kind == :word && depth.zero? && following.text != "(" && known?(token.text)
      token.text.scan(/\w+/).select { |word| word.include?("_") && known?(word) }.each { |word| add(token.line, "name of C function", word) } if token.kind == :quoted
    end
  end

  def use(call)
    names = named(call.tokens)
    names = owner(call.tokens) if names.empty? && defines?(call)
    return if names.empty?

    if defines?(call)
      add(call.line, "name defined from C", "#{call.callee} #{names.join(" ")}")
    elsif call.callee.match?(/cmp/i) && names.any? { |name| @cruby.strong?(name) }
      add(call.line, "name compared", names.join(" "))
    elsif call.depth.zero? && names.any? { |name| known?(name) }
      add(call.line, "table of names", names.join(" "))
    end
  end

  def held
    @tokens.each_with_index.filter_map do |token, index|
      next unless token.kind == :word && @tokens[index + 1]&.text == "="

      value = @tokens.drop(index + 2).take(12).take_while { |part| part.text != ";" && (part.kind != :quoted || module?(part)) }
      token.text if value.any? { |part| variable?(part.text) || module?(part) }
    end
  end

  def module?(part) = @cruby.module?(part.text.delete_prefix("\"").delete_suffix("\""))

  def variable?(text) = @cruby.variables.include?(text) || (text.end_with?("_class") && @cruby.module?(text.delete_suffix("_class").capitalize))

  def owner(list)
    before = list.take_while { |token| token.kind != :quoted && !token.text.match?(/SYM|intern/) }
    before.select { |token| token.kind == :word }.map(&:text).select { |text| variable?(text) || @held.include?(text) }
  end

  def named(list)
    direct = list.select { |token| token.kind == :quoted }.map { |token| token.text[1..-2] }
    level = 0
    words = list.each_with_index.filter_map do |token, index|
      level += { "(" => 1, ")" => -1 }.fetch(token.text, 0) if token.kind == :glyph
      token.text if token.kind == :word && list[index + 1]&.text != "(" && (known?(token.text) || (level.positive? && symbol?(list, index)))
    end
    (direct + words).select { |name| @cruby.name?(name) || known?(name) }.uniq
  end

  def symbol?(list, index)
    index > 1 && list[index - 1].text == "(" && list[index + 1]&.text == ")" && list[index - 2].text.match?(/SYM|intern/)
  end

  def defines?(call) = definer?(call.callee) || call.tokens.select { |token| token.kind == :word }.map(&:text).intersect?(@own)

  def definer?(callee) = callee.match?(/(?:\A|_)(?:un)?def(?:ine)?(?:_|\z)/i) || @cruby.effects.any? { |name| name.split("_", 2).last == callee.split("_", 2).last }

  def initializers
    @tokens.each_with_index do |token, index|
      next unless token.text == "=" && @tokens[index + 1]&.text == "{"

      level = 0
      inside = @tokens.drop(index + 1).take_while do |part|
        level += { "{" => 1, "}" => -1 }.fetch(part.text, 0) if part.kind == :glyph
        level.positive?
      end
      strings = inside.select { |part| part.kind == :quoted }.map { |part| part.text[1..-2] }.select { |text| @cruby.name?(text) }
      words = inside.select { |part| part.kind == :word }.map(&:text).select { |text| known?(text) }
      names = (strings + words).uniq
      add(token.line, "table of names", names.join(" ")) if @cruby.table?(names, (strings | words).size)
    end
  end
end
