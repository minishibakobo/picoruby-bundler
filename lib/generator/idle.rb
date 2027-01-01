require_relative "unit"

class Idle
  def initialize(units)
    @none = units.flat_map(&:functions).group_by(&:name).select { |_, list| list.all? { |piece| empty?(piece, {}) } }
    units.each { |unit| turn(unit) }
  end

  private

  def empty?(piece, idle) = piece.body.kids.all? { |node| node.kind == :NullStmt || idle[node] }

  def turn(unit)
    gone = {}.compare_by_identity
    calls = unit.functions.flat_map { |piece| Unit.segments(piece.body).filter_map { |role, nodes, _| [piece, nodes[0]] if role == :plain && nodes[0].called } }
    near = {}
    loop do
      size = gone.size
      unit.functions.each { |piece| near[piece.name] = true if piece.result.split.last == "void" && empty?(piece, gone) }
      calls.each { |_, call| gone[call] = true if (@none[call.called] && quiet?(call, false)) || (near[call.called] && quiet?(call, true)) }
      break if gone.size == size
    end
    calls.each { |piece, call| piece.pen.put(call, "") if gone[call] }
  end

  def quiet?(call, near)
    call.given.all? do |item|
      (near || !item.address?) && item.each.none? { |node| node.writes? || %i[InitListExpr StmtExpr].include?(node.kind) || (node.call? && node.given.any? { |given| given.kind != :IntegerLiteral }) }
    end
  end
end
