require_relative "tree"

class Settled
  Scene = Struct.new(:unit, :about)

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
    @known[[name, found]] = own.size == 1 && walk(Tree.inner(Tree.body(node)), [own.first["name"]], Scene.new(found, about(node, own.first["name"]))) == true
  end

  private

  def walk(steps, same, scene)
    steps.each do |step|
      step = Tree.bare(step) || step
      return false if step["kind"] != "IfStmt" && step["kind"] != "CompoundStmt" && changes?(step, same)

      case step["kind"]
      when "NullStmt", "CallExpr" then next
      when "DeclStmt" then Tree.inner(step).each { |one| same |= [one["name"]] if (from = Tree.inner(one).last) && left?(from, same, scene) }
      when "BinaryOperator"
        to, from = Tree.inner(step)
        name = Tree.bare(to).dig("referencedDecl", "name") if step["opcode"] == "=" && Tree.bare(to)["kind"] == "DeclRefExpr"
        return false unless name

        same = left?(from, same, scene) ? same | [name] : same - [name]
      when "CompoundStmt", "IfStmt"
        same = step["kind"] == "IfStmt" ? either(step, same, scene) : walk(Tree.inner(step), same, scene)
        return same unless same.is_a?(Array)
      when "ReturnStmt" then return Tree.inner(step).any? && left?(Tree.inner(step).first, same, scene)
      else return false
      end
    end
    same
  end

  def either(step, same, scene)
    test, *ways = Tree.inner(step)
    return false if changes?(test, same)

    ends = [ways[0], ways[1]].map { |one| one ? walk([one], same, scene) : same }
    return ends.include?(true) || ends.grep(Array).reduce(:|) || false if names(test).intersect?(scene.about)
    return false unless ends.all?

    ends.reject { |one| one == true }.reduce(:&) || true
  end

  def about(node, own)
    steps = Tree.all(Tree.body(node)).filter_map do |one|
      case one["kind"]
      when "VarDecl" then [one["name"], names(one)]
      when "BinaryOperator" then [names(Tree.inner(one).first).first, names(Tree.inner(one).last)] if one["opcode"] == "="
      end
    end
    known = [own]
    while (more = steps.select { |name, from| !known.include?(name) && from.intersect?(known) }.map(&:first)).any?
      known |= more
    end
    known
  end

  def names(node) = Tree.all(node).filter_map { |one| one.dig("referencedDecl", "name") }

  def changes?(node, same)
    parts = Tree.all(node)
    parts.any? do |one|
      reach = one["kind"] == "UnaryOperator" && %w[& ++ --].include?(one["opcode"]) || one["kind"] == "CompoundAssignOperator" || (one["kind"] == "BinaryOperator" && one["opcode"] == "=" && !one.equal?(node))
      reach && Tree.all(Tree.inner(one).first).any? { |part| same.include?(part.dig("referencedDecl", "name")) }
    end
  end

  def left?(node, same, scene)
    node = Tree.bare(node)
    return same.include?(node.dig("referencedDecl", "name")) if node["kind"] == "DeclRefExpr"

    node["kind"] == "CallExpr" && Tree.inner(node).size == 2 && left?(Tree.inner(node).last, same, scene) && settles?(Tree.bare(Tree.inner(node).first).dig("referencedDecl", "name"), scene.unit)
  end
end
