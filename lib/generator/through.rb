require_relative "tree"

class Through
  Way = Struct.new(:method, :target, :kinds, :result)

  def initialize(unit, names)
    @unit = unit
    @names = unit.functions.filter_map { |piece| piece.name if names.include?(piece.name) }.uniq
  end

  def ways = Tree.of(@unit, @names).filter_map { |_, node| way(node) }

  private

  def way(node)
    @own = Tree.parameters(node).map { |one| one["name"] }
    @held = @own.to_h { |name| [name, name] }
    *before, last = Tree.inner(Tree.body(node)).flat_map { |one| one["kind"] == "DeclStmt" ? Tree.inner(one) : [one] }
    return unless last && last["kind"] == "ReturnStmt"

    given = Tree.bare(Tree.inner(last).first) or return
    call = given if handed?(given)
    call ||= Tree.bare(before.pop) if before.any? && constant?(given) && Tree.type(Tree.bare(before.last) || {}) == "void"
    return unless call && handed?(call) && before.all? { |one| moves?(one) }

    target, *list = Tree.inner(call)
    return unless list.map { |one| held(one) } == @own && Tree.bare(list.first)["kind"] == "DeclRefExpr"

    kinds, result = list.map { |one| Tree.type(one) }, Tree.type(call)
    Way.new(node["name"], called(target), kinds, result) if (kinds - %w[VALUE ID]).empty? && kinds.first == "VALUE" && %w[VALUE void].include?(result)
  end

  def called(node) = Tree.bare(node).dig("referencedDecl", "name")

  def handed?(node) = node && node["kind"] == "CallExpr" && Tree.inner(node).size > 1 && called(Tree.inner(node).first)

  def constant?(node) = node && Tree.inner(node).all? { |one| constant?(one) } && !%w[CallExpr DeclRefExpr].include?(node["kind"]) || (node && node.dig("referencedDecl", "kind") == "EnumConstantDecl")

  def moves?(node)
    case node["kind"]
    when "VarDecl"
      from = Tree.inner(node).last
      @held[node["name"]] = from && held(from)
      from.nil? || !@held[node["name"]].nil?
    when "BinaryOperator"
      to, from = Tree.inner(node)
      name = node["opcode"] == "=" && named(to).find { |word| @held.key?(word) }
      name && held(from) && @held[name] = held(from)
    when "ParenExpr" then moves?(Tree.bare(node))
    end
  end

  def named(node) = [node.dig("referencedDecl", "name"), *Tree.inner(node).flat_map { |one| named(one) }].compact

  def held(node)
    node = Tree.bare(node)
    return @held[node.dig("referencedDecl", "name")] if node["kind"] == "DeclRefExpr"

    held(Tree.inner(node).last) if node["kind"] == "CallExpr" && Tree.inner(node).size == 2 && called(Tree.inner(node).first)
  end
end
