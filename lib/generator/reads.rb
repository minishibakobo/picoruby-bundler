require_relative "unit"

class Reads
  GIVEN = /"(\w+[?!=]?)"[\s)]*,\s*\(*\s*(\w+)[\s)]*,\s*\(*\s*0[\s)]*\)/
  HELD = /\bVALUE\s+(?<held>\w+)\s*=\s*(?<read>\((?:[\w\s&*().]|->)+\))\s*;/
  ROUND = /(?<round>\((?:[^()]|\g<round>)*\))/

  def self.read(piece, name)
    own = piece.text[/\A[^{(]*\(\s*VALUE\s+(\w+)\s*\)\s*\{/, 1] or return
    held = piece.text.match(HELD) or return
    text = held[:read]
    tag = text[/\(\s*struct\s+(\w+)\s*\*\s*\)\s*\(\s*#{own}\s*\)/, 1]
    return unless tag && text.scan(/\b#{own}\b/).one? && !text.match?(/\w\s*\(/) && piece.text.match?(/\breturn\s+#{held[:held]}\s*;\s*\}\s*\z/)

    [tag, text.split(/\(\s*#{own}\s*\)/).map { |part| spaced(part) }, name]
  end

  def self.spaced(text) = text.scan(Unit::TOKEN).reject { |word| word.match?(/\A\s/) }.map { |word| Regexp.escape(word) }.join("\\s*")

  def initialize(units, tags)
    functions = units.flat_map(&:functions)
    names = functions.flat_map { |piece| piece.text.include?("\"") ? piece.text.scan(GIVEN) : [] }.uniq.group_by(&:last).select { |_, list| list.one? }.transform_values { |list| list.first.first }
    @found = functions.uniq(&:name).filter_map { |piece| (name = names[piece.name]) && Reads.read(piece, name)&.push(piece.name) }.select { |tag, *| tags.include?(tag) }
    functions.each { |piece| turn(piece) }
  end

  attr_reader :found

  private

  def turn(piece)
    @found.each do |tag, (before, after), name, home|
      next unless piece.name != home && piece.text.include?(tag)

      piece.text = piece.text.gsub(/#{before}\s*#{ROUND}\s*#{after}(?!\s*=[^=])/) { |part| $`.match?(/(?<!&)&[\s(]*\z/) ? part : "root_ask(#{$~[:round]}, \"#{name}\", 0, 0)" }
    end
  end
end
