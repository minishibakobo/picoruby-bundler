class Frameless
  def initialize(tags, types) = (@tags, @types = tags, types)

  def fold(piece)
    vars = piece.body.all(:DeclStmt).flat_map { |step| step.kids.select { |decl| decl.kind == :VarDecl && @tags.include?(@types.pointed(decl.type)) }.map { |decl| [step, decl] } }
    vars.each { |step, decl| without(piece, step, decl) }
  end

  private

  def without(piece, step, decl)
    return if step.kids.size > 1

    puts = [[step, ";"]]
    gone = [step]
    piece.body.each do |node|
      if node.assign? && node.kids[0].to?(decl) && Unit.segments(piece.body).any? { |role, nodes, _| role == :plain && nodes[0].equal?(node) }
        puts << [node, ""]
        gone << node
      elsif node.kind == :IfStmt && (way = way(node.kids[0], decl))
        kept, left = way == :yes ? [node.kids[2], node.kids[1]] : [node.kids[1], node.kids[2]]
        return if left&.each&.any? { |inner| inner.kind == :ReturnStmt }

        puts << (kept ? [node, kept] : [node, ";"])
        gone << node.kids[0] << left
      end
    end
    inside = gone.compact.flat_map { |node| node.each.to_a }.to_h { |node| [node, true] }.compare_by_identity
    return if piece.body.each.any? { |node| node.to?(decl) && !inside.key?(node) }

    puts.each { |node, part| piece.pen.put(node, part) }
  end

  def way(test, decl)
    first = test.terms("&&")
    return :yes if first[0].to?(decl) && test.each.none? { |node| node.kind == :BinaryOperator && node.name == "||" }

    first = test.terms("||")
    :no if first[0].kind == :UnaryOperator && first[0].name == "!" && first[0].kids[0].to?(decl) && test.each.none? { |node| node.kind == :BinaryOperator && node.name == "&&" }
  end
end
