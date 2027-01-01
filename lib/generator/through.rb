require_relative "tree"

class Through
  Way = Struct.new(:method, :target, :kinds, :result, :turns)

  def self.settles?(name, &unit)
    found = unit.(name) or return false
    node = Tree.of(found, [name])[name]
    own = Tree.parameters(node)
    return false unless own.size == 1

    first, *rest = Tree.inner(Tree.body(node)).drop_while { |one| one["kind"] == "DeclStmt" && Tree.inner(one).all? { |word| Tree.inner(word).empty? } }
    return false unless first
    return true if first["kind"] == "IfStmt" && returned(Tree.inner(first)[1]) == own.first["name"]
    return false unless first["kind"] == "ReturnStmt" && rest.empty?

    made = Tree.bare(Tree.inner(first).first)
    made, inner = [Tree.bare(Tree.inner(made).last), made] while made && made["kind"] == "CallExpr" && Tree.inner(made).size == 2
    return false unless inner && made&.dig("referencedDecl", "name") == own.first["name"]

    settles?(Tree.bare(Tree.inner(inner).first).dig("referencedDecl", "name"), &unit)
  end

  def self.returned(node)
    node = Tree.inner(node).first while node && node["kind"] == "CompoundStmt" && Tree.inner(node).size == 1
    Tree.bare(Tree.inner(node).first)&.dig("referencedDecl", "name") if node && node["kind"] == "ReturnStmt" && Tree.inner(node).any?
  end
  private_class_method :returned

  def initialize(unit, names)
    @unit = unit
    @names = unit.functions.filter_map { |piece| piece.name if names.include?(piece.name) }.uniq
  end

  def ways = Tree.of(@unit, @names).filter_map { |_, node| way(node) }

  private

  def way(node)
    @own = Tree.parameters(node).map { |one| one["name"] }
    @held = @own.to_h { |name| [name, name] }
    @turns = []
    *before, last = Tree.inner(Tree.body(node)).flat_map { |one| one["kind"] == "DeclStmt" ? Tree.inner(one) : [one] }
    return unless last && last["kind"] == "ReturnStmt"

    given = Tree.bare(Tree.inner(last).first) or return
    call = given if handed?(given)
    call ||= Tree.bare(before.pop) if before.any? && constant?(given) && Tree.type(Tree.bare(before.last) || {}) == "void"
    return unless call && handed?(call) && before.all? { |one| moves?(one) }

    target, *list = Tree.inner(call)
    return unless list.map { |one| held(one) } == @own && Tree.bare(list.first)["kind"] == "DeclRefExpr"

    kinds, result = list.map { |one| Tree.type(one) }, Tree.type(call)
    Way.new(node["name"], called(target), kinds, result, @turns.uniq) if (kinds - %w[VALUE ID]).empty? && kinds.first == "VALUE" && %w[VALUE void].include?(result)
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
      name = node["opcode"] == "=" && place(to)
      name && held(from) && @held[name] = held(from)
    when "ParenExpr" then moves?(Tree.bare(node))
    end
  end

  def place(node)
    node = Tree.bare(node)
    name = node["kind"] == "DeclRefExpr" ? node.dig("referencedDecl", "name") : node["opcode"] == "*" && guarded(node)
    name if @held.key?(name)
  end

  def guarded(node)
    parts = all(node)
    return if parts.any? { |one| %w[MemberExpr ArraySubscriptExpr CallExpr].include?(one["kind"]) }

    taken = parts.select { |one| one["kind"] == "UnaryOperator" && one["opcode"] == "&" }.map { |one| Tree.bare(Tree.inner(one).first)&.dig("referencedDecl", "name") }
    used = parts.filter_map { |one| one.dig("referencedDecl", "name") }.select { |word| @held.key?(word) }
    used.first if used.size == 1 && used == taken
  end

  def all(node) = [node, *Tree.inner(node).flat_map { |one| all(one) }]

  def held(node)
    node = Tree.bare(node)
    return @held[node.dig("referencedDecl", "name")] if node["kind"] == "DeclRefExpr"

    return unless node["kind"] == "CallExpr" && Tree.inner(node).size == 2 && (name = called(Tree.inner(node).first))

    from = Tree.inner(node).last
    @turns << name if Tree.type(node) == Tree.type(from)
    held(from) if Tree.type(node) == Tree.type(from) || Tree.type(node) == "ID"
  end
end
