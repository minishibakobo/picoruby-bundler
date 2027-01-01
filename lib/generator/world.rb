require_relative "answer"
require_relative "twin"

class World
  BRIEF = 1000
  Accessor = Struct.new(:name, :piece, :tag, :function)

  attr_accessor :relays, :shown, :twins
  attr_reader :wanted, :types, :brief, :entered, :state
  attr_writer :context, :specials

  def initialize(units, machine, root, types)
    @root, @types = root, types
    @wanted = []
    near = machine.to_h { |unit| [unit, main(unit)] }.compare_by_identity
    @written = machine.flat_map { |unit| unit.functions.select { |piece| apart?(piece, near[unit]) }.flat_map { |piece| piece.body.each.filter_map { |node| [node.kids[0][:in], node.kids[0].name] if node.assign? && node.kids[0].kind == :MemberExpr && node.kids[0][:arrow] } } }.uniq
    @spaces = machine.flat_map { |unit| unit.functions.select { |piece| piece.origin == near[unit] }.flat_map { |piece| spaces(piece) } }.uniq
    functions = machine.flat_map(&:functions)
    @brief = functions.select { |piece| piece.node.upto - piece.node.from < BRIEF }.to_h { |piece| [piece.name, piece] }
    @entered = functions.flat_map { |piece| piece.body.calls.filter_map { |call| entry(call.given) } }.reverse.to_h
    held = machine.flat_map { |unit| unit.pieces.filter_map { |piece| made?(piece) && (tag = reached(piece)) && [unit, piece.name, tag] } }
    tags = held.map(&:last).uniq
    @state = tags.select { |tag| tags.any? { |other| other != tag && (leads?(tag, other) || leads?(other, tag)) } }
    held.select! { |_, _, tag| @state.include?(tag) }
    @bearers = machine.flat_map { |unit| unit.pieces.select { |piece| %i[function variable prototype].include?(piece.kind) && @state.include?(reached(piece)) }.map(&:name) }.uniq.to_h { |name| [name, true] }
    @keeper = held.map(&:first).max_by { |unit| held.count { |entry| entry.first.equal?(unit) } }
  end

  def shut = @shut ||= (@state.flat_map { |tag| members(tag).filter_map { |name, kind| kind if @written.include?([tag, name]) } }.uniq - @state).reject { |kind| landing?(kind) }

  def bearing?(node) = node.each.any? { |one| one.kind == :DeclRefExpr && @bearers[one.name] }

  def keeper?(unit) = unit.equal?(@keeper)

  def members(tag) = @types.members(tag)

  def pare(unit, given)
    main = main(unit)
    own = unit.functions.select { |piece| piece.origin == main }
    unit.guided = own.select { |piece| Core.start?(piece) }.map(&:name)
    loop do
      calls = own.select { |piece| unit.guided.include?(piece.name) }.flat_map { |piece| Unit.segments(piece.body).filter_map { |role, nodes, _| nodes[0].called if role == :plain } }
      more = own.select { |piece| calls.include?(piece.name) && piece.result.split.last == "void" }.map(&:name) - unit.guided
      break if more.empty?

      unit.guided += more
    end
    @inner = unit.functions.select { |piece| apart?(piece, main) && piece.static? }.to_h { |piece| [piece.name, true] }
    landing = landing(unit, main)
    unit.gone = unit.pieces.select { |piece| apart?(piece, main) && %i[function variable].include?(piece.kind) && !landing.include?(piece) && !passed(piece, given) }.map { |piece| [piece.kind, piece.name, piece.origin] }
    unit
  end

  def find(units, lost)
    @units = units
    pieces = units.flat_map(&:pieces).select { |piece| %i[prototype variable].include?(piece.kind) && own?(piece.origin) && lost.include?(piece.name) }.uniq(&:name)
    @plain = pieces.select { |piece| piece.kind == :variable }
    @wanted = pieces.filter_map { |piece| (kind = reached(piece)) && @types.records[kind] && !shut.include?(kind) && Accessor.new(piece.name, piece, kind, piece.kind == :prototype) }
    @plain.reject! { |piece| @wanted.any? { |item| item.name == piece.name } }
  end

  def text
    unit = @units.max_by { |item| item.pieces.count { |piece| %i[tag type].include?(piece.kind) } }
    kept = unit.pieces.reject { |piece| @plain.any? { |own| own.name == piece.name } || %i[function prototype sealed gone].include?(piece.kind) || (piece.kind == :variable && !piece.shared?) }
    kinds = @wanted.map(&:tag).uniq
    kinds |= kinds.flat_map { |tag| members(tag).filter_map { |_, kind| kind } }.select { |tag| @types.records[tag] && !shut.include?(tag) && between?(tag, kinds) }
    links = kinds.flat_map { |tag| members(tag).select { |_, kind| kinds.include?(kind) }.map { |name, kind| "the_#{tag}.#{name} = &the_#{kind};" } }
    landings = kinds.flat_map { |tag| members(tag).filter_map { |name, kind| [tag, name, kind] if kind && !kinds.include?(kind) && landing?(kind) } }
    links += landings.map { |tag, name, kind| "the_#{tag}.#{name} = &the_#{kind};" }
    given = @units.flat_map(&:pieces).lazy.filter_map { |piece| reached(piece) if piece.name == @context && %i[prototype function].include?(piece.kind) }.first
    grounds = given ? members(given).select { |_, kind| kind && !kinds.include?(kind) && landing?(kind) } : []
    stored = [*kinds, *landings.map(&:last), *grounds.map { |item| item[1] }].uniq
    full = kept.flat_map { |piece| piece.nodes.to_a.flat_map { |node| node.all(:RecordDecl).select { |one| one[:full] }.map(&:name) } }
    body = <<~C
      extern void *root_carried(unsigned long, unsigned long, unsigned long);
      #{(stored - full).map { |tag| @types.text(tag) }.join("\n")}
      #{stored.map { |tag| "static struct #{tag} the_#{tag};" }.join("\n")}
      #{@wanted.map { |item| item.function ? "struct #{item.tag} *#{item.name}(void) { return #{carried(item.tag) || "&the_#{item.tag}"}; }" : "#{"__thread " if item.piece.node[:tls]}struct #{item.tag} *#{item.name} = &the_#{item.tag};" }.join("\n")}
      #{@plain.map { |piece| "#{piece.without(%w[extern])}#{piece.rest}" }.join("\n")}
      static void __attribute__((constructor)) join(void) { #{links.join(" ")} }
      #{@shown}
      #{@relays}
      const char *const root_spaces[] = { #{[*@spaces.map(&:dump), 0].join(", ")} };
      #{@twins}
      #{@specials}
      #{"extern void *context_of(void) __asm__(\"#{@context}\");" if @context}
      void *root_context(void) { return #{@context ? "context_of()" : 0}; }
      void **root_chain(void) { #{chain(given, grounds)} }
      void *root_ground(void) { return &the_#{grounds[0][1]}; }
      long root_state(const char *word) { #{states(grounds.map { |item| item[1] })} absent(word); }
      __attribute__((visibility("default"))) void root_land(void) { #{"struct #{given} *place = context_of(); if (!place) return; #{grounds.map { |name, kind| "if (!place->#{name}) place->#{name} = &the_#{kind};" }.join(" ")}" if grounds.any?} }
    C
    "#{known(unit, kept, body)}\n#{body}"
  end

  private

  def spaces(piece)
    piece.body.each.filter_map do |node|
      next unless node.assign? && node.kids[1].called && node.kids[0].kind == :DeclRefExpr && node.kids[0].type == "VALUE" && node.kids[0].home.nil?

      word = node.kids[1].each.find { |one| one.kind == :StringLiteral }&.value or next
      word[1..-2] if word[1..-2] == word[1..-2].capitalize || ("A".."Z").cover?(word[1])
    end
  end

  def entry(list)
    list.each_cons(3) { |name, body, count| return [body.bare.name, name.each.find { |one| one.kind == :StringLiteral }.value[1..-2]] if name.each.any? { |one| one.kind == :StringLiteral } && body.bare.kind == :DeclRefExpr && body.bare[:of] == :FunctionDecl && count.kind == :UnaryOperator && count.name == "-" && count.kids[0].value == 1 }
    nil
  end

  def apart?(piece, main) = piece.origin != main && %w[.c .inc .def].include?(File.extname(piece.origin.to_s))

  def main(unit) = unit.functions.reverse.find { |piece| piece.origin.to_s.end_with?(".c") }&.origin

  def made?(piece) = %i[function variable].include?(piece.kind) && !%i[static extern].include?(piece.node[:store])

  def reached(piece)
    return if piece.node.nil? || (piece.kind != :variable && piece.parameters.any?)

    @types.pointed(piece.kind == :variable ? piece.node.type : (piece.result.split - %w[static inline]).join(" "))
  end

  def own?(origin) = origin && (origin.start_with?(@root) || !origin.start_with?("/"))

  def landing?(tag) = members(tag).any? { |_, kind| kind == tag } && members(tag).any? { |_, _, field| !field.type.end_with?("]") && @types.array?(field.type) }

  def between?(tag, kinds)
    into = kinds.select { |kind| members(kind).any? { |_, other| other == tag } }
    from = members(tag).filter_map { |_, kind| kind } & kinds
    into.any? { |kind| (from - [kind]).any? }
  end

  def leads?(tag, other)
    near = members(tag).filter_map { |_, kind| kind }
    near.include?(other) || near.any? { |kind| members(kind).any? { |_, far| far == other } }
  end

  def frame?(piece)
    @frame ||= begin
      parts = shut.flat_map { |tag| members(tag).filter_map { |_, kind| kind } }.uniq - shut
      fields = @state.flat_map { |tag| members(tag).filter_map { |name, kind| name if shut.include?(kind) } }.uniq
      abort("the source of CRuby does not show the frame of its VM") if shut.empty? || parts.empty? || fields.empty?
      { parts: parts, fields: fields }
    end
    own = ->(type) { type && shut.include?(@types.pointed(type)) }
    return true if own[piece.result] || piece.parameters.any? { |item| own[item.type] }

    piece.body.each.any? do |node|
      next true if [node.type, node[:asked]].compact.any? { |type| node.kind != :MemberExpr && @frame[:parts].include?(@types.pointed(type) || (@types.plain(type) && @types.tag(type))) }

      (node.kind == :MemberExpr && node[:arrow] && own[node.kids[0].type]) || (node.kind == :BinaryOperator && %w[+ -].include?(node.name) && node.kids.any? { |kid| own[kid.type] }) || (node.kind == :ArraySubscriptExpr && own[node.kids[0].type])
    end
  end

  def landing(unit, main)
    all = unit.functions.to_h { |piece| [piece.name, piece] }
    held = all.select { |_, piece| apart?(piece, main) }
    words = all.transform_values { |piece| piece.node.names }
    jumps = all.select { |_, piece| piece.body.calls.any? { |call| call.called.end_with?("setjmp", "longjmp") } }.keys
    parts = held.transform_values { |piece| [piece].tap { |found| found.each { |item| found.concat(words[item.name].filter_map { |word| held[word] } - found) } } }
    still = parts.select { |_, found| found.none? { |item| frame?(item) } }
    leaps = still.select { |_, found| found.any? { |item| ([item.name] + words[item.name]).intersect?(jumps) } }
    starts = held.values.select { |piece| Core.start?(piece) && words[piece.name].intersect?(leaps.keys) }
    shown = leaps.reject { |name, _| held[name].static? }.keys
    [*starts, *(shown | starts.flat_map { |piece| words[piece.name] & still.keys }).flat_map { |name| still[name] }].uniq
  end

  def passed(piece, given)
    return if piece.kind != :function || given[piece.name]
    return true if !piece.static? && bare(piece)

    call = piece.body.all(:ReturnStmt).map { |node| node.kids[0] }.find { |node| node&.called && given[node.called] && piece.parameters.any? && node.given.size == piece.parameters.size && node.given.zip(piece.parameters).all? { |item, own| item.to?(own) } } or return
    piece.pen.put(piece.body, "{ return #{call.called}(#{piece.given.join(", ")}); }")
  end

  def bare(piece)
    steps = piece.body.kids
    steps.each_cons(2) do |shell, after|
      next unless shell.kind == :DoStmt && after.kind == :IfStmt && after.kids[0].kind == :DeclRefExpr

      held = shell.kids[0].kids.find { |node| node.kind == :IfStmt && node.kids[0].calls.any? { |call| call.called.end_with?("setjmp") } } or next
      state = after.kids[0].home
      leave = after.kids[1].steps[0]
      next unless state && !held[:hasElse] && held.kids[0].each.any? { |node| node.assign? && node.kids[0].to?(state) } && leave.called && leave.given.size == 2 && leave.given[1].to?(state) && (own = leave.given[0].home)

      piece.pen.put(shell, held.kids[1])
      piece.pen.put(after, "")
      steps.select { |step| step.kind == :DeclStmt && step.kids.any? { |decl| decl.equal?(state) || decl.equal?(own) } }.each { |step| piece.pen.put(step, "") }
      held.kids[1].calls.each { |call| piece.pen.put(call, "(absent(#{call.called.dump}), 0)") if @inner[call.called] }
      return true
    end
    false
  end

  def carried(tag)
    fields = @types.records[tag].kids.select { |kid| kid.kind == :FieldDecl }
    body, data = fields.each_cons(2).find { |one, two| one.type == "rb_block_call_func_t" && two.type == "const void *" }
    "root_carried(sizeof(struct #{tag}), __builtin_offsetof(struct #{tag}, #{body.name}), __builtin_offsetof(struct #{tag}, #{data.name}))" if body
  end

  def chain(given, grounds)
    raise "the context #{given.inspect} has no one chain of landings: #{grounds.map(&:first).inspect}" unless grounds.size == 1

    "return (void **)&((struct #{given} *)context_of())->#{grounds[0][0]};"
  end

  def states(kinds)
    kind = kinds.flat_map { |tag| members(tag).filter_map { |_, _, field| field.type.delete_prefix("enum ") if field.type.start_with?("enum ") } }.uniq
    list = @units.flat_map(&:pieces).lazy.flat_map { |piece| piece.nodes.to_a }.flat_map { |node| node.all(:EnumDecl) }.find { |node| node.name == kind[0] && node.kids.any? } if kind.size == 1
    raise "the states of a landing are not read: #{kinds.inspect}" unless list

    list.all(:EnumConstantDecl).map { |item| "if (!__builtin_strcmp(word, \"#{item.name.split("_").last}\")) return #{item.name};" }.join(" ")
  end

  def known(unit, kept, body)
    held = unit.pieces.select { |piece| %i[function prototype sealed].include?(piece.kind) }.group_by(&:name)
    texts = kept.to_h { |piece| [piece, piece.text] }.compare_by_identity
    words = ->(piece) { [*piece.nodes.to_a.flat_map(&:names), *piece.cast&.words] }
    left = [*kept.flat_map(&words), *Tree::Type.words(body)].uniq
    seen = {}
    while (name = left.shift)
      next if seen[name]

      seen[name] = true
      held.fetch(name, []).each do |piece|
        near = piece.kind != :function || piece.static?
        texts[piece] = near ? piece.text : "#{piece.without([], %i[AlwaysInlineAttr ArtificialAttr GNUInlineAttr])};"
        left.concat(near ? words[piece] : [])
      end
    end
    unit.pieces.filter_map { |piece| texts[piece] }.join("\n")
  end
end
