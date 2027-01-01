require_relative "flow"
require_relative "shape"
require_relative "telling"
require_relative "walking"

class Answer
  Fact = Struct.new(:name, :source, :text, :methods, :whole, :made, :rule, :more)

  attr_reader :facts, :standers, :types
  attr_writer :homes

  def self.label(name) = "root_of_#{name}"

  def self.defined(call)
    call.given.each_cons(3) { |name, body, count| return [name.each.find { |one| one.kind == :StringLiteral }&.value&.[](1..-2), body.bare.name, number(count)] if body.bare.kind == :DeclRefExpr && body.bare[:of] == :FunctionDecl && number(count) }
    nil
  end

  def self.number(node) = node.value.is_a?(Integer) ? node.value : node.kind == :UnaryOperator && node.name == "-" && node.kids[0].value ? -node.kids[0].value : nil

  def initialize(units, owners, makers, opened, contents, shape, given, methods, instants, summaries, signs, yields, kinds)
    @summaries, @signs, @yields, @shape, @kinds = summaries, signs, yields, shape, kinds
    @instants = instants
    @direct = methods.select(&:direct)
    @contents, @opened = [contents, opened].map { |list| list.to_h { |name| [name, true] } }
    @functions = {}
    units.each { |unit| unit.functions.each { |piece| @functions[[piece.origin.to_s, piece.name]] ||= piece if piece.source } }
    @units = units
    @near = @functions.values.group_by(&:name)
    @steps, @sure = {}.compare_by_identity, {}.compare_by_identity
    @owners, @makers, @given = owners, makers, given
    @facts = {}
    @standing, @standers = {}, []
    @methods = owners.keys.sort.flat_map { |name| @near.fetch(name, []) }
    regions
    tellings
    makings
    fresh
    flagged
    typings
    standings
    forwards
    asks
    ranges
    frameds
    reaches
  end

  def allocating
    @allocating ||= @methods.select do |piece|
      own = piece.parameters.first
      @owners[piece.name] == 0 && own && piece.body.calls.any? { |call| (target = callee(piece, call.called)) && makes?(target) && call.given.last&.to?(own) }
    end.map(&:name).uniq
  end

  def checks
    told = @functions.each_value.filter_map { |piece| (call = only(piece)) && call.given.size > 1 && [piece, [call.called, call.given.drop(1).map { |item| Answer.plain(piece, item) }]] }
    ends = told.filter_map { |piece, key| [key, piece.name] if @given[piece.name] && piece.parameters.empty? }.to_h
    told.filter_map { |piece, key| [piece.name, ends[key]] if ends[key] && piece.parameters.size == 1 }.to_h
  end

  def self.plain(piece, node) = piece.tree.of(node).delete(" \t")

  def inner
    makers = @facts.each_value.select(&:made).map(&:name)
    @functions.values.filter_map do |piece|
      name = piece.body.each.filter_map do |node|
        if node.called && (found = node.given[0]) && makers.include?(found.called) && @shape.match("hidden", node) then next found.called end

        steps = node.kids.each_cons(2).find { |set, hide| set.kind != :DeclStmt && set.assign? && makers.include?(set.kids[1].called) && hide.called && hide.given.size == 1 && @shape.match("hidden", hide) && Answer.plain(piece, hide.given[0]) == Answer.plain(piece, set.kids[0]) }
        steps && steps[0].kids[1].called
      end.first
      [piece.name, name] if name
    end.to_h
  end

  def standing?(piece) = @standing[[piece.origin.to_s, piece.name]]

  def reads?(piece)
    own, = self_of(piece)
    return false unless @owners[piece.name] && own

    @marked.include?(piece.name) || sure(piece).any? { |node| node.each.any? { |one| (held = @shape.match("put", one)) && held[:self].to?(own) } } || unwraps?(piece, piece.parameters.index(own)) || instilled?(piece)
  end

  def runner?(piece, members)
    @runner ||= {}.compare_by_identity
    return @runner[piece] if @runner.key?(piece)

    @runner[piece] = false
    nodes = sure(piece)
    @runner[piece] = nodes.any? { |node| node.all(:MemberExpr).any? { |one| one[:arrow] && members.include?(one.name) } } || Flow.calls(nodes).any? { |call| !@given[call.called] && !@facts[call.called] && (other = callee(piece, call.called)) && runner?(other, members) }
  end

  def waits?(piece) = !@given[piece.name] && straight(piece.body).any? { |call| (other = callee(piece, call.called)) && halts?(other) }

  def halts?(piece)
    @halts ||= {}.compare_by_identity
    return @halts[piece] if @halts.key?(piece)

    @halts[piece] = false
    @halts[piece] = piece.body.all(:WhileStmt).any? { |step| turns?(piece, step.kids[0]) } || Flow.calls(sure(piece)).any? { |call| !@given[call.called] && !@facts[call.called] && (other = callee(piece, call.called)) && halts?(other) }
  end

  def unwraps?(piece, place) = opening?(piece, place) || bares?(piece, place)

  private

  def makes?(piece)
    make, klass = piece.parameters
    return false unless klass && piece.parameters.size == 2

    piece.body.calls_through.any? { |call| call.kids[0].then { |head| head.kind == :UnaryOperator && head.name == "*" ? head.kids[0] : head }.to?(make) && call.given.size == 1 && call.given[0].to?(klass) }
  end

  def steps(piece) = @steps[piece] ||= @shape.steps(piece.body)

  def sure(piece) = @sure[piece] ||= Flow.sure(steps(piece))

  def only(piece)
    step, *more = steps(piece)
    step.kids[0] if more.empty? && step&.kind == :ReturnStmt && step.kids[0]&.called
  end

  def last(piece) = steps(piece).last.then { |step| step.kids[0] if step&.kind == :ReturnStmt }

  def straight(node) = %i[WhileStmt ForStmt SwitchStmt].include?(node.kind) ? [] : [*(node if node.called), *node.kids.flat_map { |kid| straight(kid) }]

  def turns?(piece, test)
    place = test.assign? || (test.kind == :BinaryOperator && test.name == "==") ? test.kids[0] : nil
    place && place.kind == :MemberExpr && place[:arrow] && piece.parameters.any? { |item| place.kids[0].to?(item) } && piece.body.each.any? { |node| node.assign? && Answer.plain(piece, node.kids[0]) == Answer.plain(piece, place) }
  end

  def instilled?(piece)
    @instilled ||= begin
      homes = @homes.to_h { |name| ["rb_c#{name}".downcase, true] }
      bodies = @functions.values.flat_map { |item| item.body.calls.filter_map { |call| Answer.defined(call)&.[](1) if call.given[0]&.bare&.name.to_s.downcase.then { |name| homes[name] } } }.uniq
      bodies.flat_map { |name| @near.fetch(name, []) }.flat_map { |item| filled(item, [item.body]).filter_map { |type, own| type if own == self_of(item).first } }.uniq
    end
    filled(piece, sure(piece)).any? { |type, _| @instilled.include?(type) }
  end

  def filled(piece, nodes)
    nodes.flat_map { |node| node.all(:CStyleCastExpr) }.filter_map do |cast|
      call = cast.kids[0]
      [cast.type, call.given[0].home] if call.called && cast.type.end_with?("*") && !cast.type.start_with?("struct ") && call.given[0]&.home && (other = callee(piece, call.called)) && bares?(other, 0)
    end
  end

  def opens?(piece)
    found = [piece]
    found.each do |item|
      return true if mentions?(item, @contents)

      item.body.calls.map(&:called).uniq.each do |name|
        inner = @functions[[item.origin.to_s, name]] || @near.fetch(name, []).find(&:shared?)
        found << inner if inner && !found.include?(inner)
      end
    end
    false
  end

  def mentions?(piece, tags) = piece.node.each.any? { |node| (%i[VarDecl ParmVarDecl].include?(node.kind) || node.cast? ? [node.type, node[:asked]] : [node[:asked]]).compact.any? { |type| tags[Tree::Type.bare(type).delete_suffix("*").strip.delete_prefix("struct ")] || tags[Tree::Type.pointed(type).to_s.delete_prefix("struct ")] } }

  def self_of(piece)
    own = piece.parameters
    @owners[piece.name] == -1 ? [own[2], own[0, 2]] : [own[0], own.drop(1)]
  end

  def callee(piece, name) = @functions[[piece.origin.to_s, name]] || @near.fetch(name, []).find(&:shared?) || @near.fetch(name, []).find { |item| !item.static? }

  def listed(words) = "#{words.size}, (const unsigned long[]){#{[*words, 0].join(", ")}}"

  def fact(piece, text, methods = [], whole = false, made = false)
    from = caller_locations(1, 1).first
    rule = "#{self.class}##{from.base_label}:#{from.lineno}"
    known = @facts[piece.name] or return @facts[piece.name] = Fact.new(piece.name, piece.source, text, methods, whole, made, rule, [])
    known.more |= [rule] unless known.rule == rule
    known
  end

  def tellings
    telling = Telling.new(@summaries, @owners, @given, @signs)
    @marked = telling.marks
    walking = Walking.new(@summaries, @owners, @given, @signs, @yields)
    [telling, walking].flat_map { |rule| rule.facts { |method, name| callee(@near.fetch(method).first, name) } }.each do |piece, text, methods|
      fact(piece, text, methods) unless @owners[piece.name] || mentions?(piece, @opened)
    end
  end

  def scanned(piece)
    own, rest = self_of(piece)
    return [own, rest] unless @owners[piece.name] == -1

    list = piece.body.calls.map(&:given).find { |items| items.size > 1 && items[0].to?(rest[0]) && items[1].to?(rest[1]) } or return [own, []]
    [own, list.drop(3).filter_map { |item| item.kids[0].home if item.address? }]
  end

  def reaches
    fresh = @functions.values.select { |piece| piece.parameters.size > 1 && fresh?(piece) }
    roads = @methods.filter_map { |piece| (road = road(piece, fresh)) && [piece, *road] }
    fresh.each do |maker|
      piece, = roads.select { |_, target, _| target == maker }.min_by(&:last)
      next unless piece

      own, *rest = maker.given
      label = Answer.label(piece.name)
      fact(maker, "if (root_lent(#{label})) return root_own(#{label}, #{own}, #{listed(rest)});", [piece.name])
    end
  end

  def fresh?(piece)
    piece.body.all(:VarDecl).any? do |decl|
      next unless decl.type.start_with?("struct ") && decl.init&.cast? && decl.init.type == decl.type && (call = decl.init.kids[0]).called && call.given.size > 2

      *_, klass, _, size = call.given
      size[:asked] && "#{size[:asked]} *" == decl.type && klass.to?(piece.parameters.first)
    end
  end

  def road(piece, fresh)
    held = scanned(piece).last.each_with_index.to_h.compare_by_identity
    steps = 0
    until fresh.include?(piece)
      found = held.dup
      piece.body.each do |node|
        to, from = node.kind == :VarDecl ? [node, node.init] : node.assign? ? [node.kids[0].home, node.kids[1]] : next
        found[to] ||= held[from.home] if to && from&.home && held[from.home]
      end
      call = last(piece)&.calls&.first
      piece = call && callee(piece, call.called)
      return if piece.nil? || (steps += 1) > 8

      held = piece.parameters.zip(call.given).filter_map { |inner, item| [inner, found[item.home]] if item&.home && found[item.home] }.to_h.compare_by_identity
    end
    [piece, steps] if piece.parameters.drop(1).each_with_index.all? { |item, index| held[item] == index }
  end

  def standings
    places = nil
    @methods.each do |item|
      call = @owners[item.name] == 0 && only(item) or next
      piece = call.given.empty? && callee(item, call.called) or next
      next unless piece.result.split.last == "VALUE" && piece.parameters.empty? && steps(piece).size == 1 && (told = last(piece))&.kind == :MemberExpr

      root = told
      root = root.kids[0] while root.kind == :MemberExpr
      next unless root.called && root.given.empty?

      places ||= @functions.each_value.flat_map { |other| other.body.each.filter_map { |node| Answer.plain(other, node.kids[0]) if node.assign? && node.kids[0].kind == :MemberExpr } }.to_h { |text| [text, true] }
      next if places[Answer.plain(piece, told)]

      @standing[[item.origin.to_s, item.name]] = true
      @standers << item.name
      label = Answer.label(item.name)
      fact(piece, "if (root_lent(#{label})) return root_own(#{label}, root_lent(#{label}), 0, (const unsigned long[]){0});", [item.name])
    end
  end

  def forwards
    roads = {}
    @functions.each_value do |piece|
      next unless @given[piece.name] && piece.parameters.any? && !piece.static?

      own = piece.parameters
      step, *more = steps(piece)
      call = step&.kind == :ReturnStmt ? step.kids[0] : step
      next unless more.empty? && call&.called

      other = callee(piece, call.called)
      list = call.given
      next unless other && other.name != piece.name && !@given[other.name] && result(other) == result(piece) && list.size == other.parameters.size
      next unless own.zip(list).all? { |item, given| given&.to?(item) } && list.drop(own.size).all? { |item| item.value.is_a?(Integer) }

      guard = other.given.drop(own.size).zip(list.drop(own.size)).map { |word, item| "#{word} == #{item.value}" }.join(" && ")
      turn = "#{piece.name}(#{other.given.first(own.size).join(", ")});"
      (roads[other] ||= []) << (result(piece) == "void" ? "if (#{guard.empty? ? 1 : guard}) { #{turn} return; }" : "if (#{guard.empty? ? 1 : guard}) return #{turn}")
    end
    roads.each { |other, texts| fact(other, texts.uniq.join(" ")) }
  end

  def regions
    @functions.each_value do |piece|
      piece.body.all(:IfStmt).each do |step|
        enter = step.kids[0].calls.find { |call| call.given.size > 2 && call.given[0].home && call.given[1].address? && call.given[1].kids[0].home } or next
        own, room = enter.given[0].home, enter.given[1].kids[0].home
        calls = step.kids[1].calls
        leave = calls.find { |call| call.given.size > 1 && call.given[-2].to?(own) && call.given[-1].value.is_a?(Integer) }
        close = calls.reverse.find { |call| call.given.size == 2 && call.given[0].to?(own) && call.given[1].address? && call.given[1].kids[0].to?(room) }
        next unless leave && close && leave.from < close.from

        open, leave, close = [enter, leave, close].map { |call| callee(piece, call.called) || @near.fetch(call.called, []).first }
        next unless open && leave && close

        wake, extra = open.parameters.each_cons(2).find { |one, other| other.type == "void *" && !one.type.start_with?("void *") }
        next unless wake

        fact(open, "extern void root_wake(void (*)(void *), void *); root_wake(#{wake.name}, #{extra.name});")
        fact(leave, "extern void root_leave(void); root_leave(); return;", [], true)
        fact(close, "extern void root_return(void); root_return();")
        turns(close)
      end
    end
    abort("the source of CRuby does not show where it waits without the lock of its VM") if @facts.empty?
  end

  def turns(close)
    kept = close.body.each.filter_map { |node| node.kids[0].name if node.assign? && node.kids[0].kind == :MemberExpr && node.kids[1].value == 0 }
    bare = @functions.values.select { |piece| piece.parameters.empty? && result(piece) == "int" }
    asks = bare.select { |piece| piece.body.all(:IfStmt).any? { |step| step.kids[0].terms("&&").any? { |node| node.kind == :BinaryOperator && node.name == "==" && node.kids[0].kind == :MemberExpr && kept.include?(node.kids[0].name) && node.kids[1].value == 0 } } }
    near = asks.filter_map { |piece| piece.body.calls.map(&:called).find { |name| callee(piece, name) } }
    asks.each { |piece| fact(piece, "extern int root_seated(void); return root_seated();", [], true) }
    bare.each do |piece|
      set, told, *more = steps(piece)
      decl = set.kids[0] if set&.kind == :DeclStmt
      next unless more.empty? && decl&.init&.called && near.include?(decl.init.called) && told&.kind == :ReturnStmt && told.kids[0].then { |node| node.kind == :BinaryOperator && node.name == "!=" && node.kids[0].to?(decl) }

      fact(piece, "extern int root_known(void); return root_known();", [], true)
    end
  end

  def frameds
    @functions.each_value do |piece|
      found = @given[piece.name] ? nil : Answer.framed(piece) or next
      fact(piece, "return #{found};", [], true)
    end
  end

  def self.framed(piece)
    *_, set, leave, told = piece.body.kids.reject { |step| step.kind == :NullStmt }
    return unless told&.kind == :ReturnStmt && told.kids[0]&.home && leave&.called && leave.given.size == 1 && set&.assign? && set.kids[0].to?(told.kids[0].home)

    call = set.kids[1]
    head = call.kids[0] if call.call?
    return unless head&.kind == :UnaryOperator && head.name == "*" && piece.parameters.any? { |item| head.kids[0].to?(item) } && call.given.all? { |item| item.each.all? { |node| node.home.nil? || piece.parameters.include?(node.home) } }

    "(*#{head.kids[0].name})(#{call.given.map { |item| piece.tree.whole(item) }.join(", ")})"
  end

  def ranges
    @functions.each_value do |piece|
      list = steps(piece)
      at = list.index { |step| step.kind == :DeclStmt && step.kids[0].type == "VALUE" && step.kids[0].init&.called && step.kids[0].init.given.size == 1 } or next
      block, room = list[at].kids[0], list[at + 1].then { |step| step.kids[0] if step&.kind == :DeclStmt && step.kids[0].type.start_with?("struct ") && !step.kids[0].init }
      guard, fill = list[at + 2], list[at + 3]
      next unless room && guard&.kind == :IfStmt && guard.kids[0].then { |node| node.kind == :BinaryOperator && node.name == "==" && node.kids[0].to?(block) && node.kids[1].value == 0 }
      next unless fill&.called && fill.given.size == 2 && fill.given[0].address? && fill.given[0].kids[0].to?(room) && fill.given[1].to?(block)

      pen = Pen.new(piece.tree)
      rest = list.drop(at + 4)
      rest.each { |step| narrowed(step, pen, room, block) }
      next if rest.any? { |step| left?(step, pen, room) }

      head = list.take(at).select { |step| step.kind == :DeclStmt && step.kids.all? { |decl| decl.type == "int" } }.map { |step| piece.tree.of(step) }.join(" ")
      pen.put(guard.kids[0], "!rb_block_given_p()")
      parts = Unit.segments(Tree::Node.new.tap { |node| node.kind, node.kids = :CompoundStmt, [guard] })
      shown = ->(steps) { steps.map { |step| "#{pen.whole(step)}#{";" unless %i[DeclStmt IfStmt CompoundStmt SwitchStmt].include?(step.kind)}" }.join(" ") }
      next if parts.empty?

      fact(piece, "#{head} VALUE #{block.name}; #{shown[[guard]]} #{block.name} = rb_block_proc(); #{shown[rest]}", [], true)
    end
  end

  def left?(step, pen, room)
    return false if pen.put?(step)
    return true if step.to?(room)

    step.kids.any? { |kid| left?(kid, pen, room) }
  end

  def narrowed(step, pen, room, block)
    step.each do |node|
      if node.called && node.given.size == 2 && node.given[0].address? && node.given[0].kids[0].to?(room) then pen.put(node, "root_range(#{block.name}, ", node.given[1], ")")
      elsif node.kind == :SwitchStmt && node.kids[0].each.any? { |one| one.to?(room) }
        way = node.kids[1].all(:CompoundStmt).drop(1).find { |one| one.kids[0].then { |first| first&.kind == :DeclStmt && first.kids[0].type == "VALUE" } } or next
        lambdas(way, pen) && pen.put(node, way)
      end
    end
  end

  def lambdas(way, pen)
    decl = way.all(:VarDecl).find { |one| one.type.end_with?("*") } or return true
    step = way.all(:DeclStmt).find { |one| one.kids.include?(decl) }
    set = way.each.find { |node| node.assign? && node.kids[0].to?(decl) }
    from = (decl.init || set&.kids&.at(1))&.each&.find { |node| node.kind == :DeclRefExpr && node.type == "VALUE" } or return
    uses = way.all(:MemberExpr).select { |node| root(node).to?(decl) && !way.all(:MemberExpr).any? { |one| one.kids[0].equal?(node) } }
    fields = uses.map { |node| path(node) }.uniq
    return unless fields.size == 1

    teller = @methods.find { |item| @owners[item.name] == 0 && last(item)&.kind == :ConditionalOperator && last(item).kids[0].then { |node| node.kind == :MemberExpr && path(node) == fields[0] && root(node).type == decl.type } } or return
    pen.put(step, "")
    pen.put(set, "") if set
    uses.each { |node| pen.put(node, "RB_TEST(#{teller.name}(#{from.name}))") }
    true
  end

  def root(node) = node.kind == :MemberExpr ? root(node.kids[0]) : node

  def path(node) = node.kind == :MemberExpr ? [*path(node.kids[0]), node.name] : []

  def result(piece) = (piece.result.split - %w[static inline]).join(" ")

  def typed?(call, own) = call && typed.include?(call.called) && call.given[0]&.to?(own)

  def makings
    @makers.each do |maker|
      piece = @near.fetch(maker, []).first or next
      made = []
      while piece && (own = piece.parameters.first)
        call = last(piece)&.calls&.first
        break unless call && call.given[0]&.to?(own) && call.given.drop(1).none? { |item| item.each.any? { |node| node.to?(own) } }

        piece = @functions[[piece.origin.to_s, call.called]] or break
        break if made.include?(piece)

        made << piece
      end
      next if made.empty? || made.any? { |item| item.body.calls.any? { |call| typed?(call, item.parameters.first) } }

      names = made.map(&:name)
      @functions.each_value do |other|
        own = other.parameters.first
        next unless other.origin == made.first.origin && result(other) == "VALUE" && own&.type == "VALUE" && other.parameters.count { |item| Tree::Type.words(item.type).include?("VALUE") } == 1 && other.parameters.none? { |item| item.type.include?("*") }
        next unless last(other)&.calls&.any? { |call| names.include?(call.called) && call.given[0]&.to?(own) }
        next if @owners[other.name] || @facts[other.name] || mentions?(other, @opened) || !opens?(other)

        fact(other, "if (root_makes(#{own.name})) return root_make(#{own.name});")
      end
    end
  end

  def fresh
    @makers.each do |maker|
      @near.fetch(maker, []).each do |piece|
        own, *rest = piece.parameters
        next if own.nil? || rest.any? || piece.body.calls.none? { |call| typed?(call, own) }

        fact(piece, "if (root_makes(#{own.name})) return root_new(#{own.name});")
      end
    end
  end

  def folded(piece, own)
    *before, told = steps(piece)
    return unless told&.kind == :ReturnStmt && told.kids[0]
    return unless before.all? { |step| step.kind == :DeclStmt && step.kids.all? { |decl| decl.kind == :VarDecl && decl.init } }

    Answer.canon(told.kids[0], own)
  end

  def self.canon(node, own)
    return "@" if node.to?(own)
    return canon(node.home.init, own) if node.kind == :DeclRefExpr && node.home&.init
    return node.name if node.kind == :DeclRefExpr

    "(#{node.kind} #{node.name}#{node.value} #{node.type if node.cast?}#{node.kids.map { |kid| canon(kid, own) }.join(" ")})"
  end

  def same
    asked = @direct.reject { |method| method.name.last }.flat_map do |method|
      @near.fetch(method.bodies.first, []).filter_map { |piece| (own = piece.parameters[1]) && piece.parameters.size == 2 && (told = folded(piece, own)) && told.include?("@") && [told, method.name.first] }
    end.to_h
    @functions.each_value do |piece|
      next if @owners[piece.name] || result(piece) != "VALUE" || piece.parameters.size != 1 || piece.static?

      own = piece.parameters.first
      name = asked[folded(piece, own)] or next
      fact(piece, "if (root_asks(#{own.name})) return root_ask(#{own.name}, #{name.dump}, 0, 0);")
    end
  end

  def asks
    same
    @direct.each do |method|
      next if method.name.last

      @near.fetch(method.bodies.first, []).each do |piece|
        _, own, *rest = piece.parameters
        next unless own

        name = method.name.first.dump
        handed(piece, own, name) if rest.empty?
        given = "#{rest.size}, #{rest.empty? ? "0" : "(const unsigned long[]){#{rest.map(&:name).join(", ")}}"}"
        fact(piece, "if (root_asks(#{own.name})) return root_ask(#{own.name}, #{name}, #{given});") if result(piece) == "VALUE" && !@owners[piece.name]
      end
    end
  end

  def handed(piece, own, name)
    set, turn, back, *more = steps(piece)
    args = set.kids[0] if set&.kind == :DeclStmt
    return unless args&.init&.kind == :InitListExpr && more.empty? && (back.nil? || (back.kind == :ReturnStmt && back.kids[0]&.to?(own)))

    call = turn&.kind == :ReturnStmt ? turn.kids[0] : turn
    return unless call&.called && call.given[0]&.address? && call.given[0].kids[0].to?(args)

    fields = @kinds.records[@kinds.tag(args.type)]&.kids.to_a.select { |kid| kid.kind == :FieldDecl }
    place = args.init.kids.index { |item| item.to?(own) }&.then { |index| fields[index]&.name }
    other = place && callee(piece, call.called) or return
    first, *words = other.given
    guard = words.zip(call.given.drop(1)).map { |word, item| " && #{word} == #{piece.tree.of(item)}" }.join
    asked = "root_ask(#{first}->#{place}, #{name}, 0, 0)"
    fact(other, "if (root_asks(#{first}->#{place})#{guard}) #{result(other) == "void" ? "{ #{asked}; return; }" : "return #{asked};"}")
  end

  def bares?(piece, place)
    @bares ||= {}
    key = [piece.origin.to_s, piece.name, place]
    return @bares[key] if @bares.key?(key)

    @bares[key] = false
    own = piece.parameters[place] or return false
    nodes = piece.parameters.size == 1 && result(piece) == "void *" ? [piece.body] : sure(piece)
    return @bares[key] = true if nodes.any? { |node| node.all(:MemberExpr).any? { |one| one[:arrow] && one.kids[0].cast? && (word = held[Tree::Type.pointed(one.kids[0].type).to_s.delete_prefix("struct ")]) && word.include?(one.name) && reached?(one.kids[0].kids[0], own) } }

    @bares[key] = Flow.calls(nodes).any? { |call| call.given.each_index.any? { |index| call.given[index].to?(own) && (other = callee(piece, call.called)) && bares?(other, index) } }
  end

  def reached?(node, own) = node.to?(own) || (node.called && node.given.size == 1 && node.given[0].to?(own))

  def held = @held ||= @contents.keys.filter_map { |tag| (record = @kinds.records[tag]) && (names = record.kids.select { |kid| kid.kind == :FieldDecl && kid.type == "void *" }.map(&:name)).any? && [tag, names] }.to_h

  def opening?(piece, place)
    @opening ||= {}
    key = [piece.origin.to_s, piece.name, place]
    return @opening[key] if @opening.key?(key)

    @opening[key] = false
    return @opening[key] = true if place.zero? && @readers.include?(piece.name)

    own = piece.parameters[place] or return false
    @opening[key] = piece.body.calls.any? { |call| call.given.each_index.any? { |index| call.given[index].to?(own) && (other = callee(piece, call.called)) && opening?(other, index) } }
  end

  def flagged
    setters = @methods.select { |piece| @owners[piece.name] == 0 && last(piece)&.to?(piece.parameters.first) }.filter_map do |piece|
      *before, _ = steps(piece)
      before.pop while before.last && before.last.called && !@shape.match("flagged", before.last) && before.last.given.size == 1
      found = before.last && @shape.match("flagged", before.last)
      [found[:flag].name, piece] if found && found[:kept].to?(piece.parameters.first)
    end
    setters = setters.group_by(&:first).select { |_, list| list.size == 1 }.transform_values { |list| list.first.last }
    @functions.each_value do |piece|
      set, mark, = steps(piece)
      made = set.kids[0] if set&.kind == :DeclStmt && set.kids[0].type == "VALUE" && set.kids[0].init&.called
      found = made && mark && @shape.match("flagged", mark) or next
      setter = setters[found[:flag].name]
      next unless setter && found[:kept].to?(made) && last(piece)&.to?(made)

      label = Answer.label(setter.name)
      fact(piece, "{ VALUE made = #{piece.tree.of(made.init)}; if (root_owned(#{label}, made)) return root_own(#{label}, made, 0, (const unsigned long[]){0}); }", [setter.name], false, true)
    end
  end

  def typings
    @types = @makers.flat_map do |maker|
      @near.fetch(maker, []).filter_map do |piece|
        own, *rest = piece.parameters
        call = own && rest.empty? && piece.body.calls.find { |one| typed?(one, own) } or next
        type = call.given.drop(1).filter_map { |item| item.kids[0].name if item.bare.address? && item.bare.kids[0].kind == :DeclRefExpr }.first
        [maker, type] if type
      end
    end.uniq
    @readers = []
    @functions.each_value do |piece|
      given, type = piece.parameters
      next unless result(piece) == "void *" && piece.parameters.size == 2 && given.type == "VALUE" && type.type.include?("rb_data_type_t")

      @readers |= [piece.name]
      fact(piece, "extern void *root_closed(unsigned long, const void *); if (root_asks(#{given.name})) { void *closed = root_closed(#{given.name}, #{type.name}); if (closed) return closed; }")
    end
  end

  def typed = @typed ||= @units.flat_map(&:pieces).filter_map { |piece| piece.name if piece.kind == :prototype && result(piece) == "VALUE" && piece.parameters[0]&.type == "VALUE" && piece.parameters.any? { |item| item.type.include?("rb_data_type_t") } }.uniq
end
