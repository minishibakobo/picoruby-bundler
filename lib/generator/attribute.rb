require_relative "tree"

class Attribute
  def initialize(unit, names, keeps)
    @unit, @keeps = unit, keeps.to_h { |name| [name, true] }
    @names = unit.functions.filter_map { |piece| piece.name if names.include?(piece.name) && piece.source.to_s.scan(/\w+/).any? { |word| @keeps[word] } }.uniq
    @places = unit.pieces.filter_map { |piece| [piece.name, true] if piece.kind == :variable }.to_h
  end

  def reads = Tree.of(@unit, @names).transform_values { |node| read(node) }.reject { |_, list| list.empty? }

  private

  def read(node)
    given = Tree.parameters(node)
    own = given.size == 3 && given[0].dig("type", "qualType") == "int" ? given[2] : given[0]
    return [] unless own && Tree.type(own) == "VALUE"

    all(Tree.body(node)).filter_map { |one| one["kind"] == "CallExpr" && asked(one, own["name"]) }.uniq
  end

  def asked(call, own)
    name, whom, what, *more = Tree.inner(call).map { |one| Tree.bare(one)&.fetch("referencedDecl", nil) }
    return unless more.empty? && name && whom && what && @keeps[name["name"]] && whom["name"] == own && whom["kind"] == "ParmVarDecl"

    [name["name"], what["name"]] if what["kind"] == "EnumConstantDecl" || (what["kind"] == "VarDecl" && @places[what["name"]])
  end

  def all(node) = [node, *Tree.inner(node).flat_map { |one| all(one) }]
end
