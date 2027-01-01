require_relative "flow"

class Reach
  attr_writer :begins

  def self.news?(name) = name && (at = name.downcase.index("new")) && name.downcase.index("obj", at)

  def self.makes(body)
    body.all(:CStyleCastExpr).each do |cast|
      tag = Tree::Type.pointed(cast.type)&.delete_prefix("struct ")
      return tag if tag&.start_with?("R") && cast.type.start_with?("struct ") && cast.calls.any? { |call| news?(call.called) }
    end
    nil
  end

  def place(homes, ups) = (@homes, @ups = homes, ups)

  def initialize(functions, types, final, methods, contents, asked, keeps, given, lost, facts)
    @types, @keeps = types, keeps
    @near, @far = {}, {}
    functions.each do |place, piece|
      @near[[place, piece.name]] = piece
      @far[piece.name] ||= [place, piece.name] unless piece.static?
    end
    @tests = functions.filter_map { |_, piece| piece.name if piece.parameters.any? { |item| item.type == "enum ruby_value_type" } && piece.result.split.last != "void" }.uniq
    @shown = functions.flat_map { |_, piece| shown(piece.body) }.to_h { |name| [name, true] }
    @final = final.to_h { |name| [name, true] }
    @methods, @given, @lost, @facts = methods, given, lost, facts
    @begins, @homes, @ups, @up = [], {}, {}, {}
    @opens, @fails, @strands, @stuck = {}, {}, {}, {}
    widen(functions)
    @contents = (contents - asked.filter_map { |name| made(name) }).to_h { |name| [name, true] }
  end

  def stuck?(key)
    return @stuck[key] if @stuck.key?(key)

    @stuck[key] = false
    steps = Flow.calls(Flow.plain(steps(key))).map(&:called)
    return false if steps.any? { |name| ends?(key, name) }

    @stuck[key] = steps.any? { |name| @lost[name] && !near?(key, name) || (other = find(key, name)) && other != key && !settled?(name) && (@lost[other] || stuck?(other)) }
  end

  def runs?(key, tag, words, known = {})
    return false if known[key]

    known[key] = true
    own = held(key, tag)
    return true if own && body(key).all(:MemberExpr).any? { |node| node[:arrow] && words.include?(node.name) }

    Flow.calls(Flow.plain(steps(key))).any? do |call|
      (other = find(key, call.called)) && call.given.any? { |item| (own && item.to?(own)) || (item.called && @near.key?(near = find(key, item.called)) && @types.pointed(@near[near].result.split.reject { |word| %w[static inline].include?(word) }.join(" ")) == tag) } && runs?(other, tag, words, known)
    end
  end

  def held(key, tag) = @near[key].parameters.find { |item| @types.pointed(item.type) == tag }

  def owned(words, &opener)
    @opener = opener
    names = words.to_h { |word| ["rb_c#{word}".downcase, true] }
    @owned = @near.filter_map do |(_, name), piece|
      step = piece.body.kids[0]
      name if piece.parameters.empty? && piece.body.kids.size == 1 && step.kind == :ReturnStmt && step.kids[0]&.called && step.kids[0].given[0]&.bare.then { |item| item&.kind == :DeclRefExpr && names[item.name.downcase] }
    end.uniq
  end

  def lost?(key) = @lost[key]

  def leans(key, kinds) = (@near.key?(key) ? names(key) : []).each_index.reject { |place| place == self_of(key) }.flat_map { |place| leaned(key, place, kinds, {}) }.uniq

  def leaned(key, place, kinds, known)
    return [] if known[[key, place]]

    known[[key, place]] = true
    return [] unless @near.key?(key) && (own = names(key)[place])

    held = Flow.aliases(body(key), own)
    Flow.calls(Flow.sure(steps(key))).flat_map do |call|
      list = call.given
      next [] unless list.any? { |item| Flow.bare?(item, held) }

      list.filter_map { |item| kinds[item.kids[0].name] if item.address? && item.kids[0].kind == :DeclRefExpr } +
        list.each_index.select { |index| Flow.bare?(list[index], held) }.flat_map { |index| (other = find(key, call.called)) && other != key ? leaned(other, index, kinds, known) : [] }
    end
  end

  def vain?(key)
    @vain ||= {}
    return @vain[key] if @vain.key?(key)

    @vain[key] = false
    @vain[key] = Flow.calls(Flow.sure(steps(key), true)).map(&:called).any? { |name| @lost[name] && !near?(key, name) || (other = find(key, name)) && other != key && (@lost[other] || !settled?(name) && (fails?(other) || vain?(other))) }
  end

  def never?(key) = @near.key?(key) && fails?(key)

  def works?(key) = !@near.key?(key) || !(kind(key).then { |kind| kind && kind != :opens } || stuck?(key))

  def shut = @near.keys.select { |key| @methods[key.last] }.filter_map { |key| (kind = kind(key)) && [key, kind] }.to_h

  private

  def shown(body)
    body.each.filter_map do |node|
      name, given = node.kind == :VarDecl ? [node.name, node.init] : node.assign? && node.kids[0].kind == :DeclRefExpr ? [node.kids[0].name, node.kids[1]] : next
      name if given&.each&.any? { |one| one.kind == :StringLiteral && one.value.start_with?("\"@") }
    end
  end

  def kind(key)
    return :fails if fails?(key)
    return :strands if strands?(key, self_of(key), {})

    :opens if opens?(key, self_of(key))
  end

  def settled?(name) = @methods[name] || @facts[name]

  def widen(functions)
    asks = functions.select { |_, piece| piece.parameters.size == 1 && %w[bool _Bool int].include?(piece.result.split.last) }.uniq { |_, piece| piece.name }.map { |place, piece| [place, piece.name] }
    loop do
      more = asks.select { |key| !@tests.include?(key.last) && body(key).all(:ReturnStmt).any? { |step| step.each.none? { |node| node.kind == :BinaryOperator && node.name == "&&" } && step.calls.any? { |call| @tests.include?(call.called) && call.given.any? { |item| Flow.bare?(item, names(key).first(1)) } } } }
      break if more.empty?

      @tests |= more.map(&:last)
    end
  end

  def self_of(key) = { -1 => 2 }.fetch(@methods[key.last], 0)

  def steps(key) = body(key).kids

  def entered(key)
    own = names(key)
    at = steps(key).index { |step| step.kind == :WhileStmt && step.kids[1].kind == :CompoundStmt && within?(step.kids[0], own) } or return steps(key)
    [*steps(key)[0...at], *steps(key)[at].kids[1].kids, *steps(key)[(at + 1)..]]
  end

  def within?(node, own) = node.called && node.given.size == 1 && (Flow.bare?(node.given[0], own) || within?(node.given[0], own))

  def names(key) = @near[key].parameters

  def body(key) = @near[key].body

  def find(key, name)
    return if @given[name]

    near = [key.first, name]
    @near.key?(near) ? near : @far[name]
  end

  def near?(key, name) = @near.key?([key.first, name])

  def opens?(key, place, homes = @homes[key.last])
    mark = [key, place, homes]
    return @opens[mark] if @opens.key?(mark)

    @opens[mark] = false
    own = names(key)[place] or return false
    held = Flow.aliases(body(key), own)
    calls = body(key).calls
    tests = ->(call) { @tests.include?(call.called) && call.given.any? { |item| Flow.bare?(item, held) } }
    first = calls.none? { |call| ends?(key, call.called) } && calls.any?(&tests)
    calls = Flow.calls(Flow.sure(entered(key))).take_while { |call| !tests.(call) } if first

    @opens[mark] = !first && (casts?(key, held) || hides?(key, held)) || calls.any? do |call|
      name, list = call.called, call.given
      list.each_index.any? { |index| Flow.bare?(list[index], held) && !ends?(key, name) && (other = find(key, name)) && other != key && (!settled?(name) || strange?(name, homes)) && opens?(other, index, homes) } ||
        (list.any? { |item| Flow.bare?(item, held) } && list.any? { |item| (word = function(item)) && (other = find(key, word)) && other != key && !settled?(word) && opens?(other, 0, homes) })
    end
  end

  def casts?(key, held)
    uses = ->(node) { node.each.any? { |one| held.any? { |decl| one.to?(decl) } } }
    body(key).each.any? do |node|
      if node.cast? then content?(Tree::Type.pointed(node.type)) && uses[node.kids[0]]
      elsif node.kind == :BinaryOperator && node.name == "+" then content?(node.kids[1][:asked]) && uses[node.kids[0]]
      end
    end
  end

  def content?(type) = type && @contents[Tree::Type.bare(type).delete_prefix("struct ")]

  def function(node) = node.bare.then { |one| one.name if one.kind == :DeclRefExpr && one[:of] == :FunctionDecl }

  def strange?(name, homes) = homes && !@facts[name] && @homes[name]&.all? { |home| @ups[home] && homes.all? { |own| @ups[own] && !up(own).include?(home) } }

  def up(home) = @up[home] ||= [home].tap { |list| list << @ups[list.last] while @ups[list.last] && !list.include?(@ups[list.last]) }

  def hides?(key, held) = hidden(key, held).any? { |name, _| set[name] && !born[name] }

  def born
    @born ||= @near.keys.select { |key| @begins.include?(key.last) }.flat_map do |key|
      held = Flow.aliases(body(key), names(key)[self_of(key)])
      Flow.calls(steps(key).reject { |step| [*Flow::BOUND, :ReturnStmt].include?(step.kind) }).filter_map { |call| call.given[1].name if @keeps.include?(call.called) && call.given.size > 2 && Flow.bare?(call.given[0], held) && call.given[1].kind == :DeclRefExpr }
    end.to_h { |name| [name, true] }
  end

  def hidden(key, held)
    body(key).calls.filter_map do |call|
      first, name = call.given
      next unless @keeps.include?(call.called) && first && Flow.bare?(first, held) && name&.kind == :DeclRefExpr && name.home.nil?

      [name.name, call.given.size > 2] if name.name.start_with?("id") && !@shown[name.name]
    end
  end

  def set
    @set ||= begin
      found = {}
      seen = {}
      left = @near.keys.select { |key| @methods[key.last] }.map { |key| [key, self_of(key)] }
      while (mark = left.pop)
        next if seen[mark]

        seen[mark] = true
        key, place = mark
        own = names(key)[place] or next
        held = Flow.aliases(body(key), own)
        hidden(key, held).each { |name, sets| found[name] = true if sets }
        body(key).calls.each do |call|
          call.given.each_index { |index| Flow.bare?(call.given[index], held) && !ends?(key, call.called) && (other = find(key, call.called)) && !settled?(call.called) and left << [other, index] }
        end
      end
      found
    end
  end

  def made(name)
    seen = [@far[name]].compact
    seen.each do |key|
      kind = Reach.makes(body(key)) and return kind
      body(key).calls.each { |call| (other = find(key, call.called)) && !seen.include?(other) and seen << other }
    end
    nil
  end

  def ends?(key, name) = @final[name]

  def fails?(key)
    return @fails[key] if @fails.key?(key)

    @fails[key] = false
    calls = Flow.calls(Flow.sure(entered(key)))
    @fails[key] = calls.map(&:called).any? { |name| @lost[name] && !near?(key, name) || (other = find(key, name)) && other != key && (@lost[other] || !settled?(name) && fails?(other)) }
    @fails[key] ||= calls.any? { |call| (other = find(key, call.called)) && call.given.each_index.any? { |index| owned?(key, call.given[index]) && @opener.call(other, index) } }
  end

  def owned?(key, item)
    return true if item.called && item.given.empty? && @owned.include?(item.called)
    return false unless item.kind == :DeclRefExpr && item.home && !names(key).include?(item.home)

    given = [item.home.init, *body(key).each.filter_map { |node| node.kids[1] if node.assign? && node.kids[0].to?(item.home) }].compact
    given.any? && given.all? { |node| (made = node.calls.map(&:called)).any? && made.all? { |name| @owned.include?(name) } }
  end

  def strands?(key, place, bound)
    mark = [key, place, bound]
    return @strands[mark] if @strands.key?(mark)

    @strands[mark] = false
    own = names(key)[place] or return false
    held = Flow.aliases(body(key), own)
    calls = Flow.calls(Flow.plain(steps(key)))
    return false if calls.any? { |call| ends?(key, call.called) }

    @strands[mark] = calls.any? do |call|
      name, list = bound.fetch(call.called, call.called), call.given
      next true if @lost[name] && !near?(key, name)
      next unless (other = find(key, name)) && other != key && !settled?(name)
      next true if @lost[other] || fails?(other)
      next if list.none? { |item| Flow.bare?(item, held) }

      given = names(other).map(&:name).zip(list).filter_map { |inner, item| [inner, function(item)] if item && function(item) && find(key, function(item)) }.to_h
      outer?(other) || list.each_index.any? { |index| Flow.bare?(list[index], held) && strands?(other, index, given) }
    end
  end

  def outer?(key)
    last = steps(key).last
    names(key).one? && last&.kind == :ReturnStmt && last.each.any? { |node| node.kind == :BinaryOperator && node.name == ">>" && node.kids[0].each.any? { |one| one.kind == :MemberExpr && one.name == "flags" } }
  end
end
