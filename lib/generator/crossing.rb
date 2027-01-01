require_relative "unit"

class Crossing
  SEAMS, NEAR = "crossing.h", "entrance.h"
  WORDS = %w[void char int long double unsigned const enum struct word size_t ptrdiff_t uintptr_t uint8_t uint32_t].freeze
  LIKE = { "VALUE" => "unsigned long", "ID" => "unsigned long", "size_t" => "unsigned long" }.freeze
  PLAIN = [*%w[void char int long unsigned const], *LIKE.keys].freeze

  attr_reader :near, :far

  def initialize(place, fixed, cruby, picoruby)
    @fixed = File.join(fixed, "")
    [SEAMS, NEAR].each { |name| File.write(File.join(place, name), "") }
    @near, @far = [["cruby.c", cruby], ["picoruby.c", picoruby]].map { |name, flags| Unit.preprocess(File.join(fixed, name), flags) { |origin| origin.start_with?(@fixed) } }
    words = WORDS + far.pieces.flat_map { |piece| piece.nodes.to_a }.select { |node| %i[RecordDecl EnumDecl].include?(node.kind) && node[:full] && node[:origin] == File.join(fixed, "seam.h") }.map(&:name)
    File.write(File.join(place, SEAMS), "#{[near, far].flat_map { |unit| told(unit, words) }.uniq.join("\n")}\n")
    File.write(File.join(place, NEAR), "#{told(near, PLAIN, LIKE).join("\n")}\n")
  end

  def here(unit) = unit.functions.select { |piece| piece.origin.to_s.start_with?(@fixed) }

  private

  def told(unit, words, like = {})
    here(unit).filter_map do |piece|
      types = [piece.result, *piece.parameters.map(&:type)]
      next if piece.static? || piece.name.start_with?("rb_", "ruby_") || types.any? { |type| (Tree::Type.words(type) - words).any? }

      result, *list = types.map { |type| type.gsub(/\w+/) { |word| like.fetch(word, word) } }
      list << "..." if piece.node[:variadic]
      marks = piece.node.kids.select { |kid| kid.kind.end_with?("Attr") && kid.from }.map { |kid| "__attribute__((#{piece.tree.of(kid)})) " }
      "#{marks.join}#{result} #{piece.name}(#{list.empty? ? "void" : list.join(", ")});"
    end
  end
end
