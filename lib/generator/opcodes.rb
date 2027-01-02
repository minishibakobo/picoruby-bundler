require_relative "syntax"

class Opcodes
  SIGN = /SYM\w*?__(\w+)\z/
  TURNS = %w[ForStmt WhileStmt DoStmt SwitchStmt GotoStmt ReturnStmt ConditionalOperator].freeze

  def initialize(compilers, machine) = (@compilers, @machine = compilers, machine)

  def literals
    @literals ||= begin
      found = @compilers.flat_map { |functions| writing(functions) }.uniq
      found.empty? ? abort("the compiler of PicoRuby shows no literal that it makes with a call") : found
    end
  end

  def ends
    @ends ||= begin
      run = @machine.map { |function| flat(function.body) }.max_by { |list| list.count { |tree| label(tree)&.start_with?("OP_") } } || []
      found = run.each_index.filter_map { |index| label(run[index]) if label(run[index])&.start_with?("OP_") && ends?(run, index + 1) }.uniq
      found.empty? ? abort("the VM of PicoRuby shows no instruction that ends a program") : found
    end
  end

  private

  def writing(functions)
    writers = functions.flat_map(&:calls).select { |call| call.given.any? { |item| item.bare.name.to_s.start_with?("OP_") } }.filter_map(&:called).uniq
    while (more = functions.reject { |function| writers.include?(function.name) }.select { |function| function.calls.any? { |call| writers.include?(call.called) } }.map(&:name)).any?
      writers |= more
    end
    functions.flat_map do |function|
      function.all.select { |tree| tree.kind == "SwitchStmt" }.flat_map { |tree| cases(tree.parts.last) }.filter_map do |name, trees|
        next unless name.end_with?("_NODE") && trees.flat_map(&:all).any? { |tree| tree.name.to_s[SIGN, 1]&.match?(/\A[A-Z]/) }

        literal(name, trees, writers) unless trees.flat_map(&:calls).any? { |call| call.called == function.name }
      end
    end
  end

  def cases(tree)
    tree.parts.slice_before { |part| part.kind == "CaseStmt" }.flat_map do |first, *rest|
      names = []
      while first.kind == "CaseStmt"
        names << label(first)
        first = first.parts.last
      end
      names.compact.map { |name| [name, [first, *rest]] }
    end
  end

  def label(tree) = (tree.parts.first.bare.name if tree.kind == "CaseStmt")

  def literal(name, trees, writers)
    @places, @steps = {}, []
    trees.each { |tree| follow(tree, writers, []) }
    base = @steps.first&.last.to_a
    unread = @steps.find { |step| step.size == 2 || step.last.take(base.size) != base }
    home, sent = @steps.index { |step| step[2].to_s.match?(/\A[A-Z]/) }, @steps.rindex { |step| step[2].to_s.match?(/\A[a-z_]/) }
    abort("#{name}: no rule reads how the compiler of PicoRuby makes it#{": #{unread.first}" if unread}") if unread || home.nil? || sent.nil? || sent < home || sent != @steps.size - 1 || @steps[sent].last != base
    @steps.map { |op, at, word, around| [op, at, word, around != base] }
  end

  def follow(tree, writers, around)
    case tree.kind
    when "IfStmt"
      follow(tree.parts.first, writers, around)
      return @steps << ["else", around] if tree.parts.size > 2 && writes?(tree, writers)

      return tree.parts.drop(1).each { |part| follow(part, writers, [*around, tree.node["id"]]) }
    when "VarDecl" then sign(tree.name, tree)
    when "BinaryOperator" then sign(tree.parts.first.bare.name, tree.parts.last) if tree.node["opcode"] == "="
    when "CallExpr" then return step(tree, around) if writers.include?(tree.called)
    when *TURNS then return @steps << [tree.kind, around] if writes?(tree, writers)
    end
    tree.parts.each { |part| follow(part, writers, around) }
  end

  def writes?(tree, writers) = tree.calls.any? { |call| writers.include?(call.called) }

  def sign(place, tree) = @places[place] = tree.all.filter_map { |part| part.name.to_s[SIGN, 1] }.first

  def step(call, around)
    op = call.given.index { |item| item.bare.name.to_s.start_with?("OP_") } or return @steps << [call.called, around]
    words = call.given.drop(op + 1).map { |item| item.all.filter_map { |part| part.name.to_s[SIGN, 1] || @places[part.name] }.first }
    at = words.index(&:itself) || 0
    @steps << [call.given[op].bare.name, at, words[at], around]
  end

  def flat(tree)
    case tree.kind
    when "CompoundStmt" then tree.parts.flat_map { |part| flat(part) }
    when "CaseStmt", "LabelStmt" then [tree, *tree.parts.last(1).flat_map { |part| flat(part) }]
    when "ForStmt", "SwitchStmt" then [*tree.parts.last(1).flat_map { |part| flat(part) }, tree]
    else tree.all.any? { |part| label(part)&.start_with?("OP_") } ? tree.parts.flat_map { |part| flat(part) } : [tree]
    end
  end

  def ends?(run, from, seen = [])
    run.drop(from).each do |tree|
      case tree.kind
      when "CaseStmt", "ForStmt", "SwitchStmt", "IndirectGotoStmt" then return false
      when "ReturnStmt" then return true
      when "GotoStmt"
        to = run.index { |place| place.kind == "LabelStmt" && place.node["declId"] == tree.node["targetLabelDeclId"] }
        return !to.nil? && !seen.include?(to) && ends?(run, to + 1, [*seen, to])
      when "IfStmt"
        return true if tree.parts.first.all.any? { |part| part.name == "cibase" } && tree.all.any? { |part| part.kind == "ReturnStmt" }
        return false if tree.all.any? { |part| part.kind == "GotoStmt" }
      end
    end
    false
  end
end
