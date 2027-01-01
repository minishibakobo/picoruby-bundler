require_relative "unit"

class Summary
  Road = Struct.new(:known, :steps, :told, :ended)
  State = Struct.new(:room, :known, :steps)
  Step = Struct.new(:kind, :node, :to, :other)

  MOST = 256
  WIDE = 2**64
  SIZES = { "char" => 1, "signed char" => 1, "unsigned char" => 1, "_Bool" => 1, "short" => 2, "unsigned short" => 2, "int" => 4, "unsigned int" => 4, "float" => 4, "long" => 8, "unsigned long" => 8, "long long" => 8, "unsigned long long" => 8, "double" => 8 }.freeze
  TURNED = { "==" => "!=", "!=" => "==", "<" => ">=", ">=" => "<", ">" => "<=", "<=" => ">" }.freeze
  SWAPPED = { "==" => "==", "!=" => "!=", "<" => ">", ">" => "<", "<=" => ">=", ">=" => "<=" }.freeze

  attr_reader :name, :kinds

  def initialize(piece, types, final)
    @piece, @types, @final = piece, types, final
    @name = piece.name
    @places = piece.parameters.each_with_index.to_h { |item, index| [item, index] }.compare_by_identity
    @kinds = piece.parameters.map { |item| item.type.sub("(*)", "(*#{item.name})") }
  end

  def result = @piece.result

  def roads
    @roads ||= begin
      @found, @passed = [], 0
      @steps = []
      @labels = {}
      lay(@piece.body, nil, nil)
      walk
      @found
    end
  end

  def whole? = (roads; @found.size < MOST && @passed <= MOST * 64 && !@unread)

  private

  def add(kind, node = nil, to = nil, other = nil) = (@steps << Step.new(kind, node, to, other); @steps.size - 1)

  def lay(node, leave, again)
    kids = node.kids
    case node.kind
    when :None, :NullStmt then nil
    when :CompoundStmt then kids.each { |kid| lay(kid, leave, again) }
    when :DeclStmt then kids.each { |kid| add(:hold, kid) if kid.kind == :VarDecl }
    when :ReturnStmt then add(:back, kids[0])
    when :BreakStmt then leave << add(:jump)
    when :ContinueStmt then again << add(:jump)
    when :GotoStmt then add(:jump, nil, [:label, node[:to]])
    when :LabelStmt
      @labels[node[:to]] = @steps.size
      lay(kids[0], leave, again)
    when :IfStmt
      test = add(:test, kids[0])
      @steps[test].to = @steps.size
      lay(kids[1], leave, again)
      past = add(:jump) if node[:hasElse]
      @steps[test].other = @steps.size
      lay(kids[2], leave, again) if past
      @steps[past].to = @steps.size if past
    when :WhileStmt then loops(nil, kids[0], nil, kids[1])
    when :ForStmt then loops(kids[0], kids[2], kids[3], kids[4])
    when :DoStmt
      start = @steps.size
      out, on = [], []
      lay(kids[0], out, on)
      on.each { |at| @steps[at].to = @steps.size }
      add(:test, kids[1], start, @steps.size + 1)
      out.each { |at| @steps[at].to = @steps.size }
    when :SwitchStmt
      at = add(:choose, kids[0], [])
      held, @cases = @cases, []
      out = []
      lay(kids[1], out, again)
      @steps[at].to, @cases = @cases, held
      @steps[at].other = @steps.size
      out.each { |place| @steps[place].to = @steps.size }
    when :CaseStmt
      return @unread = true if kids.size > 2

      @cases << [kids[0], @steps.size]
      lay(kids[1], leave, again)
    when :DefaultStmt
      @cases << [nil, @steps.size]
      lay(kids[0], leave, again)
    when :AttributedStmt then lay(kids.last, leave, again)
    when :GCCAsmStmt then @unread = true unless kids.empty? || @piece.tree.of(node).include?("(\"\"")
    when :IndirectGotoStmt then @unread = true
    else add(:do, node)
    end
  end

  def loops(first, test, turn, body)
    if first && first.kind != :None then first.kind == :DeclStmt ? lay(first, nil, nil) : add(:do, first) end
    start = @steps.size
    at = add(:test, test) if test.kind != :None
    @steps[at].to = @steps.size if at
    out, on = [], []
    lay(body, out, on)
    on.each { |place| @steps[place].to = @steps.size }
    add(:do, turn) if turn && turn.kind != :None
    add(:jump, nil, start)
    @steps[at].other = @steps.size if at
    out.each { |place| @steps[place].to = @steps.size }
  end

  def walk
    left = [[0, State.new(@places.to_h { |item, index| [item, [:given, index]] }.compare_by_identity, [], []), {}]]
    while (at, state, seen = left.pop)
      return if @found.size >= MOST || (@passed += 1) > MOST * 64

      step = @steps[at]
      if step.nil?
        @found << Road.new(state.known, state.steps, nil, true)
        next
      end
      next if seen.fetch(at, 0) > 1

      seen = seen.merge(at => seen.fetch(at, 0) + 1)
      ways =
        case step.kind
        when :jump then [[step.to.is_a?(Array) ? @labels.fetch(step.to[1]) : step.to, state]]
        when :do then eval(step.node, state).map { |_, after| [at + 1, after] }
        when :hold then hold(step.node, state).map { |after| [at + 1, after] }
        when :test then test(step.node, state).map { |yes, after| [yes ? step.to : step.other, after] }
        when :choose then choose(step, state)
        when :back
          (step.node ? eval(step.node, state) : [[nil, state]]).each { |told, after| done?(after) || @found << Road.new(after.known, after.steps, told, true) }
          []
        end
      left.concat(ways.reject { |_, after| done?(after) }.reverse.map { |to, after| [to, after, seen] })
    end
  end

  def done?(state)
    last = state.steps.last
    return false unless last && last[0] == :call && last[2].is_a?(String) && (@final[last[2]] || last[2] == "__builtin_unreachable")

    @found << Road.new(state.known, state.steps, nil, false) if last[2] != "__builtin_unreachable"
    true
  end

  def choose(step, state)
    eval(step.node, state).flat_map do |told, after|
      marks = step.to.filter_map { |node, to| [constant(node), to] if node }
      next (@unread = true; []) if marks.any? { |mark, _| mark.nil? }

      other = step.to.find { |node, _| node.nil? }&.last || step.other
      if told.is_a?(Integer) then [[marks.assoc(told)&.last || other, after]]
      else
        [*marks.filter_map { |mark, to| (held = know(after, [:op, "==", told, mark], true)) && [to, held] }, [other, marks.reduce(after) { |held, (mark, _)| held && know(held, [:op, "==", told, mark], false) }]].select(&:last)
      end
    end
  end

  def constant(node) = node.value.is_a?(Integer) ? node.value : eval(node, State.new({}.compare_by_identity, [], [])).then { |list| list[0][0] if list.size == 1 && list[0][0].is_a?(Integer) }

  def hold(decl, state)
    return [state] if decl[:store] == :extern
    return [with(state, decl, [:name, decl.name])] if decl[:store] == :static
    return [with(state, decl, [:unknown, decl.name])] unless decl.init
    return fill(decl, decl.init, [state]) if decl.init.kind == :InitListExpr

    eval(decl.init, state).map { |told, after| with(after, decl, told) }
  end

  def fill(decl, list, states)
    fields = @types.records[@types.tag(decl.type)]&.kids.to_a.select { |kid| kid.kind == :FieldDecl }.map(&:name) unless decl.type.end_with?("]")
    list.kids.each_with_index do |kid, index|
      states = states.flat_map { |state| kid.kind == :InitListExpr || kid.kind == :ImplicitValueInitExpr ? [[[:unknown], state]] : eval(kid, state) }.map do |told, after|
        path = fields ? fields[index] : "[#{index}]"
        put(after, [decl, path], told)
      end
    end
    states
  end

  def with(state, key, told)
    room = state.room.dup
    room[key] = told
    State.new(room, state.known, state.steps)
  end

  def note(state, step) = State.new(state.room, state.known, [*state.steps, step])

  def know(state, told, yes)
    return (told != 0) == yes ? state : nil if told.is_a?(Integer)

    told, yes = [:op, TURNED[told[1]], told[2], told[3]], true if !yes && told[0] == :op && TURNED[told[1]] && told[3].is_a?(Integer) && !%w[== !=].include?(told[1])
    state.known.each do |other, held|
      return held == yes ? state : nil if other == told
      return held == yes ? nil : state if other[0] == :op && told[0] == :op && other[2] == told[2] && other[3] == told[3] && TURNED[other[1]] == told[1]
      return nil if held && yes && other[1] == "==" && told[1] == "==" && other[2] == told[2] && other[3].is_a?(Integer) && told[3].is_a?(Integer)
    end
    State.new(state.room, [*state.known, [told, yes]], state.steps)
  end

  def truth(told)
    return told if told.is_a?(Integer) || (told.is_a?(Array) && told[0] == :op && TURNED[told[1]])

    [:op, "!=", told, 0]
  end

  def test(node, state)
    node = expected(node)
    case
    when node.kind == :BinaryOperator && node.name == "&&"
      test(node.kids[0], state).flat_map { |yes, after| yes ? test(node.kids[1], after) : [[false, after]] }
    when node.kind == :BinaryOperator && node.name == "||"
      test(node.kids[0], state).flat_map { |yes, after| yes ? [[true, after]] : test(node.kids[1], after) }
    when node.kind == :UnaryOperator && node.name == "!"
      test(node.kids[0], state).map { |yes, after| [!yes, after] }
    else
      eval(node, state).flat_map { |told, after| [true, false].filter_map { |yes| (held = know(after, truth(told), yes)) && [yes, held] } }
    end
  end

  def expected(node) = node.called == "__builtin_expect" ? expected(node.given[0]) : node

  def many(nodes, state) = nodes.reduce([[[], state]]) { |ways, node| ways.flat_map { |list, held| eval(node, held).map { |told, after| [[*list, told], after] } } }

  def eval(node, state)
    return [[[:unknown], state]] if (@passed += 1) > MOST * 64
    return [[node.value, state]] if node.value.is_a?(Integer)

    return [[@types.constant(node.name) || (@unread = true; [:unknown]), state]] if node.kind == :DeclRefExpr && node[:of] == :EnumConstantDecl

    kids = node.kids
    case node.kind
    when :StringLiteral then [[[:text, node.value], state]]
    when :DeclRefExpr, :MemberExpr, :ArraySubscriptExpr then place(node, state).map { |at, after| [load(at, after, node), after] }
    when :CStyleCastExpr then eval(kids[0], state).map { |told, after| [node.type == "_Bool" ? truth(told) : wrapped(told, node.type), after] }
    when :CallExpr then call(node, state)
    when :ConditionalOperator then test(kids[0], state).flat_map { |yes, after| eval(kids[yes ? 1 : 2], after) }
    when :ChooseExpr then (told = constant(kids[0])) ? eval(kids[told.zero? ? 2 : 1], state) : ((@unread = true); [[[:unknown], state]])
    when :CompoundAssignOperator
      many([kids[0], kids[1]], state).flat_map { |(one, two), after| store(kids[0], after, folded(node.name.delete_suffix("="), one, scaled(node.type, two), node.type)) }
    when :UnaryOperator then unary(node, state)
    when :BinaryOperator then binary(node, state)
    when :UnaryExprOrTypeTraitExpr then [[(node.name == "sizeof" && size(node[:asked] || kids[0]&.type.to_s)) || [:unknown, node.type], state]]
    when :StmtExpr then inner(node, state)
    when :CompoundLiteralExpr then [[[:unknown, :literal, node.from], state]]
    when :ImplicitValueInitExpr then [[0, state]]
    else
      @unread = true unless %i[OffsetOfExpr FloatingLiteral InitListExpr VAArgExpr PredefinedExpr].include?(node.kind)
      [[[:unknown, node.kind, node.from], state]]
    end
  end

  def inner(node, state)
    steps = node.kids[0].kids
    steps.each_with_index.reduce([[nil, state]]) do |ways, (step, index)|
      ways.flat_map do |_, held|
        case step.kind
        when :NullStmt then [[nil, held]]
        when :DeclStmt then step.kids.select { |kid| kid.kind == :VarDecl }.reduce([held]) { |list, kid| list.flat_map { |one| hold(kid, one) } }.map { |after| [nil, after] }
        when :IfStmt, :WhileStmt, :ForStmt, :DoStmt, :SwitchStmt, :CompoundStmt, :ReturnStmt, :GotoStmt, :GCCAsmStmt, :LabelStmt, :AttributedStmt
          @unread = true
          [[[:unknown], held]]
        else eval(step, held)
        end
      end
    end
  end

  def unary(node, state)
    kid = node.kids[0]
    case node.name
    when "!" then test(kid, state).then { |ways| ways.size == 2 && ways[0][1].steps == ways[1][1].steps ? eval(kid, state).map { |told, after| [folded("==", truth(told), 0, "int"), after] } : ways.map { |yes, after| [yes ? 0 : 1, after] } }
    when "&" then place(kid, state).map { |at, after| [address(at, after), after] }
    when "*" then place(node, state).map { |at, after| [load(at, after, node), after] }
    when "++", "--"
      eval(kid, state).flat_map do |told, held|
        made = folded(node.name[0], told, scaled(kid.type, 1), kid.type)
        store(kid, held, made).map { |_, after| [node[:after] ? told : made, after] }
      end
    when "__extension__" then eval(kid, state)
    else eval(kid, state).map { |told, after| [told.is_a?(Integer) ? wrapped({ "-" => -told, "~" => ~told, "+" => told }[node.name], node.type) : [:op, node.name, told], after] }
    end
  end

  def binary(node, state)
    one, two = node.kids
    case node.name
    when "=" then eval(two, state).flat_map { |told, after| store(one, after, told) }
    when "," then eval(one, state).flat_map { |_, after| eval(two, after) }
    when "&&", "||" then test(node, state).map { |yes, after| [yes ? 1 : 0, after] }
    else
      many([one, two], state).map do |(left, right), after|
        left = scaled(two.type, left) if node.name == "+" && two.type.end_with?("*")
        right = scaled(one.type, right) if %w[+ -].include?(node.name) && one.type.end_with?("*", "]") && !two.type.end_with?("*")
        [folded(node.name, left, right, node.type), after]
      end
    end
  end

  def scaled(type, told)
    return told unless type.end_with?("*", "]")

    size = size(element(type)) or return [:unknown, :size]
    told.is_a?(Integer) ? told * size : folded("*", told, size, "long")
  end

  def element(type) = type.end_with?("]") ? type[0...type.rindex("[")].strip : type.delete_suffix("*").strip

  def size(type)
    return 8 if type.end_with?("*") || type.include?("(*")
    return (count = type[(type.rindex("[") + 1)..-2].to_i).positive? && (one = size(element(type))) ? one * count : nil if type.end_with?("]")

    bare = Tree::Type.bare(type)
    return 4 if bare.start_with?("enum ")

    SIZES[bare] || (@types.names[bare] && @types.names[bare] != bare ? size(@types.names[bare]) : nil)
  end

  def wrapped(told, type)
    return told unless told.is_a?(Integer)

    bare = Tree::Type.bare(type)
    bare = @types.names[bare] while @types.names[bare] && @types.names[bare] != bare
    { "unsigned long" => told % WIDE, "unsigned long long" => told % WIDE, "unsigned int" => told % 2**32, "unsigned char" => told % 256 }.fetch(bare, told)
  end

  def folded(name, one, two, type)
    if one.is_a?(Integer) && two.is_a?(Integer)
      return [:unknown, :fold] if %w[/ %].include?(name) && two.zero?

      told = { "/" => -> { (one.abs / two.abs) * ((one ^ two).negative? ? -1 : 1) }, "%" => -> { one.remainder(two) }, "!=" => -> { one != two } }.fetch(name) { -> { one.public_send(name, two) } }.call
      return { true => 1, false => 0 }.fetch(told) { wrapped(told, type) }
    end
    if SWAPPED[name]
      one, two, name = two, one, SWAPPED[name] if one.is_a?(Integer)
      if two == 0 && one.is_a?(Array) && one[0] == :op && TURNED[one[1]]
        return one if name == "!="
        return [:op, TURNED[one[1]], one[2], one[3]] if name == "=="
      end
    elsif two == 0 && %w[+ - | ^ << >>].include?(name) then return one
    elsif one == 0 && name == "+" then return two
    end
    [:op, name, one, two]
  end

  def call(node, state)
    name = node.called
    return eval(node.given[0], state) if name == "__builtin_expect"
    return eval(node.given[0], state).map { |told, _| [told.is_a?(Integer) ? 1 : 0, state] } if name == "__builtin_constant_p"

    heads = name && node.kids[0].home.nil? ? [[name, state]] : eval(node.kids[0].then { |kid| kid.kind == :UnaryOperator && kid.name == "*" ? kid.kids[0] : kid }, state)
    heads.flat_map do |head, held|
      many(node.given, held).map do |list, after|
        made = [:call, after.steps.size, head, *list]
        after = note(after, made)
        node.given.each_with_index do |item, index|
          key = item.bare.address? && item.bare.kids[0].then { |kid| kid.home if kid.kind == :DeclRefExpr } or next
          after = with(after, key, [:out, made[1], index, after.room[key]])
        end
        [made, after]
      end
    end
  end

  def place(node, state)
    kids = node.kids
    case node.kind
    when :DeclRefExpr then [[node.home ? [:room, node.home] : [:far, node.name], state]]
    when :MemberExpr
      return eval(kids[0], state).map { |told, after| [deeper(told, node.name), after] } if node[:arrow]

      place(kids[0], state).map { |at, after| [within(at, node.name), after] }
    when :ArraySubscriptExpr
      base, index = kids
      return place(base, state).flat_map { |at, held| eval(index, held).map { |told, after| [within(at, told.is_a?(Integer) ? "[#{told}]" : "[]"), after] } } if base.type.end_with?("]") && %i[DeclRefExpr MemberExpr].include?(base.kind)

      many([base, index], state).map { |(told, count), after| [loaded(folded("+", told, scaled(base.type, count), base.type)), after] }
    when :UnaryOperator
      return eval(kids[0], state).map { |told, after| [told.is_a?(Array) && told[0] == :at && told[3] ? told[3] : loaded(told), after] } if node.name == "*"

      eval(node, state).map { |told, after| [loaded(told), after] }
    when :CStyleCastExpr then place(kids[0], state)
    else eval(node, state).map { |told, after| [[:value, told], after] }
    end
  end

  def deeper(told, name)
    return within(told[3], name) if told.is_a?(Array) && told[0] == :at && told[3]
    return [:field, told[1][1], "#{told[1][2]}.#{name}"] if told.is_a?(Array) && told[0] == :place && told[1][0] == :field

    [:field, told, name]
  end

  def within(at, name)
    case at[0]
    when :room then [:inside, at[1], name]
    when :inside then [:inside, at[1], [at[2], name].join(name.start_with?("[") ? "" : ".")]
    when :field then [:field, at[1], [at[2], name].join(name.start_with?("[") ? "" : ".")]
    when :load then [:field, at[1], name]
    else [:field, at, name]
    end
  end

  def loaded(told)
    return [:load, told[2], told[3]] if told.is_a?(Array) && told[0] == :op && told[1] == "+" && told[3].is_a?(Integer)

    [:load, told, 0]
  end

  def load(at, state, node)
    case at[0]
    when :room then state.room.fetch(at[1]) { [:unknown, at[1].name] }.then { |told| at[1].type.end_with?("]") ? [:at, at[1].name, nil, at] : told }
    when :inside then node.type.end_with?("]") ? [:at, name_of(at), nil, at] : state.room[at[1]].then { |told| state.room.each { |key, held| return held if key.is_a?(Array) && key[0].equal?(at[1]) && key[1] == at[2] } && (told.is_a?(Array) && told[0] == :out ? told : [:unknown, name_of(at)]) }
    when :far then node.type.end_with?("]") || Tree::Type.opening(node.type) < node.type.size && !node.type.include?("(*") ? [:at, at[1], [:name, at[1]], at] : far(at, state)
    when :value then at[1]
    else far(at, state)
    end
  end

  def name_of(at) = at[0] == :inside ? "#{at[1].name}#{"." unless at[2].start_with?("[")}#{at[2]}" : at[1].name

  def far(at, state)
    state.room.each { |key, told| return told if key == at }
    at[0] == :far ? [:name, at[1]] : at
  end

  def address(at, state)
    case at[0]
    when :room then [:at, at[1].name, state.room[at[1]], at]
    when :inside then [:at, name_of(at), nil, at]
    when :far then [:at, at[1], [:name, at[1]], at]
    when :load then at[2].is_a?(Integer) ? folded("+", at[1], at[2], "char *") : [:place, at]
    when :value then [:unknown, :address]
    else [:place, at]
    end
  end

  def put(state, key, told)
    decl, path = key
    state = note(state, [:put, [:local, name_of([:inside, decl, path])], told])
    room = state.room.reject { |other, _| other.is_a?(Array) && other[0].equal?(decl) && other[1] == path }.compare_by_identity
    room[key] = told
    State.new(room, state.known, state.steps)
  end

  def store(node, state, told)
    place(node, state).map do |at, after|
      after =
        case at[0]
        when :room then with(after, at[1], told)
        when :inside then put(after, [at[1], at[2]], told)
        else
          room = after.room.reject { |key, _| key == at }.compare_by_identity
          room[at] = told
          State.new(room, after.known, [*after.steps, [:put, at[0] == :far ? [:name, at[1]] : at, told]])
        end
      [told, after]
    end
  end
end

class Summaries
  def initialize(units, types, final)
    @types, @final = types, final
    @places = units.map { |unit| unit.functions.to_h { |piece| [piece.name, piece] } }
    @made = {}
    @first = {}
    @places.each_with_index { |list, place| list.each_key { |name| @first[name] ||= place } }
  end

  def of(place, name)
    place = @first[name] unless place && @places[place].key?(name)
    place && (@made[@places[place][name]] ||= Summary.new(@places[place][name], @types, @final))
  end

  def each = @places.each_with_index { |list, place| list.each_key { |name| yield(of(place, name)) } }

  def place(name) = @first[name]
end
