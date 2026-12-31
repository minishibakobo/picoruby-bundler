require_relative "scan_c"

class FixedScan < CScan
  def initialize(text, public:, **)
    super(text, **)
    @public = public
  end

  def findings = super + rubygems + hidden

  private

  def known?(name) = !@public.include?(name) && (super || @public.hidden?(name))

  def named(list)
    level = 0
    list.each_with_index.filter_map do |token, index|
      level += { "(" => 1, ")" => -1 }.fetch(token.text, 0) if token.kind == :glyph
      name = token.kind == :quoted ? token.text[1..-2] : token.text
      name if (token.kind == :quoted || (token.kind == :word && level.positive? && symbol?(list, index) && !variable_here?(name))) && (@cruby.name?(name) || known?(name))
    end.uniq
  end

  def owner(list) = list.select { |token| token.kind == :word && variable?(token.text) }.map(&:text)

  def variable_here?(name)
    @variables_here ||= @tokens.each_cons(2).filter_map { |token, following| token.text if token.kind == :word && %w[, ; = \[ )].include?(following.text) }.tally
    @variables_here.fetch(name, 0) > 1
  end

  def rubygems
    @tokens.select { |token| token.kind == :quoted && @cruby.rubygem?(token.text[1..-2]) }.map { |token| Finding.new(@file, token.line, "name of RubyGem", token.text) }
  end

  def hidden
    @tokens.select { |token| token.kind == :word && known?(token.text) }.uniq(&:text).map { |token| Finding.new(@file, token.line, "name that no public header has", token.text) }
  end
end
