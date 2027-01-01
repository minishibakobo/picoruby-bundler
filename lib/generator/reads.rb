require_relative "unit"

class Reads
  Found = Struct.new(:tag, :shape, :name, :home)

  attr_reader :found

  def initialize(units, tags)
    functions = units.flat_map(&:functions)
    given = functions.flat_map { |piece| piece.body.calls.filter_map { |call| named(call.given) } }.uniq.group_by(&:last).select { |_, list| list.one? }.transform_values { |list| list.first.first }
    @found = functions.uniq(&:name).filter_map { |piece| given[piece.name] && read(piece, given[piece.name]) }.select { |one| tags.include?(one.tag) }
    functions.each { |piece| turn(piece) }
  end

  private

  def named(list)
    list.each_cons(3) { |name, body, count| return [name.bare.value[1..-2], body.bare.name] if name.bare.kind == :StringLiteral && body.bare.kind == :DeclRefExpr && body.bare[:of] == :FunctionDecl && count.bare.value == 0 }
    nil
  end

  def read(piece, name)
    own, *more = piece.parameters
    return unless own && more.empty? && own.type == "VALUE"

    held = piece.body.all(:VarDecl).find { |decl| decl.type == "VALUE" && decl.init && decl.init.kind == :MemberExpr } or return
    last = piece.body.kids.last
    return unless last.kind == :ReturnStmt && last.kids[0]&.to?(held) && held.init.each.one? { |node| node.to?(own) } && held.init.calls.empty?

    tag = tag(held.init, own)
    Found.new(tag, shape(held.init), name, piece.name) if tag
  end

  def tag(node, own) = node.all(:CStyleCastExpr).filter_map { |cast| Tree::Type.pointed(cast.type)&.delete_prefix("struct ") if cast.kids[0].to?(own) }.first

  def shape(node) = node.kind == :MemberExpr ? [node.name, *shape(node.kids[0])] : node.cast? ? [[node.type]] : [node.kind, node.name]

  def turn(piece)
    piece.body.trail do |node, above|
      next unless node.kind == :MemberExpr
      next if above.last&.address? || (above.last&.assign? && above.last.kids[0].equal?(node))

      one = @found.find { |found| piece.name != found.home && shape(node) == found.shape } or next
      inner = node
      inner = inner.kids[0] until inner.cast?
      piece.pen.put(node, "root_ask(", inner.kids[0], ", \"#{one.name}\", 0, 0)")
    end
  end
end
