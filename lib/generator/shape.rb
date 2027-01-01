require_relative "unit"

class Shape
  def initialize(unit)
    @shapes = unit.functions.reject(&:shared?).to_h { |piece| [piece.name, [piece.parameters, piece.body.kids]] }
    @none = @shapes["empty"].last
  end

  def steps(body) = body.kids.reject { |node| node.kind == :NullStmt || @none.any? { |none| Shape.same?(none, node, [], {}) } }

  def find(name, node) = node.each { |one| (held = match(name, one)) && (return held) } && nil

  def match(name, node)
    given, (shape,) = @shapes.fetch(name)
    held = {}
    held if Shape.same?(shape, node, given, held)
  end

  def self.same?(shape, node, given, held)
    if shape.kind == :DeclRefExpr && given.any? { |item| shape.to?(item) }
      return false unless shape.name.start_with?("rest_") || node.kind == :DeclRefExpr

      held[shape.name.split("_", 2).last.to_sym] = node
      return true
    end
    shape.kind == node.kind && shape.name == node.name && shape.value == node.value && (!shape.cast? || shape.type == node.type) && shape.kids.size == node.kids.size && shape.kids.zip(node.kids).all? { |one, two| same?(one, two, given, held) }
  end
end
