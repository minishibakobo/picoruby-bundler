require_relative "answer"

class Titles
  TITLE = /"(<[^"]+>)"/

  attr_reader :list

  def initialize(units, &seen)
    @functions = units.flat_map(&:functions).uniq { |piece| [piece.name, piece.text] }
    top, name, place = @functions.lazy.select { |piece| piece.text.match?(TITLE) }.filter_map { |piece| titled(piece).first if loads?(Answer.plain(piece.text), &seen) }.first
    maker = @functions.find { |piece| piece.name == name }
    own = maker && Answer.parameters(maker.text)[place]&.first
    inner, at = own && Answer.calls(body(maker)).filter_map { |other, words| (index = words.map(&:strip).index(own)) && [other, index] }.first
    others = inner ? @functions.flat_map { |piece| piece.text.include?(inner) ? titled(piece).select { |_, other, index| other == inner && index == at }.map(&:first) : [] }.uniq - [top] : []
    abort("the source of CRuby does not show how it calls a file that it runs and a file that it loads") unless others.one?
    @list = [others.first, top]
  end

  private

  def body(piece) = piece.text[/\{.*/m].to_s

  def titled(piece) = Answer.calls(body(piece)).flat_map { |name, words| words.each_with_index.filter_map { |word, index| [word[TITLE, 1], name, index] if word.match?(TITLE) } }

  def loads?(text, &seen) = (found = seen.call("part_loaded", text)) && text.match?(/\bif \( ! #{found[:held]} \) \{.*\b\w+ \( #{found[:held]}\b[^;]*\) ; \}\z/)
end
