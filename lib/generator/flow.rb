module Flow
  BOUND = %i[IfStmt WhileStmt ForStmt DoStmt SwitchStmt CompoundStmt CaseStmt DefaultStmt].freeze

  module_function

  def branches?(node) = node.each.any? { |one| one.kind == :ConditionalOperator || (one.kind == :BinaryOperator && %w[&& ||].include?(one.name)) }

  def leads(node) = node.kind == :ConditionalOperator || (node.kind == :BinaryOperator && %w[&& ||].include?(node.name)) ? leads(node.kids[0]) : node

  def plain(steps) = steps.reject { |step| BOUND.include?(step.kind) || branches?(step) }

  def sure(steps, past = false)
    found = []
    steps.each do |step|
      case step.kind
      when :IfStmt, :WhileStmt, :SwitchStmt then found << leads(step.kids[0])
      when *BOUND then nil
      else found << step unless branches?(step)
      end
      break if leaves?(step, past)
    end
    found
  end

  def leaves?(step, past)
    out = step.each.find { |node| %i[ReturnStmt GotoStmt].include?(node.kind) } or return false
    return true unless step.kind == :IfStmt

    test = step.kids[0]
    return false if test.kind == :UnaryOperator && test.name == "!" && test.kids[0].kind == :DeclRefExpr

    !(past && out.kind == :ReturnStmt && empty?(out.kids[0]))
  end

  def empty?(node) = !node.nil? && ((node.called && node.given.empty?) || (node.bare.kind == :DeclRefExpr && %w[RUBY_Qnil RUBY_Qfalse].include?(node.bare.name)))

  def calls(nodes) = nodes.flat_map(&:calls)

  def aliases(body, own)
    [own, *body.each.filter_map { |node| node.kind == :VarDecl && node.init&.to?(own) ? node : node.assign? && node.kids[1].to?(own) ? node.kids[0].home : nil }].uniq
  end

  def bare?(node, held) = node.bare.then { |one| one.kind == :DeclRefExpr && held.any? { |decl| one.to?(decl) } }
end
