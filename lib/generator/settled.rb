require_relative "tree"

class Settled
  def initialize(&find)
    @find = find
    @known = {}
  end

  def settles?(name, unit)
    found = @find.(name, unit) or return false
    return @known[[name, found]] if @known.key?([name, found])

    @known[[name, found]] = false
    node = Tree.of(found, [name])[name]
    own = Tree.parameters(node)
    @known[[name, found]] = own.size == 1 && walk(Tree.inner(Tree.body(node)), [own.first["name"]], found) == true
  end

  private

  def walk(steps, same, unit)
    steps.each do |step|
      step = Tree.bare(step) || step
      return false if step["kind"] != "IfStmt" && step["kind"] != "CompoundStmt" && changes?(step, same)

      case step["kind"]
      when "NullStmt", "CallExpr" then next
      when "DeclStmt" then Tree.inner(step).each { |one| same |= [one["name"]] if (from = Tree.inner(one).last) && left?(from, same, unit) }
      when "BinaryOperator"
        to, from = Tree.inner(step)
        name = Tree.bare(to).dig("referencedDecl", "name") if step["opcode"] == "=" && Tree.bare(to)["kind"] == "DeclRefExpr"
        return false unless name

        same = left?(from, same, unit) ? same | [name] : same - [name]
      when "CompoundStmt", "IfStmt"
        same = step["kind"] == "IfStmt" ? either(step, same, unit) : walk(Tree.inner(step), same, unit)
        return same unless same.is_a?(Array)
      when "ReturnStmt" then return Tree.inner(step).any? && left?(Tree.inner(step).first, same, unit)
      else return false
      end
    end
    same
  end

  def either(step, same, unit)
    test, *ways = Tree.inner(step)
    return false if changes?(test, same)

    asked = Tree.bare(test)
    return ways[1] ? walk([ways[1]], same, unit) : same if asked["opcode"] == "!" && asks?(Tree.bare(Tree.inner(asked).first), same, unit)

    taken, other = [ways[0], ways[1]].map { |one| one ? walk([one], same, unit) : same }
    return true if taken == true && asks?(asked, same, unit)
    return false unless taken && other
    return taken == true ? other : taken if [taken, other].include?(true)

    taken & other
  end

  def asks?(node, same, unit) = node["kind"] == "CallExpr" && Tree.inner(node).drop(1).any? { |one| left?(one, same, unit) }

  def changes?(node, same)
    parts = Tree.all(node)
    parts.any? do |one|
      reach = one["kind"] == "UnaryOperator" && %w[& ++ --].include?(one["opcode"]) || one["kind"] == "CompoundAssignOperator" || (one["kind"] == "BinaryOperator" && one["opcode"] == "=" && !one.equal?(node))
      reach && Tree.all(Tree.inner(one).first).any? { |part| same.include?(part.dig("referencedDecl", "name")) }
    end
  end

  def left?(node, same, unit)
    node = Tree.bare(node)
    return same.include?(node.dig("referencedDecl", "name")) if node["kind"] == "DeclRefExpr"

    node["kind"] == "CallExpr" && Tree.inner(node).size == 2 && left?(Tree.inner(node).last, same, unit) && settles?(Tree.bare(Tree.inner(node).first).dig("referencedDecl", "name"), unit)
  end
end
