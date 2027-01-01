require_relative "tree"

class Missed
  def initialize(unit, names)
    @unit, @names = unit, names
    @askers = unit.functions.filter_map { |piece| piece.name if piece.source.to_s.scan(/\w+/).intersect?(names) }.uniq
  end

  def names = Tree.of(@unit, @askers).values.flat_map { |node| missed(all(Tree.body(node))) }.uniq

  private

  def missed(nodes)
    held = nodes.filter_map { |node| given(node) }
    asked = nodes.select { |node| %w[IfStmt ConditionalOperator].include?(node["kind"]) }.flat_map { |node| tested(Tree.inner(node).first) }
    held.filter_map { |place, name| name if asked.include?(place) }
  end

  def given(node)
    if node["kind"] == "VarDecl" then place, from = node["name"], Tree.inner(node).last
    elsif node["kind"] == "BinaryOperator" && node["opcode"] == "=" then place, from = named(Tree.inner(node).first), Tree.inner(node).last
    end
    call = Tree.bare(from) if from
    name = named(Tree.inner(call).first) if call && call["kind"] == "CallExpr"
    [place, name] if place && @names.include?(name)
  end

  def tested(node)
    node = Tree.bare(node) or return []
    return tested(Tree.inner(node).first) if node["kind"] == "UnaryOperator" && node["opcode"] == "!"
    return Tree.inner(node).flat_map { |one| tested(one) } if node["kind"] == "BinaryOperator" && %w[&& ||].include?(node["opcode"])

    [named(node)].compact
  end

  def named(node) = Tree.bare(node)&.dig("referencedDecl", "name")

  def all(node) = [node, *Tree.inner(node).flat_map { |one| all(one) }]
end
