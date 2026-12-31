require_relative "unit"

class Idle
  ROUND = /(?<round>\((?:[^()]|\g<round>)*\))/

  attr_reader :found

  def initialize(units)
    functions = units.flat_map(&:functions)
    names = functions.select { |piece| piece.text.include?("{") }.group_by(&:name).select { |_, list| list.all? { |piece| piece.text.match?(/\)\s*\{[\s;]*\}\s*\z/) } }.keys
    @call = /(?<=[;{}])(?<gap>\s*)\b(?<name>#{names.map { |name| Regexp.escape(name) }.join("|")})\s*#{ROUND}\s*;/
    @found = []
    functions.each { |piece| turn(piece) } unless names.empty?
  end

  private

  def turn(piece)
    piece.text = piece.text.gsub(@call) do |part|
      kept = $~
      next part unless reads?(kept[:round][1..-2])

      @found << [piece.name, kept[:name]]
      "#{kept[:gap]};"
    end
  end

  def reads?(text)
    !text.match?(/\+\+|--|[^=!<>]=[^=]|\{|(?:\A|[(,])\s*&/) && text.scan(/\w\s*#{ROUND}/).all? { |round, *| round.match?(/\A\([\s\d]*\)\z/) }
  end
end
