require "fileutils"
require_relative "maker"
require_relative "crossing"
require_relative "answer"
require_relative "casts"
require_relative "region"
require_relative "indexed"
require_relative "twin"
require_relative "specials"
require_relative "ceded"
require_relative "reach"
require_relative "idle"
require_relative "ledger"
require_relative "reads"
require_relative "crew"
require_relative "half"
require_relative "frameless"
require_relative "native"
require_relative "shape"
require_relative "unit"
require_relative "world"

class Core
  LACK = "root_lacks_"
  MAKE = "root_making_"
  TURN = "root_turned_"
  PART = "root_parted_"
  FIXED = File.expand_path("../../fixed", __dir__)
  OBJECTS = %w[cruby.o ordinary.o picoruby.o].freeze
  PRELUDE = File.join(FIXED, "window.h")
  MADE = "made"

  attr_reader :half, :asked, :noted, :table

  def initialize(cruby, picoruby, work)
    @cruby, @picoruby, @work = cruby, picoruby, work
    FileUtils.mkdir_p(@work)
    places, types = @picoruby.maker.made
    File.write(place("made.h"), "#define MADE_PLACES #{places.map { |name| "offsetof(mrb_state, #{name})" }.join(", ")}\n#define MADE_TYPES #{types.join(", ")}\n")
    @sides = Crossing.new(@work, FIXED, flags, border)
  end

  def write(path, ledger)
    @ledger = ledger
    join(*converted, path)
  end

  def converted
    given = names_given.to_h { |name| [name, true] }
    units = share(Crew.map(@cruby.files) { |object, file| [object, Unit.preprocess(file, flags) { |origin| @cruby.replaced?(origin) }] })
    @named = units
    @read = units.map(&:last)
    @table = table_of(@read)
    machine, kept = units.partition { |_, unit| unit.pieces.any? { |piece| @cruby.machine?(piece.origin) } }
    all = units.map(&:last)
    types = Types.new([*kept, *machine].map(&:last))
    @native = Native.new(all, machine.map(&:last), @cruby.root, types)
    units = kept
    Indexed.new(units.map(&:last), machine.map(&:last), types)
    tags = @tags = Casts.tags(types, [base, *Casts.marked(units.map(&:last), types)])
    all = [*units, *machine].map(&:last)
    Reads.new(all, tags - opened)
    Idle.new(all)
    world = World.new(units.map(&:last), machine.map(&:last), @cruby.root, types)
    @half = Half.new(all, given, types)
    @noted = Casts.tags(types, @half.narrowed)
    units.each { |_, unit| @half.lend(unit) }
    units.each { |_, unit| @half.divide(unit) }
    units += machine.select { |_, unit| world.keeper?(unit) }.map { |object, unit| [object, world.pare(unit, given)] }
    heads = Casts.heads(types, tags, base)
    [Crew.map(units) { |object, unit| [object, convert(object, unit, tags, world, types, heads)] }, world]
  end

  def share(units)
    seen = {}
    units.each do |_, unit|
      unit.pieces.map! { |piece| piece.shared? && piece.nodes ? seen[[piece.origin, piece.text]] ||= piece : piece }
    end
  end

  def join(units, world, path)
    own = symbols(units.map(&:first), "TDBRVWCi")
    public = symbols(units.map(&:first), "T")
    lost = symbols(units.map(&:first), "U") - own
    @offered = offered(units) - own - names_given - lost
    lost += @offered
    world.find(units.map(&:last), missing(lost))
    given = names_given
    excess = yielded(units, given, lost).sort
    abort("fixed/ writes what the source of CRuby yields: #{excess.join(" ")}") if excess.any?
    @done = true
    FileUtils.mkdir_p(File.join(@work, "done"))
    agree(lost - given)
    functions = units.flat_map { |object, unit| unit.functions.select(&:source).map { |piece| [object, piece] } }
    owners = functions.flat_map { |_, piece| alive(piece).flat_map { |node| node.calls.filter_map { |call| Core.entry(call) } } }.to_h
    @owners = owners
    makers = functions.flat_map { |_, piece| alive(piece).flat_map { |node| Core.allocators(node).map(&:last) } }.uniq
    given_names = given.to_h { |name| [name, true] }
    final = [@read, units.map(&:last)].flatten.flat_map { |unit| unit.pieces.filter_map { |piece| piece.name if piece.nodes && %i[prototype function sealed].include?(piece.kind) && piece.node.final? } }.to_h { |name| [name, true] }
    summaries = Summaries.new(@read, world.types, final)
    shape = Shape.new(Unit.preprocess(File.join(FIXED, "shapes.c"), flags))
    answer = Answer.new(units.map(&:last), owners, makers, opened, @tags - closed - [base], shape, given_names, @native.methods, @picoruby.maker.named.keys.map { |name| "rb_c#{name}" }, summaries, marks, yields, world.types)
    @standers = standers(units, answer.standers)
    @types = types(units, answer.types)
    @facts = answer.facts
    @allocating = answer.allocating
    @inner = answer.inner
    homes = @picoruby.maker.made.first.map { |name| name.delete_suffix("_class") }
    answer.homes = homes
    world.context = @native.context
    twin = Twin.new(world.brief, given_names, lost, world.entered, answer.checks)
    world.twins = twin.text
    world.shown = @offered.filter_map { |name| world.brief[name]&.then { |piece| "#{piece.head.strip} __attribute__((visibility(\"default\")));" } }.join("\n")
    relays = relays(units, world, [*given, *public, *twin.made])
    @made = { "Twin" => twin.made, "Core#relays" => relays.map(&:name) }
    world.relays = relays.map { |piece| "#{piece.head}#{piece.tree.of(piece.body)}" }.join("\n")
    side = @sides.here(@sides.near)
    asked = side.flat_map { |piece| piece.body.each.filter_map { |node| (node.kind == :VarDecl && node.name == MADE ? node.init : node.assign? && node.kids[0].name == MADE ? node.kids[1] : nil)&.called } }.uniq
    variables = side.select { |piece| piece.result == "VALUE" && piece.parameters.first(2).map(&:type) == %w[VALUE ID] }
    keeps = variables.select { |piece| piece.body.calls.any? { |call| call.called.start_with?("side_variable") } }.map(&:name)
    keeps |= variables.select { |piece| keeps.include?(lone(piece)&.called) }.map(&:name)
    gone = functions.select { |_, piece| piece.closed? && !@facts[piece.name]&.whole }.flat_map { |object, piece| [[object, piece.name], (piece.name unless piece.static?)].compact }
    away = [*missing(lost - given - twin.made - relays.map(&:name)), *gone, *instants(functions), *barren(functions, final)].to_h { |name| [name, true] }
    wrapped = functions.filter_map { |_, piece| [piece.name, true] if piece.body.calls.any? { |call| call.called == "root_half_begin" } }.to_h
    reach = Reach.new(functions, world.types, final.keys, owners, @tags - opened - [base], asked, keeps, given_names.merge(wrapped), away, @facts.select { |_, fact| fact.whole || fact.methods.empty? })
    calls = functions.flat_map { |_, piece| piece.body.calls }
    reach.place(calls.filter_map { |call| Core.defined(call) }.group_by { |_, _, body| body }.transform_values { |list| list.map(&:first).uniq }, functions.flat_map { |_, piece| ups(piece) }.to_h)
    reach.begins = calls.flat_map { |call| call.given.each_cons(2).filter_map { |name, body| Core.reference(body) if name.value == "\"initialize\"" } }.uniq
    pieces = functions.to_h { |object, piece| [[object, piece.name], piece] }
    reach.owned(homes) { |key, place| pieces[key] && answer.unwraps?(pieces[key], place) }
    @native.shut = @native.methods.flat_map(&:bodies).uniq.select { |name| pieces.keys.any? { |key| key.last == name && reach.never?(key) } }
    @shut = reach.shut
    running = running(functions, world.types)
    @whole = whole(functions, reach, running)
    counts = pieces.keys.map(&:last).tally
    @runners = running ? functions.filter_map { |_, piece| piece.name if owners[piece.name] && answer.runner?(piece, running.last) }.uniq.select { |name| counts[name] == 1 }.sort : []
    functions.each { |object, piece| @shut[[object, piece.name]] = :fails if answer.standing?(piece) || answer.reads?(piece) || (owners[piece.name] && answer.waits?(piece)) || reach.lost?([object, piece.name]) || reach.vain?([object, piece.name]) }
    world.specials = Specials.new(world.brief, @picoruby.asks, functions.reject { |_, piece| piece.static? }.to_h { |_, piece| [piece.name, piece.without(%w[extern inline], OWN).strip] }, marks).text
    units = Crew.map(units) { |object, unit| [object, finish(object, unit, given, owners)] }
    link(units, world, path)
  end

  def self.reference(node)
    one = node.bare
    one = one.kids[0].bare if one.address?
    one.name if one.kind == :DeclRefExpr && one[:of] == :FunctionDecl
  end

  def self.entry(call)
    *, body, count = call.given
    [reference(body), Answer.number(count)] if count && reference(body) && Answer.number(count)
  end

  def self.defined(call)
    home, name, body, count = call.given
    [home.bare.name, name, reference(body), Answer.number(count)] if call.given.size == 4 && home.bare.kind == :DeclRefExpr && reference(body) && Answer.number(count)
  end

  def self.allocators(node) = node.calls.filter_map { |call| [call.given[0].bare.name, reference(call.given[1])] if call.kids[0].bare.type == "void (VALUE, rb_alloc_func_t)" && reference(call.given[1]) }

  OWN = %i[AlwaysInlineAttr ArtificialAttr GNUInlineAttr].freeze

  def flags = [*@cruby.flags, *Core.window(@work)]
  def self.window(place) = ["-I#{FIXED}", "-I#{place}", "-include", PRELUDE]
  def self.window?(origin) = origin == PRELUDE || File.basename(origin.to_s) == Crossing::NEAR

  def border = [*@picoruby.flags, "-I#{FIXED}", "-I#{@work}", "-include", place("made.h")]

  def fixed
    %w[cruby ordinary].each { |name| system(*flags, *%w[-w -Werror=implicit-function-declaration -g -O1 -fPIC -c -o], place("#{name}.o"), File.join(FIXED, "#{name}.c"), exception: true) }
    system(*border, *%w[-w -Werror=implicit-function-declaration -g -O1 -fPIC -c -o], place("picoruby.o"), File.join(FIXED, "picoruby.c"), exception: true)
  end

  def names_given
    fixed
    @asked = symbols(%w[picoruby.o], "U")
    @sought = symbols(%w[cruby.o ordinary.o], "U")
    symbols(OBJECTS, "TDBRC")
  end

  def yields
    side = @sides.here(@sides.near)
    one = side.select { |piece| piece.parameters.size == 1 && piece.body.calls.any? { |call| call.called == "yield" && call.given[0].value == 1 && call.given[1].address? && call.given[1].kids[0].to?(piece.parameters[0]) } }.map(&:name)
    many = side.select { |piece| piece.parameters.size == 2 && (call = lone(piece))&.called == "yield" && call.given.zip(piece.parameters).all? { |item, own| item.to?(own) } }.map(&:name)
    abort("fixed/ does not show which function yields one value and which yields many") if one.empty? || many.empty?
    [one, many]
  end

  def marks = @marks ||= begin
    file = File.join(FIXED, "marks.c")
    names = Unit.preprocess(file, @cruby.flags).functions.select { |piece| piece.origin == file }.map(&:name)
    File.write("#{place("marks")}.c", "#include \"#{file}\"\n#include <stdio.h>\nint main(void) { #{names.map { |name| "printf(\"%lu\\n\", #{name}());" }.join(" ")} return 0; }\n")
    system(*@cruby.flags, "-w", "-O1", "-fPIE", "-Wl,--unresolved-symbols=ignore-all", "-o", place("marks"), "#{place("marks")}.c", exception: true)
    names.map { |name| name.delete_prefix("mark_").to_sym }.zip(Open3.capture2(place("marks")).first.split.map(&:to_i)).to_h
  end

  def self.named(file)
    (@named ||= {})[file] ||= Dir.mktmpdir do |work|
      File.write(File.join(work, Crossing::NEAR), "")
      Unit.preprocess(file, ["gcc", "-I#{work}", "-x", "c"]).pieces.select { |piece| piece.kind == :tag && piece.origin == file && !piece.node[:full] }.map(&:name)
    end
  end

  def self.base = named(PRELUDE).first

  def self.closed = named(File.join(FIXED, "closed.h"))

  def opened
    @opened ||= @sides.here(@sides.near).flat_map { |piece| piece.node.each.filter_map { |node| Tree::Type.pointed(node.type)&.delete_prefix("struct ") if node.type&.start_with?("struct R") || node.type&.start_with?("const struct R") } }.uniq.select { |tag| tag.match?(/\AR[A-Z]/) } - [base]
  end

  def self.shut(piece, tags)
    return unless piece.record&.name && tags.include?(piece.record.name)

    if piece.kind == :tag then piece.text = "struct #{piece.record.name};"
    elsif piece.kind == :type then piece.text = "typedef struct #{piece.record.name} #{piece.name};"
    end
  end

  def self.start?(piece) = piece.parameters.empty? && piece.result.split.last == "void" && !piece.node[:inline] && piece.body.each.any? { |node| node.kind == :StringLiteral }

  def texts = @native.texts

  private

  def alive(piece) = piece.closed? ? [] : piece.state.is_a?(Array) ? piece.state.drop(1).select { |part| part.level < 2 }.flat_map(&:nodes) : [piece.body]

  def table_of(units)
    units.each do |unit|
      unit.pieces.each do |piece|
        next unless piece.kind == :variable && (list = piece.node.init)&.kind == :InitListExpr && piece.node.type.include?("char[")

        words = list.each.filter_map { |node| node.value[1..-2] if node.kind == :StringLiteral }
        return words.select { |word| word.match?(/\A\w+\z/) } if (words & %w[nil true false]).size == 3
      end
    end
    []
  end

  def base = Core.base

  def closed = Core.closed

  def convert(object, unit, tags, world, types, heads)
    frameless = Frameless.new(world.shut, types)
    unit.functions.each do |piece|
      frameless.fold(piece) if piece.nodes
      Region.turned(piece) if piece.nodes
    end
    gone, guided = unit.gone.to_a, unit.guided.to_a
    unit = unit.reread(object) { |origin| @cruby.replaced?(origin) }
    full = unit.pieces.flat_map { |piece| piece.nodes.to_a.select { |node| node.kind == :RecordDecl && node[:full] }.map(&:name) }.to_h { |name| [name, true] }
    casts = Casts.new(tags - closed, @noted, tags.reject { |tag| full[types.tag(tag) || tag] || full[tag] }, heads)
    outside = unit.pieces.select { |piece| %i[prototype variable].include?(piece.kind) && piece.origin.to_s.start_with?("/") && !piece.origin.start_with?(@cruby.root) }.to_h { |piece| [piece.name, true] }
    inside = unit.functions.to_h { |piece| [piece.name, true] }
    unit.pieces.each do |piece|
      next unit.drop(piece) if piece.kind != :pragma && (@cruby.replaced?(piece.origin) || gone.include?([piece.kind, piece.name, piece.origin]))

      @half.narrow(piece) if piece.record
      Core.shut(piece, [*closed, *world.shut])
      piece.text = "#{piece.without(%w[_Thread_local __thread], %i[TLSModelAttr])}#{piece.rest}" if piece.kind == :variable && piece.node[:tls]
      next unless piece.kind == :function

      unit.segment(piece)
      piece.cast = Pen.new(piece.tree)
      casts.rewrite(piece, piece.cast) unless Core.window?(piece.origin)
      unit.rewrite(piece, piece.cast)
      piece.state.each_with_index do |part, line|
        next unless line.positive? && handed?(part, outside, inside, world)

        target = part.nodes[0].kind == :DeclStmt ? "#{part.bare} #{part.nodes[0].kids[0].name}" : part.nodes[0].assign? && piece.tree.of(part.nodes[0].kids[0])
        next unit.damage(piece, line, "handed?") unless target

        part.text, part.value = "#{target} = 0;", ("0" if part.value)
      end
      guard(piece) if Core.start?(piece) || guided.include?(piece.name)
      unit.assemble(piece)
    end
    unit.trim(flags_plain)
    unit.whole { |piece| Core.start?(piece) }
    unit.soften
    unit.trim(flags_plain)
    save(object, unit)
    unit
  end

  def handed?(part, outside, inside, world)
    part.nodes.any? { |node| node.calls.any? { |call| outside[call.called] && call.given.any? { |item| world.bearing?(item) } && call.given.any? { |item| item.kind == :DeclRefExpr && inside[item.name] } } }
  end

  def flags_plain = @cruby.flags

  def guard(piece)
    depth = 0
    fresh = true
    piece.state.drop(1).each do |part|
      plain = fresh
      depth += 1 if part.role == :open
      depth -= 1 if part.role == :close
      fresh = !Unit::LEADS.include?(part.role)
      part.guard = true if depth.positive? && plain && %i[plain decl].include?(part.role)
    end
  end

  def yielded(units, given, lost)
    public = units.flat_map { |_, unit| unit.pieces.select { |piece| piece.kind == :prototype && piece.origin.to_s.include?("/include/") }.map(&:name) }.to_h { |name| [name, true] }
    uses = units.map { |_, unit| unit.functions.select(&:source).map { |piece| [piece.name, piece.static?, broken?(piece), [*alive(piece).flat_map(&:names), *piece.cast&.words].uniq] } }
    known = uses.flatten(1).to_h { |name, *| [name, true] }
    outer = lost.to_h { |name| [name, true] }
    uses.each { |list| list.each { |entry| entry[3].select! { |word| known[word] || outer[word] } } }
    inner = uses.map { {} }
    loop do
      size = outer.size + inner.sum(&:size)
      uses.each_with_index do |list, index|
        list.each do |name, hidden, broken, words|
          next if public[name] || (hidden ? inner[index] : outer)[name]

          (hidden ? inner[index] : outer)[name] = true if broken || words.any? { |word| outer[word] || inner[index][word] }
        end
      end
      break if outer.size + inner.sum(&:size) == size
    end
    uses.each_with_index.flat_map { |list, index| list.select { |name, hidden, broken, words| !hidden && given.include?(name) && !broken && words.none? { |word| outer[word] || inner[index][word] } }.map(&:first) }
  end

  def broken?(piece) = piece.closed? || (piece.state.is_a?(Array) && piece.state.any?(&:lost))

  def finish(object, unit, given, owners)
    given = given.to_h { |name| [name, true] }
    unit.pieces.each { |piece| show(unit, piece) if %i[function prototype].include?(piece.kind) && @sought.include?(piece.name) }
    unit.pieces.each { |piece| extern(piece) if %i[function prototype].include?(piece.kind) && given[piece.name] && !Core.window?(piece.origin) }
    lend(unit, owners)
    answer(unit)
    inside(unit)
    ruled = unit.functions.select { |piece| (fact = @facts[piece.name]) && piece.text.include?(fact.text) }.to_h { |piece| [piece.name, true] }
    literal(unit, given)
    own(unit, owners)
    lack(object, unit, owners)
    make(object, unit, owners)
    unit.trim(flags_plain)
    kept = unit.functions.to_h { |piece| [piece.name, piece] }
    unread(object, unit, @facts.keys.select { |name| ruled[name] && !kept[name]&.text.to_s.include?(@facts[name].text) })
    save(object, unit)
    unit
  end

  def missing(names)
    File.write("#{place("asked.o")}.c", "#{names.map { |name| "extern void #{name}(void);\n" }.join}void *const root_asked_for[] = { #{names.map { |name| "(void *)#{name}, " }.join}0 };\n")
    system("gcc", "-w", "-fno-builtin", "-fPIC", "-c", "-o", place("asked.o"), "#{place("asked.o")}.c", exception: true)
    _, error, = Open3.capture3("gcc", "-shared", "-Wl,-z,defs", "-o", File::NULL, *%w[asked.o agreed.o].map { |name| place(name) }.select { |file| File.file?(file) }, *@cruby.libraries)
    error.b.scan(/undefined reference to `(\w+)'/).flatten.uniq & names
  end

  def offered(units)
    units.flat_map { |_, unit| unit.pieces.select { |piece| piece.kind == :prototype && piece.origin.to_s.start_with?(File.join(@cruby.root, "include", "")) && !piece.static? }.map(&:name) - unit.functions.map(&:name) }.uniq
  end

  def relays(units, world, ready)
    inline = units.flat_map { |_, unit| unit.functions.select { |piece| piece.origin.to_s.include?("/include/") }.map(&:name) }.uniq
    known = (offered(units) & ready | inline).to_h { |name| [name, true] }
    (@offered - ready).filter_map do |name|
      piece = world.brief[name] or next
      next if piece.body.all(:MemberExpr).any? { |node| node[:arrow] } || world.bearing?(piece.body)

      asked = piece.body.each.filter_map { |node| node.name if node.kind == :DeclRefExpr && node[:of] == :FunctionDecl }.reject { |inner| inner.start_with?("__builtin_") }
      piece if asked.any? && asked.all? { |inner| known[inner] }
    end
  end

  def label(mark, object, name) = "#{mark}#{object.gsub(/\W/, "_")}_#{name}"

  def lack(object, unit, owners)
    unit.functions.select { |piece| owners[piece.name] && (@shut[[object, piece.name]] || piece.closed?) }.each do |piece|
      mark = { opens: TURN, strands: PART }[@shut[[object, piece.name]]]
      mark = LACK unless mark && piece.state.is_a?(Array) && piece.state[1].text.include?("root_owned((void *)#{piece.name},")
      unit.add("void *const #{label(mark, object, piece.name)} = (void *)#{piece.name};", :variable, label(mark, object, piece.name), piece.origin)
    end
  end

  def make(object, unit, owners)
    sources = unit.functions.select(&:source).to_h { |piece| [piece.name, piece] }
    makers = unit.pieces.filter_map { |piece| piece.name if piece.kind == :prototype && piece.nodes && piece.result == "VALUE" && piece.parameters[0]&.type == "VALUE" && piece.parameters.any? { |item| item.type.include?("rb_data_type_t") } }.uniq
    asked = ->(piece) { piece.body.calls.filter_map { |call| call.given[0] if makers.include?(call.called) } }
    return if makers.empty?

    while (more = sources.values.select { |piece| !makers.include?(piece.name) && asked[piece].any? { |item| item.to?(piece.parameters.first) } }.map(&:name)).any?
      makers |= more
    end
    places = unit.pieces.filter_map { |piece| piece.name if piece.kind == :variable && piece.nodes && piece.node.type.delete_prefix("const ") == "VALUE" && !piece.node.init }
    wanted = sources.transform_values { |piece| asked[piece].filter_map { |item| item.name if item.kind == :DeclRefExpr && item.home.nil? } & places }
    calls = sources.transform_values { |piece| piece.body.calls.map(&:called).uniq & sources.keys }
    loop do
      size = wanted.sum { |_, list| list.size }
      wanted.each_key { |name| wanted[name] |= calls[name].flat_map { |other| wanted[other] } }
      break if wanted.sum { |_, list| list.size } == size
    end
    wanted.each do |name, list|
      next if list.empty? || !owners[name]

      unit.add("void *const #{label(MAKE, object, name)}[] = { (void *)#{name}, #{list.map { |place| "(void *)&#{place}, " }.join}0 };", :variable, label(MAKE, object, name), sources[name].origin)
    end
  end

  def show(unit, piece)
    head = piece.without(%w[static])
    return piece.text = "#{head}#{piece.rest}" unless piece.kind == :function

    piece.top = head
    return piece.text = "#{head}{ absent(\"#{piece.name}\"); }" unless piece.state.is_a?(Array)

    piece.state.first.text = piece.state.first.plain = head
    unit.assemble(piece)
  end

  def extern(piece)
    piece.text = "extern #{piece.without(%w[static inline __inline __inline__ extern], OWN)};"
    piece.kind = :prototype
    piece.state = nil
  end

  def open?(piece) = piece.state.is_a?(Array) && piece.state[1].text.strip == "{"

  def lone(piece)
    step, *more = piece.body.kids
    step.kids[0] if more.empty? && step&.kind == :ReturnStmt && step.kids[0]&.called
  end

  def lend(unit, owners)
    known = unit.functions.select { |piece| piece.state.is_a?(Array) && piece.source }.to_h { |piece| [piece.name, piece] }
    known.each_value do |piece|
      count = owners[piece.name] or next
      next unless piece.result == "VALUE" && (call = lone(piece))

      name, own = call.called, piece.parameters
      given = count == -1 ? own.first(2) : own.drop(1)
      next unless known[name] && !owners[name] && own.size == given.size + 1 && call.given.size == given.size && call.given.zip(given).all? { |item, decl| item.to?(decl) }

      lent(known[name], piece.name, given.each_index.to_a, count == -1, unit)
      more = lone(known[name])
      next unless more && count != -1 && (inner = known[more.called]) && !owners[more.called]

      places = known[name].parameters.map { |decl| more.given.index { |item| item.each.any? { |node| node.to?(decl) } } }
      next if places.include?(nil) || inner.parameters.each_with_index.any? { |item, index| Tree::Type.words(item.type).include?("VALUE") && !places.include?(index) }

      lent(inner, piece.name, places, false, unit)
      told(known, inner, piece.name, inner.parameters.values_at(*places), unit)
    end
  end

  def literal(unit, given)
    known = unit.functions.select(&:source).to_h { |piece| [piece.name, piece] }
    found = unit.pieces.select { |piece| given[piece.name] && piece.source }.filter_map do |piece|
      call = lone(piece)
      inner = call && known[call.called] or next
      own, all, values = piece.parameters, inner.given, call.given
      next unless own.any? && open?(inner) && values.size > own.size && values.size == all.size && own.zip(values).all? { |decl, item| item.to?(decl) }
      next unless values.drop(own.size).all? { |item| Answer.number(item.bare) }

      [inner, "if (#{all.zip(values).drop(own.size).map { |name, item| "#{name} == (#{piece.tree.whole(item)})" }.join(" && ")}) return #{piece.name}(#{all.first(own.size).join(", ")});", piece]
    end
    found.group_by(&:first).each do |inner, list|
      inner.state[1].text = "{ #{list.map { |entry| entry[1] }.join(" ")}"
      unit.assemble(inner)
      list.reverse_each { |_, _, piece| unit.add("#{piece.head};", :prototype, nil, inner.origin, unit.pieces.index(inner)) }
    end
  end

  def standers(units, names)
    found = units.flat_map do |_, unit|
      unit.functions.select(&:source).flat_map do |piece|
        piece.body.calls.filter_map { |call| (home, name, body, count = Core.defined(call)) && count == 0 && name.kind == :StringLiteral && names.include?(body) && [home, name.value[1..-2], unit, piece.origin] }
      end
    end
    found.uniq(&:first).map do |home, name, unit, origin|
      label = "root_stands_#{home}"
      unit.add("unsigned long *const #{label} = (unsigned long *)&#{home};", :variable, label, origin)
      [label, name]
    end
  end

  def types(units, list)
    held = units.flat_map { |_, unit| unit.pieces.filter_map { |piece| piece.name if piece.kind == :variable } }.to_h { |name| [name, true] }
    units.flat_map do |_, unit|
      unit.functions.select(&:source).flat_map do |piece|
        Core.allocators(piece.body).filter_map do |home, maker|
          type = list.assoc(maker)&.last or next
          next unless held[home] && unit.pieces.any? { |item| item.kind == :variable && item.name == type }

          label = "root_typed_#{type}"
          unit.add("const void *const #{label}[] = { &#{type}, &#{home} };", :variable, label, piece.origin)
          label
        end
      end
    end.uniq
  end

  def barren(functions, final)
    never = functions.filter_map { |_, piece| [piece.name, true] if final[piece.body.kids[0]&.called] }.to_h
    homes = functions.flat_map { |_, piece| Core.allocators(piece.body) }.select { |_, name| never[name] }.map(&:first).uniq
    halved = functions.filter_map { |_, piece| [piece.name.delete_suffix(Half::SUFFIX), true] if piece.name.end_with?(Half::SUFFIX) }.to_h
    functions.select { |_, piece| piece.body.calls.any? { |call| typed?(call) && homes.include?(call.given[0].name) } || (halved[piece.name] && Reach.makes(piece.body)) }.map { |object, piece| [object, piece.name] }
  end

  def typed?(call) = call.called.start_with?("rb_data_typed_object_")

  def instants(functions)
    fields = @picoruby.maker.named
    functions.filter_map do |object, piece|
      name = piece.body.all(:VarDecl).lazy.filter_map { |node| fields.keys.find { |key| node.init.names.include?("rb_c#{key}") } if node.init&.cast? && [node.type, node.init.type].all? { |type| closed_tags.include?(Tree::Type.pointed(type).to_s.delete_prefix("struct ")) } }.first or next
      own, *more = piece.parameters
      giver = @picoruby.maker.givers[[fields[name], own.type]] if own && more.empty?
      [object, piece.name] unless giver || @facts[piece.name]
    end.uniq
  end

  def closed_tags = @closed_tags ||= @tags - opened - [base]

  def running(functions, types)
    context = functions.map(&:last).find { |piece| piece.name == @native.context && piece.parameters.empty? } or return
    tag = types.pointed(context.result) or return
    members = types.members(tag).filter_map { |name, kind| name if kind }
    members |= functions.filter_map do |_, piece|
      own, *more = piece.parameters
      step, *rest = piece.body.kids
      step.kids[0].name if own && more.empty? && rest.empty? && types.pointed(own.type) == tag && step&.kind == :ReturnStmt && step.kids[0]&.kind == :MemberExpr && step.kids[0].kids[0].to?(own)
    end
    [tag, members]
  end

  def ups(piece)
    sets(piece.body).filter_map do |name, call|
      *, word, up = call.given
      [name, up.name] if word&.each&.any? { |node| node.kind == :StringLiteral } && up&.kind == :DeclRefExpr
    end
  end

  def sets(body) = body.each.filter_map { |node| node.kind == :VarDecl && node.init&.called ? [node.name, node.init] : node.assign? && node.kids[0].kind == :DeclRefExpr && node.kids[1].called ? [node.kids[0].name, node.kids[1]] : nil }

  def word(call) = call.each.find { |node| node.kind == :StringLiteral && node.value.match?(/\A"[A-Z]\w*"\z/) }&.value&.[](1..-2)

  def whole(functions, reach, running)
    leans = Hash.new { |all, name| all[name] = [] }
    makes, works, called = {}, Hash.new { |all, name| all[name] = [] }, Hash.new { |all, name| all[name] = [] }
    wrapped = functions.flat_map { |_, piece| piece.body.calls.filter_map { |call| [call.given[0].name, call.given.find { |item| item.bare.address? && item.bare.kids[0].kind == :DeclRefExpr }&.bare&.kids&.[](0)&.name] if typed?(call) && call.given[0].name.to_s.start_with?("rb_c") } }
    kinds = wrapped.select(&:last).group_by(&:last).transform_values { |list| list.map(&:first).uniq }
    functions.each do |object, piece|
      Core.allocators(piece.body).each { |home, name| (makes[name] ||= []) << home }
      sets(piece.body).each { |name, call| (word = word(call)) && called[word] |= [name] }
      piece.body.calls.each do |call|
        next if call.called.include?("_singleton_")

        home, _, name = Core.defined(call)
        next unless home && @owners[name]

        works[home] << reach.works?([object, name])
        leans[home] |= reach.leans([object, name], kinds).flatten
      end
    end
    places = functions.to_h { |object, piece| [piece.name, [object, piece.name]] }
    @native.methods.each do |method|
      list = method.bodies.filter_map { |name| places[name] }
      called[method.home].each { |home| works[home] << list.all? { |key| reach.works?(key) && !(running && reach.runs?(key, *running)) } }
    end
    found = makes.select { |name, homes| places[name] && homes.all? { |home| works[home].any? && works[home].all? } }
    @leans = found.flat_map { |name, homes| homes.flat_map { |home| leans[home] - found.values.flatten }.uniq.map { |other| [name, other] } }.sort
    found.keys.sort
  end

  def inside(unit)
    unit.functions.each do |piece|
      name = @inner[piece.name] or next
      next unless piece.source && open?(piece)

      at = piece.state.each_index.drop(2).find { |index| piece.state[index].calls[name] } or next
      call = piece.state[at].nodes.flat_map(&:calls).find { |node| node.called == name }
      piece.cast.put(call, "(root_inner(), root_inner_end(", call, "))")
      unit.redo(piece, at)
      piece.state[1].text = "{ extern void root_inner(void); extern unsigned long root_inner_end(unsigned long);"
      unit.assemble(piece)
    end
  end

  def answer(unit)
    unit.functions.each do |piece|
      fact = @facts[piece.name] or next
      labels = fact.methods.map { |name| "extern void *const #{Answer.label(name)};" }.join(" ")
      if fact.whole && piece.source == fact.source
        piece.text = "#{piece.top}{ #{labels} #{fact.text} __builtin_unreachable(); }"
        piece.state = nil
        next
      end
      next unless piece.source == fact.source && open?(piece)

      piece.state[1].text = "{ #{labels} #{fact.text}"
      unit.assemble(piece)
    end
    asked = (@facts.values.flat_map(&:methods) + @allocating + @whole + @runners).uniq
    unit.functions.select { |piece| asked.include?(piece.name) && piece.source && !piece.shared? }.each do |piece|
      label = Answer.label(piece.name)
      unit.add("void *const #{label} = (void *)#{piece.name};", :variable, label, piece.origin)
    end
  end

  def told(known, piece, name, decls, unit)
    last = piece.body.kids.last
    test = last.kids[0].kids[0] if last.kind == :ReturnStmt && last.kids[0]&.kind == :ConditionalOperator
    kept = piece.body.all(:VarDecl).find { |decl| decl.type == "int" && decl.init&.called && test&.to?(decl) } or return
    asked = known[kept.init.called] or return
    places = decls.map { |decl| kept.init.given.index { |item| item.to?(decl) } }
    return if places.include?(nil) || !open?(asked) || asked.result != "int"

    asked.state[1].text = "{ if (root_lent((void *)#{name})) return root_told((void *)#{name}, #{places.size}, (const unsigned long[]){#{[*places.map { |place| asked.given[place] }, 0].join(", ")}});"
    unit.assemble(asked)
  end

  def lent(piece, name, places, spread, unit)
    return unless piece.result == "VALUE" && open?(piece)

    values = spread ? piece.given.first(2) : [places.size, "(const unsigned long[]){#{[*places.map { |place| piece.given[place] }, 0].join(", ")}}"]
    piece.state[1].text = "{ if (root_lent((void *)#{name})) return root_own((void *)#{name}, root_lent((void *)#{name}), #{values.join(", ")});"
    unit.assemble(piece)
  end

  def own(unit, owners)
    unit.functions.each do |piece|
      count = owners[piece.name] or next
      next unless piece.source && (piece.closed? || open?(piece)) && piece.result == "VALUE" && piece.given.all?

      names = piece.given
      self_name, size, values =
        if count == -1 && names.size == 3 then [names[2], names[0], names[1]]
        elsif names.size == count + 1 then [names[0], count, "(const unsigned long[]){#{[*names.drop(1), 0].join(", ")}}"]
        else next
        end
      given = "{ if (root_owned((void *)#{piece.name}, #{self_name})) return root_own((void *)#{piece.name}, #{self_name}, #{size}, #{values});"
      next piece.text = "#{piece.top}#{given} absent(\"#{piece.name}\"); }" if piece.closed?

      piece.state[1].text = given
      unit.assemble(piece)
    end
  end

  def place(object, done = @done) = File.join(@work, *("done" if done), object.tr("/", "_"))

  def lying(object) = place(object, @done && !OBJECTS.include?(object))

  def save(object, unit)
    File.binwrite("#{place(object)}.c", unit.text)
    compile(object)
  end

  def compile(object, *more, quiet: "-w")
    done = system(*flags_plain, *quiet, "-O1", "-fPIC", "-ftrivial-auto-var-init=zero", "-fno-strict-aliasing", "-fvisibility=hidden", "-ffunction-sections", "-fdata-sections", *more, "-c", "-o", place(object), "#{place(object)}.c")
    abort("#{object} does not compile") unless done
  end

  def symbols(objects, kinds) = Open3.capture2("nm", *objects.map { |object| lying(object) }).then { |told, status| status.success? ? told : abort("nm cannot read #{objects.size > 1 ? "one of the objects" : objects.first}") }.scan(/ ([#{kinds}]) (\w+)$/).map(&:last).uniq

  def link(units, world, path)
    objects = units.map(&:first)
    list = objects.select { |object| File.file?("#{place(object)}.unread") }.flat_map { |object| File.readlines("#{place(object)}.unread", chomp: true).map { |line| "#{object}\t#{line}" } }.sort
    File.write(File.join(@work, "unread"), list.join("\n"))
    counts = list.group_by { |line| line.split("\t")[2] }.transform_values { |lines| lines.map { |line| line.split("\t").first(2) }.uniq.size }
    warn("of CRuby #{counts.fetch("whole", 0)} functions raise an error with their name, #{counts.fetch("part", 0)} do in a part, #{counts.fetch("left", 0)} copies leave a statement out, and for #{counts.fetch("rule", 0)} the rule does not compile: #{File.join(@work, "unread")}")
    File.binwrite("#{place("world.o")}.c", world.text)
    compile("world.o", "-Werror=implicit-function-declaration", quiet: nil)
    ends(units, [])
    all = [*OBJECTS, "world.o", "agreed.o", *objects, "ends.o"]
    _, error, = Open3.capture3(*linking(all, path), "-Wl,-z,defs")
    abort(error[/.*multiple definition.*/]) if error.include?("multiple definition")
    lost = error.b.scan(/undefined reference to `(\w+)'/).flatten.uniq - @asked
    File.write(File.join(@work, "lost"), lost.sort.join("\n"))
    ends(units, lost | (@offered - symbols([*OBJECTS, "world.o", "agreed.o", *objects], "TDBRVWCi")))
    settle(units, list)
    system(*linking(all, path), exception: true)
  end

  def settle(units, unread)
    defined = ->(*objects) { symbols(objects, "TW").to_h { |name| [name, true] } }
    ends = [["fixed/", Ledger::ANSWERED, defined[*OBJECTS]]]
    ends += @made.map { |rule, names| [rule, rule == "Twin" ? Ledger::ANSWERED : Ledger::CONVERTED, names.to_h { |name| [name, true] }] }
    ends << ["World", Ledger::CONVERTED, defined["world.o"]] << ["Core#agree", Ledger::CONVERTED, defined["agreed.o"]] << ["Core#ends", Ledger::FAILS, defined["ends.o"]]
    faults = Ledger.new(@cruby, @named, units, @facts, ends).write(@ledger, unread, [*OBJECTS, "world.o", "agreed.o", *units.map(&:first), "ends.o"].to_h { |object| [object, symbols([object], "T")] }, objects.to_h { |object| [object, symbols([object], "U")] })
    abort("#{faults.size} functions of CRuby do not settle: #{@ledger}\n#{faults.join("\n")}") if faults.any?
  end

  def unread(object, unit, broken)
    lines = unit.functions.select(&:source).flat_map do |piece|
      next ["#{piece.name}\twhole\t#{piece.source}"] if piece.closed?
      next [] unless piece.state.is_a?(Array)

      piece.state.select { |part| part.lost && part.level > 1 }.map { |part| "#{piece.name}\tpart\t#{part.plain}" }
    end
    lines += unit.pieces.select { |piece| piece.soft && piece.state.is_a?(Array) }.flat_map do |piece|
      piece.state.drop(1).select { |part| part.level > 1 && !part.plain.strip.empty? }.map { |part| "#{piece.name}\tleft\t#{part.plain}" }
    end
    File.write("#{place(object)}.unread", [*broken.map { |name| "#{name}\trule\tthe rule that answers it does not compile" }, *lines].map { |line| line.split(/[ \n]+/).join(" ") }.uniq.join("\n"))
  end

  def agree(lost)
    parts = Dir.glob("**/*.c", base: @cruby.root).sort.map { |file| File.join(@cruby.root, file) }.select { |file| @cruby.replaced?(file) }
    bodies = parts.flat_map { |file| Unit.preprocess(file, @cruby.flags) { |origin| @cruby.replaced?(origin) }.functions.select { |piece| piece.origin == file && lost.include?(piece.name) } }
    found = bodies.group_by(&:name).sort.filter_map { |_, same| same.select { |piece| idle?(piece) }.group_by { |piece| Answer.canon(piece.body, nil) }.find { |_, list| list.size > 1 }&.last&.first }
    headers = parts.map { |file| File.dirname(file, 2) }.uniq.flat_map { |directory| Dir.glob(File.join(directory, "*.h")).sort }
    File.binwrite("#{place("agreed.o")}.c", ["#include \"ruby/ruby.h\"", *headers.map { |file| "#include \"#{file}\"" }, *found.map { |piece| "#{piece.head}#{piece.tree.of(piece.body)}" }].join("\n"))
    system(*flags, *%w[-w -O1 -fPIC -c -o], place("agreed.o"), "#{place("agreed.o")}.c", exception: true)
  end

  def idle?(piece)
    steps = piece.body.kids.reject { |step| step.kind == :NullStmt }
    steps.empty? || (steps.size == 1 && steps[0].kind == :ReturnStmt && (steps[0].kids.empty? || Answer.number(steps[0].kids[0].bare)))
  end

  def linking(objects, path) = ["gcc", "-shared", "-Wl,--gc-sections", "-Wl,-Bsymbolic", "-Wl,-z,lazy", "-o", path, *objects.map { |object| lying(object) }, *@cruby.libraries]

  def plain(piece) = (@plain ||= {}.compare_by_identity)[piece] ||= Unit.segments(piece.body).filter_map { |role, nodes, _| nodes[0].called if role == :plain && nodes[0].called && nodes[0].given.empty? }

  def starts(functions)
    here = ->(piece) { piece.body.each.flat_map { |node| node.kids.each_cons(2).filter_map { |one, two| two.called if one.kind == :DeclStmt && one.kids[0].kind == :FunctionDecl && one.kids[0].name == two.called } } }
    center = functions.max_by { |piece| here[piece].size }
    list = here[center]
    around = functions.select { |piece| piece.parameters.empty? && plain(piece).include?(center.name) }.max_by { |piece| plain(piece).size }
    around ? plain(around).flat_map { |name| name == center.name ? list : name } : list
  end

  def later(functions, first)
    known = functions.select { |piece| piece.result == "void" && piece.parameters.empty? && !piece.static? && piece.name.start_with?("Init_") }.map(&:name) - first
    functions.reject { |piece| first.include?(piece.name) || known.include?(piece.name) }.flat_map { |piece| plain(piece) & known }.uniq
  end

  def outermost(functions)
    global = /\Arb_[a-z][A-Z]/
    functions.flat_map { |piece| alive(piece).flat_map { |node| sets(node) } }.filter_map do |variable, call|
      at = call.given.index { |item| item.each.any? { |node| node.kind == :StringLiteral } }
      next unless at && variable.match?(global) && (name = word(call.given[at]))

      [variable, name] if (call.given.first(at).flat_map(&:names).grep(global) - ["rb_cObject"]).empty?
    end.to_h
  end

  def classes(units)
    units.flat_map { |_, unit| unit.pieces }.select { |piece| piece.kind == :variable && piece.nodes && piece.origin.to_s.include?("/include/") && piece.node[:store] == :extern && piece.node.type.delete_prefix("const ") == "VALUE" && piece.name.match?(/\Arb_[a-z][A-Z]/) }.map(&:name).uniq.sort
  end

  def naming
    @naming ||= begin
      found = @read.flat_map(&:functions).filter_map(&:body).flat_map(&:calls).select { |call| call.given.size == 1 && call.kids[0].bare.type == "const char *(int)" && call.given[0].called && call.given[0].kids[0].bare.type == "enum ruby_value_type (VALUE)" }.map(&:called).uniq
      found.size == 1 ? found.first : abort("the source of CRuby does not tell what names a type: #{found.join(" ")}")
    end
  end

  def ends(units, lost)
    functions = units.flat_map { |_, unit| unit.functions.select(&:source) }.uniq(&:name)
    first = starts(functions)
    list = first & symbols(units.map(&:first), "T")
    more = later(functions, first) & symbols(units.map(&:first), "T")
    lacks, makes, turns, parts = [LACK, MAKE, TURN, PART].map { |mark| units.flat_map { |_, unit| unit.pieces.filter_map { |piece| piece.name if piece.kind == :variable && piece.name.to_s.start_with?(mark) } }.uniq.sort }
    ceded = Ceded.new(functions, @picoruby.scripts)
    named = outermost(functions)
    kept = (classes(units) | @leans.map(&:last)) & symbols(units.map(&:first), "DBRC") & named.keys
    File.write("#{place("ends.o")}.c", <<~C)
      extern void absent(const char *) __attribute__((noreturn));
      extern const char *#{naming}(int);
      const char *(*const root_type_name)(int) = #{naming};
      #{lost.map { |name| "__attribute__((visibility(\"default\"))) void #{name}(void) { absent(\"#{name}\"); }" }.join("\n")}
      #{[*list, *more].map { |name| "extern void #{name}(void);" }.join("\n")}
      #{kept.map { |name| "extern unsigned long #{name};" }.join("\n")}
      void (*const root_inits[])(void) = { #{list.join(", ")}, 0 };
      void (*const root_later[])(void) = { #{[*more, 0].join(", ")} };
      #{[*lacks, *turns, *parts].map { |name| "extern void *const #{name};" }.join("\n")}
      #{makes.map { |name| "extern void *const #{name}[];" }.join("\n")}
      void *const *const root_making[] = { #{[*makes, 0].join(", ")} };
      #{@allocating.map { |name| "extern void *const #{Answer.label(name)};" }.join("\n")}
      void *const *const root_allocating[] = { #{[*@allocating.map { |name| "&#{Answer.label(name)}" }, 0].join(", ")} };
      #{(@runners - @allocating - @whole).map { |name| "extern void *const #{Answer.label(name)};" }.join("\n")}
      void *const *const root_runners[] = { #{[*@runners.map { |name| "&#{Answer.label(name)}" }, 0].join(", ")} };
      #{@whole.map { |name| "extern void *const #{Answer.label(name)};" }.join("\n")}
      const struct root_lean { void *const *maker; unsigned long *home; } root_leans[] = { #{@leans.map { |name, home| "{&#{Answer.label(name)}, &#{home}}, " }.join}{0, 0} };
      void *const *const root_whole[] = { #{[*@whole.map { |name| "&#{Answer.label(name)}" }, 0].join(", ")} };
      #{@standers.map { |label, _| "extern unsigned long *const #{label};" }.join("\n")}
      #{@types.map { |label| "extern const void *const #{label}[];" }.join("\n")}
      const void *const *const root_types[] = { #{[*@types, 0].join(", ")} };
      const struct root_stander { unsigned long *const *place; const char *name; } root_standers[] = { #{@standers.map { |label, name| "{&#{label}, \"#{name}\"}, " }.join}{0, 0} };
      void *const *const root_turned[] = { #{[*turns.map { |name| "&#{name}" }, 0].join(", ")} };
      void *const *const root_parted[] = { #{[*parts.map { |name| "&#{name}" }, 0].join(", ")} };
      void *const *const root_lacks[] = { #{[*lacks.map { |name| "&#{name}" }, 0].join(", ")} };
      const char *const root_waits[] = { #{@picoruby.waits(@sides.here(@sides.far).select { |piece| piece.name == "parted" }.filter_map { |piece| lone(piece)&.called }).flatten.map { |word| "#{word.dump}, " }.join}0 };
      const char *const root_yielded[] = { #{ceded.names.map { |name| "#{name.dump}, ".gsub("\\$", "$") }.join}0 };
      const struct root_class { unsigned long *place; const char *name; } root_classes[] = { #{kept.map { |name| "{&#{name}, #{named[name].dump}}" }.join(", ")}, {0, 0} };
    C
    system("gcc", "-w", "-fno-builtin", "-fPIC", "-c", "-o", place("ends.o"), "#{place("ends.o")}.c", exception: true)
  end
end

