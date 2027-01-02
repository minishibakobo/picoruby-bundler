require "fileutils"
require_relative "maker"
require_relative "answer"
require_relative "begun"
require_relative "casts"
require_relative "caught"
require_relative "region"
require_relative "indexed"
require_relative "marks"
require_relative "titles"
require_relative "twin"
require_relative "specials"
require_relative "unread"
require_relative "start"
require_relative "ceded"
require_relative "reach"
require_relative "idle"
require_relative "reads"
require_relative "crew"
require_relative "entry"
require_relative "half"
require_relative "frameless"
require_relative "native"
require_relative "passing"
require_relative "settled"
require_relative "through"
require_relative "attribute"
require_relative "missed"
require_relative "unit"

class Core
  SIZED = "root_sized_"
  LACK = "root_lacks_"
  MAKE = "root_making_"
  TURN = "root_turned_"
  PART = "root_parted_"
  TELL = "root_telling_"
  PAIR = "root_pairing_"
  FIXED = File.expand_path("../../fixed", __dir__)
  OBJECTS = %w[cruby.o ordinary.o picoruby.o].freeze
  PRELUDE = File.join(FIXED, "window.h")
  ENTRY = /,\s*\(*\s*([A-Za-z_]\w*)\s*\)*\s*,\s*\(*\s*(-?\d+)\s*\)*\s*\)/
  IDLE = /\A[^{(]*\bvoid\s+\w+\s*\([^{}]*\)\s*\{[\s;]*\}\s*\z/
  HOME = /\(\s*(\w+)[\s)]*,\s*\(*\s*(?:\w+\s*\(+\s*)?(?:"[^"]*"|\w+)[\s)]*,\s*\(*\s*([A-Za-z_]\w*)[\s)]*,\s*\(*\s*-?\d+\s*\)/
  WRAPPED = /\brb_data_typed_object_\w+\s*\(\s*\(*(rb_c\w+)[^;]*?&[\s(]*(\w+)/
  CLASS = /\b(\w+)\s*=\s*\(*\w+\s*\([^;"]*"\w+"[\s)]*,\s*\(*\s*([A-Za-z_]\w*)[\s)]*[,;]/
  MAKER = /\brb_define_alloc_func\s*\(\s*\w+\s*,\s*(\w+)\s*\)/
  ALIAS = /__attribute__\s*\(\(\s*(?:__)?alias(?:__)?\s*\(\s*"(\w+)"\s*\)\s*\)\)/
  NAMED = /,\s*(?:\w+\s*)?\(*\s*"((?:[^"\\]|\\.)+)"\s*\)*\s*,\s*\(*\s*(\w+)\s*\)*\s*,\s*\(*\s*\d+\s*\)/
  START = /\A\s*(?:static\s+)?void\s+\w+\s*\(\s*void\s*\)\s*\{/

  def initialize(cruby, picoruby, work)
    @cruby, @picoruby, @work = cruby, picoruby, work
    FileUtils.mkdir_p(@work)
  end

  def write(path) = join(*converted, path)

  def converted
    given = names_given.to_h { |name| [name, true] }
    units = Crew.map(@cruby.files) { |object, file| [object, Unit.preprocess(file, flags)] }
    machine, kept = units.partition { |_, unit| unit.pieces.any? { |piece| @cruby.machine?(piece.origin) } }
    @native = Native.new(units.map(&:last), machine.map(&:last), @cruby.root)
    units = kept
    strange = Core.inner.reject { |tag, member| units.any? { |_, unit| unit.functions.any? { |piece| Core.apart(piece.text, [[tag, member]]) != piece.text } } }
    abort("CRuby no longer asks where the content inside an object begins: #{strange.map { |pair| pair.join(".") }.join(", ")}") if strange.any?
    Rules.build(@work)
    Start.add(units)
    (@begun = Begun.new(units, machine)).open
    @native.order = [*@begun.first, *@begun.later]
    shapes = Unit.preprocess(File.join(FIXED, "shapes.c"), flags)
    Indexed.new(units.map(&:last), machine.map(&:last)) { |kind, text| Answer.seen(Answer.shapes(shapes), kind, text) }
    tags = @tags = Casts.tags(units.map(&:last), base, made: true)
    Reads.new([*units, *machine].map(&:last), tags - Core.opened)
    Idle.new([*units, *machine].map(&:last))
    world = World.new(units.map(&:last), machine.map(&:last), @cruby.root, Marks.new(units.map(&:last), machine.map(&:last)) { |piece| World.brief?(piece) && Answer.plain(piece.text).match?(World::RECORD) })
    world.titles = Titles.new([*units, *machine].map(&:last)) { |kind, text| Answer.seen(Answer.shapes(shapes), kind, text) }.list
    @half = Half.new([*units, *machine].map(&:last), given, world.tags, world.types)
    @noted = Casts.tags(units.map(&:last), @half.narrowed)
    units.each { |_, unit| @half.lend(unit) }
    units.each { |_, unit| @half.divide(unit) }
    units += machine.select { |_, unit| world.keeper?(unit) }.map { |object, unit| [object, world.pare(unit, given) { |kind, text| Answer.seen(Answer.shapes(shapes), kind, text) }] }
    first = units.max_by { |object, unit| [unit.functions.count { |piece| shared?(piece) }, object] }
    common = first.last.functions.select { |piece| shared?(piece) }
    before = common.map(&:text)
    done = convert(*first, tags, world)
    known = before.zip(common).to_h
    rest = Crew.map(units.reject { |entry| entry.equal?(first) }) { |object, unit| [object, convert(object, unit, tags, world, known)] }.to_h
    [units.map { |entry| entry.equal?(first) ? [entry.first, done] : [entry.first, rest.fetch(entry.first)] }, world]
  end

  def join(units, world, path)
    @titles = world.titles
    lost = symbols(units.map(&:first), "U") - symbols(units.map(&:first), "TDBRVWCi")
    @offered = offered(units) - symbols(units.map(&:first), "TDBRVWCi") - names_given - lost
    lost += @offered
    world.find(units.map(&:last), missing(lost))
    given = names_given
    excess = (yielded(units, given, lost) - Core.seated(%w[cruby ordinary].map { |name| File.join(FIXED, "#{name}.c") }, File.join(FIXED, "seam.h"), flags)).sort
    abort("fixed/ writes what the source of CRuby yields: #{excess.join(" ")}") if excess.any?
    @done = true
    FileUtils.mkdir_p(File.join(@work, "done"))
    agree(lost - given)
    owners = units.flat_map { |_, unit| entries(unit) }.to_h
    @owners = owners
    makers = units.flat_map { |_, unit| unit.functions.flat_map { |piece| piece.text.scan(MAKER).flatten } }.uniq
    given_names = given.to_h { |name| [name, true] }
    answer = Answer.new(units.map(&:last), owners, makers, Core.opened, @tags - closed - [base], Unit.preprocess(File.join(FIXED, "shapes.c"), flags), given_names, @native.methods, @picoruby.maker.named.keys.map { |name| "rb_c#{name}" }, world.marks)
    @standers = standers(units, answer.standers)
    @types = types(units, answer.types)
    pass(units, answer)
    @facts = answer.facts
    @pairers = answer.pairers
    left = world.marks.left(@pairers)
    abort("no rule carries a mark of a block: #{left.join(", ")}") if left.any?
    @allocating = answer.allocating
    @inner = answer.inner
    answer.homes = @picoruby.maker.made.first.map { |name| name.delete_suffix("_class") }
    world.entry = Entry.new(units.map(&:last), world.told, given_names, world.tags, world.types) { |kind, text| answer.seen(kind, text) }.text
    world.context = @native.context
    world.caught = Caught.new(world.brief, given_names, lost) { |kind, text| answer.seen(kind, text) }.text
    world.spread = spread(world.brief, lost, answer.likes.fetch("like_sent")) { |kind, text| answer.seen(kind, text) }
    world.twins = Twin.new(world.brief, given_names, lost, world.entered, answer.checks) { |kind, text| answer.seen(kind, text) }.text
    world.shown = @offered.filter_map { |name| world.brief[name]&.[](/\A[^{]*/)&.then { |head| "#{head.strip} __attribute__((visibility(\"default\")));" } }.join("\n")
    world.relays = relays(units, world, given, [world.caught, world.twins, world.spread].join("\n"))
    made = Core.made([world.caught, world.twins, world.spread, world.relays].join("\n"))
    functions = units.flat_map { |object, unit| unit.functions.select(&:source).map { |piece| [object, piece.name, piece.source] } }
    final = units.flat_map { |_, unit| unit.pieces.filter_map { |piece| piece.name if %i[prototype function].include?(piece.kind) && (piece.source || piece.text)[/\A[^{;]*/].match?(/\b_*[Nn]oreturn_*\b/) } }.uniq
    side = File.read(File.join(FIXED, "cruby.c"))
    asked = side.scan(/\bmade = (\w+)\(/).flatten.uniq
    keeps = side.scan(/^VALUE (\w+)\(VALUE \w+, ID \w+[^)]*\)\s*\{[^\n]*\bside_variable/).flatten
    keeps |= side.scan(/^VALUE (\w+)\(VALUE (\w+), ID (\w+)\) \{ return (\w+)\(\2, \3\);/).filter_map { |name, _, _, inner| name if keeps.include?(inner) }
    looks = side.scan(/^VALUE (\w+)\(VALUE \w+, ID \w+\) \{ return in\(side_variable\(/).flatten
    looks |= side.scan(/^VALUE (\w+)\(VALUE (\w+), ID (\w+)\) \{ return (\w+)\(\2, \3\);/).filter_map { |name, _, _, inner| name if looks.include?(inner) }
    abort("fixed/cruby.c: nothing there looks for an instance variable") if looks.empty?
    gone = units.flat_map { |object, unit| unit.functions.select { |piece| piece.source && blank?(piece) && !@facts[piece.name]&.whole }.flat_map { |piece| [[object, piece.name], (piece.name unless piece.source.match?(/\A[^{]*\bstatic\b/))].compact } }
    unread = Unread.new(side)
    away = [*missing(lost - given - made), *gone, *instants(units), *barren(units, final)].to_h { |name| [name, true] }
    wrapped = units.flat_map { |_, unit| unit.functions.filter_map { |piece| [piece.name, true] if piece.source && piece.text.include?("root_half_begin(") } }.to_h
    reach = Reach.new(functions, final, owners, @tags - Core.opened - [base], asked, keeps, given_names.merge(wrapped), away, @facts.select { |_, fact| fact.whole || fact.methods.empty? })
    sources = units.flat_map { |_, unit| unit.functions.filter_map(&:source) }
    reach.place(sources.flat_map { |source| source.scan(HOME) }.group_by(&:last).transform_values { |list| list.map(&:first).uniq }, sources.flat_map { |source| source.scan(CLASS) }.to_h)
    reach.begins = units.flat_map { |_, unit| unit.functions.flat_map { |piece| piece.source.to_s.scan(/"initialize"[\s)]*,\s*\(?(\w+)/).flatten } }.uniq
    pieces = units.flat_map { |object, unit| unit.functions.select(&:source).map { |piece| [[object, piece.name], piece] } }.to_h
    reach.owned(@picoruby.maker.made.first.map { |name| name.delete_suffix("_class") }) { |key, place| pieces[key] && answer.unwraps?(pieces[key], place) }
    through(units, reach, sources, pieces)
    @types |= wrapped_types(units)
    bare(units, world)
    @native.shut = @native.methods.flat_map(&:bodies).uniq.select { |name| pieces.keys.any? { |key| key.last == name && reach.never?(key) } }
    @shut = reach.shut
    @whole = whole(units, reach)
    tag, members = running(units)
    @runners = members ? units.flat_map { |_, unit| unit.functions.filter_map { |piece| piece.name if piece.source && owners[piece.name] && answer.runner?(piece, members) } }.uniq.select { |name| pieces.keys.count { |_, other| other == name } == 1 }.sort : []
    units.each { |object, unit| unit.functions.each { |piece| @shut[[object, piece.name]] = :fails if piece.source && (answer.standing?(piece) || answer.reads?(piece) || (owners[piece.name] && (answer.waits?(piece) || unread.asked?(piece.source))) || reach.lost?([object, piece.name]) || reach.vain?([object, piece.name]) ||  (answer.hands[piece.name] && !@whole.include?(answer.hands[piece.name]))) } }
    units.each { |object, unit| unit.functions.each { |piece| @shut[[object, piece.name]] = :opens if piece.source && answer.twice.include?(piece.name) } }
    @reads = units.flat_map { |object, unit| unit.functions.filter_map { |piece| [object, unit] if @shut[[object, piece.name]] && !blank?(piece) } }.uniq(&:first)
    @reads = Crew.map(@reads) { |object, unit| Attribute.new(unit, unit.functions.filter_map { |piece| piece.name if owners[piece.name] && @shut[[object, piece.name]] && !blank?(piece) }, looks).reads.map { |name, list| [[object, name], list] } }.flatten(1).to_h
    @native.works = @native.methods.flat_map(&:bodies).uniq.select { |name| pieces.keys.select { |key| key.last == name }.then { |keys| keys.any? && keys.all? { |key| !@shut[key] && reach.works?(key) && !reach.strays?(key, Native::SELF) && !(members && reach.runs?(key, tag, members)) } } }
    world.locks = answer.locks
    world.specials = Specials.new(world.brief, @picoruby.compilers, functions.reject { |_, _, source| source.match?(/\A[^{]*\bstatic\b/) }.to_h { |_, name, source| [name, Unit.unadorned(source[/\A[^{]*/]).strip] }).text
    units = Crew.map(units) { |object, unit| [object, finish(object, unit, given, owners)] }
    link(units, world, path)
  end

  def flags = [*@cruby.flags, "-I#{FIXED}", "-include", PRELUDE]

  def fixed
    %w[cruby ordinary].each { |name| system(*flags, *%w[-w -g -O1 -fPIC -c -o], place("#{name}.o"), File.join(FIXED, "#{name}.c"), *anywhere, chdir: @work, exception: true) }
    places, types = @picoruby.maker.made
    File.write(place("made.h"), "#define MADE_PLACES #{places.map { |name| "offsetof(mrb_state, #{name})" }.join(", ")}\n#define MADE_TYPES #{types.join(", ")}\n#define MADE_LITERALS #{@picoruby.opcodes.literals.map { |steps| [*steps.map { |op, at, name, may| "{#{op}, #{at}, #{name ? name.dump : 0}, #{may ? 1 : 0}}" }, "{-1, 0, 0, 0}"].join(", ") }.join(", ")}\n#define MADE_ENDS(op) (#{@picoruby.opcodes.ends.map { |op| "(op) == #{op}" }.join(" || ")})\n")
    system(*@picoruby.flags, "-I#{FIXED}", "-include", place("made.h"), *%w[-w -g -O1 -fPIC -c -o], place("picoruby.o"), File.join(FIXED, "picoruby.c"), *anywhere, chdir: @work, exception: true)
  end

  def anywhere = { FIXED => "fixed", @work => "." }.map { |place, name| "-ffile-prefix-map=#{place}=#{name}" }

  def names_given
    fixed
    @asked = symbols(%w[picoruby.o], "U")
    @sought = symbols(%w[cruby.o ordinary.o], "U")
    symbols(OBJECTS, "TDBRC")
  end

  def self.base = File.read(PRELUDE)[/^struct (\w+);/, 1]

  def self.opened = @opened ||= File.read(File.join(FIXED, "cruby.c")).scan(/\bstruct\s+(R[A-Z]\w+)\s*\*/).flatten.uniq - [base]

  def self.seated(files, seam, flags)
    doors = File.read(seam).gsub(/^\s*#(?:[^\n]*\\\n)*[^\n]*/, "").scan(/\b(\w+)\s*\([^;{}]*\)[^;{}]*;/).flatten
    files.flat_map do |file|
      uses = Syntax.file(file, flags).to_h { |tree| [tree.name, [tree.node["storageClass"] == "static", tree.body.all.select { |part| part.kind == "DeclRefExpr" }.map(&:name).uniq]] }
      asks = {}
      loop do
        more = uses.reject { |name, (_, words)| asks[name] || words.none? { |word| doors.include?(word) || (asks[word] && uses[word].first) } }
        break asks.keys if more.empty?

        more.each_key { |name| asks[name] = true }
      end
    end
  end

  def self.closed = @closed ||= File.read(File.join(FIXED, "closed.h")).scan(/^struct (\w+);/).flatten

  def self.shut(piece, tags)
    piece.source ||= piece.text if %i[tag type].include?(piece.kind)
    if piece.kind == :tag then piece.text = ["struct #{piece.name};", (piece.text.sub(/\bstruct\b(.*?)\b#{piece.name}\b/m) { "struct#{$1}#{SIZED}#{piece.name}" } if closed.include?(piece.name))].compact.join("\n") if tags.include?(piece.name)
    elsif piece.kind == :type && piece.text =~ /\Atypedef\s+struct\s+(\w+)\s*\{/ && tags.include?($1) then piece.text = "typedef struct #{$1} #{piece.name};"
    end
  end

  def self.made(text) = Unit.new(text).functions.reject { |piece| piece.text.match?(/\A[^{]*\bstatic\b/) }.map(&:name)

  def self.sized(text) = text.gsub(/\b(?:sizeof|__builtin_offsetof)\s*\(\s*struct\s+(?=(?:#{closed.join("|")})\b(?!\s*\*))/) { |head| head + SIZED }

  def self.inner = @inner ||= File.read(File.join(FIXED, "cruby.c")).scan(/\bAPART\(struct (\w+), ([\w.]+)\)/).uniq

  def self.apart(text, places = inner) = places.inject(text) { |made, (tag, member)| made.gsub(/\b__builtin_offsetof\s*\(\s*struct\s+#{tag}\s*,\s*#{member.split(".").join('\s*\.\s*')}\s*\)/, "ROOT_APART") }

  def self.open(piece, casts)
    values = piece.text.scan(/\bVALUE\s+(\w+)/).to_h { |name,| [name, true] }
    piece.state.each do |part|
      next if part.text.match?(/\A\s*case\b/) || !part.text.include?(")")

      part.text = casts.rewrite(part.text, values)
    end
  end

  def texts = @native.texts

  attr_reader :half, :asked, :noted

  private

  def base = Core.base

  def closed = Core.closed

  def shared?(piece) = piece.origin.to_s.end_with?(".h") && piece.origin != PRELUDE

  def opaque(unit, tags)
    texts = unit.pieces.select { |piece| %i[tag type].include?(piece.kind) }.map(&:text)
    full = texts.flat_map { |text| [text[/\bstruct\s+(?:__attribute__\s*\(\(.*?\)\)\s*)?(\w+)\s*\{/m, 1], (text[/\}\s*(\w+)\s*;\s*\z/, 1] if text.match?(/\A(?:__extension__\s*)?typedef\b/))] }.compact
    full |= texts.filter_map { |text| $2 if text =~ /\Atypedef\s+(?:const\s+)?struct\s+(\w+)\s+(\w+)\s*;\z/ && full.include?($1) }
    tags - full
  end

  APART = /\b(?:_Thread_local|__thread)\b\s*|__attribute__\s*\(\(tls_model\("[^"]*"\)\)\)\s*/

  def convert(object, unit, tags, world, known = {})
    casts = Casts.new(tags - closed, @noted, opaque(unit, tags), Casts.heads(unit, Core.base))
    unit.pieces.each { |piece| @half.narrow(piece) if piece.kind == :tag }
    outside = unit.pieces.select { |piece| %i[prototype variable].include?(piece.kind) && piece.text.include?("(") && piece.origin.to_s.start_with?("/") && !piece.origin.start_with?(@cruby.root) }.to_h { |piece| [piece.text[/(\w+)\s*\(/, 1], true] }
    inside = unit.functions.to_h { |piece| [piece.name, true] }
    frameless = Frameless.new([*world.shut, *world.types.filter_map { |name, tag| name if world.shut.include?(tag) }])
    idle = unit.functions.select { |piece| piece.text.match?(IDLE) }.map(&:name)
    idle = /(?<=[;{}])(\s*)(?:#{idle.join("|")})\s*\((?:[\w\s,.&*]|->|\w+\s*\(\s*\))*\)\s*;/ if idle.any?
    unit.pieces.each do |piece|
      next unit.drop(piece) if @cruby.replaced?(piece.origin) && piece.kind != :pragma

      piece.text = piece.text.gsub(APART, "") if piece.text.match?(APART)
      Core.shut(piece, [*closed, *world.shut])
      next unless piece.kind == :function

      if shared?(piece) && (same = known[piece.text])
        piece.text, piece.kind, piece.state, piece.source = same.text, same.kind, Marshal.load(Marshal.dump(same.state)), same.source
        next
      end
      piece.text = piece.text.gsub(idle) { "#{$1};" } if idle.is_a?(Regexp)
      piece.text = Core.apart(Core.sized(frameless.fold(piece.text)))
      turn(piece)
      unit.segment(piece)
      Core.open(piece, casts) unless piece.origin == PRELUDE
      piece.state.each_with_index do |part, line|
        next unless line.positive? && handed?(part.text, outside, inside, world)
      
        told = part.text[/\A\s*(?:int\s+)?\w+\s*=/]
        told ? part.text = "#{told} 0;" : unit.damage(piece, line)
      end
      guard(piece) if start?(piece) || unit.guided&.include?(piece.name)
      unit.assemble(piece)
    end
    unit.trim(flags_plain)
    unit.whole { |piece| start?(piece) }
    unit.soften
    unit.trim(flags_plain)
    save(object, unit)
    unit
  end

  def handed?(text, outside, inside, world)
    return false unless text.match?(world.bearing)

    name, list = text.match(/\b(\w+)\s*\((.*)\)/m)&.captures
    name && outside[name] && list.match?(world.bearing) && list.split(",").any? { |item| inside[item.strip] }
  end

  def flags_plain = @cruby.flags

  def turn(piece)
    piece.text = Region.turned(piece.text.gsub(ALIAS) { "/* */" })
  end

  def start?(piece) = piece.text.match?(START) && piece.text.include?("\"")

  def guard(piece)
    depth = 0
    fresh = true
    piece.state.each_with_index do |part, index|
      next if index.zero?

      text = part.text.strip
      plain = fresh
      depth += 1 if text == "{" || text.end_with?("{")
      depth -= 1 if text == "}"
      fresh = text.match?(/[;{}]\z/)
      next unless depth.positive? && plain && text.end_with?(";") && text != ";" && !text.match?(/\A(?:return|goto|break|continue)\b/)

      part.guard = true
    end
  end

  def yielded(units, given, lost)
    public = units.flat_map { |_, unit| unit.pieces.select { |piece| piece.kind == :prototype && piece.origin.to_s.include?("/include/") }.map(&:name) }.to_h { |name| [name, true] }
    uses = Crew.map(units) { |_, unit| unit.functions.map { |piece| [piece.name, piece.text.match?(/\A[^{]*\bstatic\b/), piece.text.include?("absent("), piece.text.scan(/[A-Za-z_]\w*/).uniq] } }
    known = uses.flatten(1).to_h { |name, *| [name, true] }
    uses.each { |list| list.each { |entry| entry[3].select! { |word| known[word] || lost.include?(word) } } }
    outer = lost.to_h { |name| [name, true] }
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

  def finish(object, unit, given, owners)
    given = given.to_h { |name| [name, true] }
    unit.pieces.each { |piece| show(piece) if %i[function prototype].include?(piece.kind) && @sought.include?(piece.name) }
    unit.pieces.each { |piece| extern(piece) if %i[function prototype].include?(piece.kind) && given[piece.name] && piece.origin != PRELUDE }
    lend(unit, owners)
    answer(unit)
    inside(unit)
    ruled = unit.functions.select { |piece| (fact = @facts[piece.name]) && piece.text.include?(fact.text) }.to_h { |piece| [piece.name, true] }
    literal(unit, given)
    own(object, unit, owners)
    lack(object, unit, owners)
    make(object, unit, owners)
    unit.trim(flags_plain)
    kept = unit.functions.to_h { |piece| [piece.name, piece] }
    @facts.each_value { |fact| warn("the rule for #{fact.name} in #{object} does not compile") if ruled[fact.name] && !kept[fact.name]&.text.to_s.include?(fact.text) }
    save(object, unit)
    unit
  end

  def blank?(piece) = piece.text.match?(/\A[^{]*\{\s*absent\("/)

  def missing(names)
    File.write("#{place("asked.o")}.c", "#{names.map { |name| "extern void #{name}(void);\n" }.join}void *const root_asked_for[] = { #{names.map { |name| "(void *)#{name}, " }.join}0 };\n")
    system("gcc", "-w", "-fno-builtin", "-fPIC", "-c", "-o", place("asked.o"), "#{place("asked.o")}.c", exception: true)
    _, error, = Open3.capture3("gcc", "-shared", "-Wl,-z,defs", "-o", File::NULL, *%w[asked.o agreed.o].map { |name| place(name) }.select { |file| File.file?(file) }, *@cruby.libraries)
    error.b.scan(/undefined reference to `(\w+)'/).flatten.uniq & names
  end

  def offered(units)
    units.flat_map { |_, unit| unit.pieces.select { |piece| piece.kind == :prototype && piece.origin.to_s.start_with?(File.join(@cruby.root, "include", "")) && !piece.text.match?(/\bstatic\b/) }.map(&:name) - unit.functions.map(&:name) }.uniq
  end

  PLAIN = /\A(?:__builtin_\w+|if|while|for|switch|return|sizeof)\z/

  def relays(units, world, given, made)
    ready = [*given, *symbols(units.map(&:first), "T"), *made.scan(/\b(\w+)\s*\([^{};]*\)\s*\{/).flatten]
    inline = units.flat_map { |_, unit| unit.functions.select { |piece| piece.origin.to_s.include?("/include/") }.map(&:name) }.uniq
    known = (offered(units) & ready | inline).to_h { |name| [name, true] }
    (@offered - ready).filter_map do |name|
      text = world.brief[name] or next
      next if text.include?("->") || text.match?(world.bearing)

      asked = Answer.calls(text[/\{.*/m]).map(&:first).reject { |inner| inner.match?(PLAIN) }
      text if asked.any? && asked.all? { |inner| known[inner] }
    end.join("\n")
  end

  def spread(brief, lost, sent)
    brief.filter_map do |name, text|
      own, *rest = Answer.parameters(text).map(&:first)
      if lost.include?(name) && Answer.parameters(text).map { |word, kind| kind.sub(/\b#{word}\b\s*\z/, "").strip } == sent
        next "extern VALUE root_sent(#{sent.join(", ")}); #{text[/\A[^{]*/]}{ return root_sent(#{[own, *rest].join(", ")}); }"
      end
      inner = brief[text[/\{\s*return\s+(\w+)\s*\([^;]*,\s*#{own}\s*\)\s*;\s*\}\s*\z/, 1]] if own && rest.empty? && lost.include?(name)
      "extern VALUE root_spread(VALUE); #{text[/\A[^{]*/]}{ return root_spread(#{own}); }" if inner && yield("part_forced", inner)
    end.join("\n")
  end

  def label(mark, object, name) = "#{mark}#{object.gsub(/\W/, "_")}_#{name}"

  def lack(object, unit, owners)
    bare = unit.functions.select { |piece| blank?(piece) }.map(&:name)
    texts = unit.functions.select(&:source).to_h { |piece| [piece.name, Answer.calls(piece.source[/\{.*/m])] }
    unit.functions.select { |piece| owners[piece.name] && piece.source }.each do |piece|
      seen = [piece.name]
      seen.each { |name| seen.concat(texts.fetch(name).map(&:first).select { |other| texts[other] && !owners[other] } - seen) }
      teller, = seen.flat_map { |name| texts[name] }.find { |name, given| @pairers.include?(name) && given.all?(&:empty?) }
      next unless teller

      name = label(PAIR, object, piece.name)
      unit.pieces << Unit::Piece.new("void *const #{name}[] = { (void *)#{piece.name}, (void *)#{teller} };", :variable, name, piece.origin)
    end
    unit.functions.select { |piece| owners[piece.name] && (@shut[[object, piece.name]] || bare.include?(piece.name)) }.each do |piece|
      marks = [{ opens: TURN, strands: PART }[@shut[[object, piece.name]]], (TELL if @reads[[object, piece.name]])].compact
      marks = [LACK] if marks.empty? || !piece.text.include?("root_owned((void *)#{piece.name},")
      marks.each { |mark| unit.pieces << Unit::Piece.new("void *const #{label(mark, object, piece.name)} = (void *)#{piece.name};", :variable, label(mark, object, piece.name), piece.origin) }
    end
  end

  def make(object, unit, owners)
    sources = unit.functions.select(&:source).to_h { |piece| [piece.name, piece.source[/\{.*/m].to_s] }
    firsts = unit.functions.select(&:source).to_h { |piece| [piece.name, Answer.parameters(piece.source).map(&:first).first] }
    makers = unit.pieces.filter_map { |piece| piece.name if piece.kind == :prototype && piece.text.match?(/\bVALUE\s+#{piece.name}\s*\(\s*VALUE\b[^;]*\brb_data_type_t\b/) }
    asked = ->(source) { source.scan(/\b(?:#{makers.join("|")})\s*\(\s*(\w+)/).flatten }
    return if makers.empty?

    while (more = sources.keys.select { |name| firsts[name] && !makers.include?(name) && asked[sources[name]].include?(firsts[name]) }).any?
      makers |= more
    end
    places = unit.pieces.filter_map { |piece| piece.name if piece.kind == :variable && piece.text.match?(/\A\s*(?:extern\s+|static\s+)*(?:const\s+)?VALUE\s+\w+\s*;/) }
    wanted = sources.transform_values { |source| asked[source] & places }
    calls = sources.transform_values { |source| source.scan(/\b(\w+)\s*\(/).flatten & sources.keys }
    loop do
      size = wanted.sum { |_, list| list.size }
      wanted.each_key { |name| wanted[name] |= calls[name].flat_map { |other| wanted[other] } }
      break if wanted.sum { |_, list| list.size } == size
    end
    wanted.each do |name, list|
      next if list.empty? || !owners[name]

      unit.pieces << Unit::Piece.new("void *const #{label(MAKE, object, name)}[] = { (void *)#{name}, #{list.map { |place| "(void *)&#{place}, " }.join}0 };", :variable, label(MAKE, object, name), unit.pieces.find { |piece| piece.name == name }.origin)
    end
  end

  def show(piece)
    head, rest = piece.text.match(/\A([^{;]*)(.*)\z/m).captures
    piece.text = "#{Unit.without(head, %w[static])}#{rest}"
    piece.state.first.text = piece.state.first.plain = Unit.without(piece.state.first.text, %w[static]) if piece.state.is_a?(Array)
  end

  def extern(piece)
    head = piece.text[/\A[^{;]*/].gsub(/\[\[.*?\]\]/, " ").then { |text| Unit.without(text, %w[static inline __inline __inline__ extern]) }
    piece.kind = :prototype
    piece.state = nil
    piece.text = Unit.unadorned("extern #{head};", %w[always_inline artificial gnu_inline])
  end

  def entries(unit) = unit.functions.flat_map { |piece| piece.text.scan(ENTRY).map { |name, count| [name, count.to_i] } }

  def lend(unit, owners)
    known = unit.functions.select { |piece| piece.state.is_a?(Array) && piece.source }.to_h { |piece| [piece.name, piece] }
    known.each_value do |piece|
      count = owners[piece.name] or next
      name, list = lone(piece)
      names = parameters(piece.source[/\A[^{]*/]) or next
      given = count == -1 ? names.first(2) : names.drop(1)
      next unless known[name] && !owners[name] && Answer.split(list) == given && names.size == given.size + 1

      lent(known[name], piece.name, given.each_index.to_a, count == -1, unit)
      inner, more = lone(known[name])
      next unless inner && count != -1 && known[inner] && !owners[inner]

      own = parameters(known[name].source[/\A[^{]*/])
      places = own&.map { |word| Answer.split(more).index { |item| item.match?(/\b#{word}\b/) } }
      types = kinds(known[inner].source)
      next if places.nil? || places.include?(nil) || types.each_with_index.any? { |type, index| type.match?(/\bVALUE\b/) && !places.include?(index) }

      lent(known[inner], piece.name, places, false, unit)
      told(known, known[inner], piece.name, parameters(known[inner].source[/\A[^{]*/]).values_at(*places), unit)
    end
  end

  def literal(unit, given)
    known = unit.functions.to_h { |piece| [piece.name, piece] }
    found = unit.pieces.select { |piece| given[piece.name] && piece.source }.filter_map do |piece|
      name, list = lone(piece)
      inner = known[name] or next
      own, all, values = Answer.parameters(piece.source).map(&:first), Answer.parameters(inner.source || "").map(&:first), Answer.split(list)
      next unless own.any? && inner.state.is_a?(Array) && inner.state[1].text.strip == "{" && values.first(own.size) == own && values.size > own.size && values.size == all.size
      next unless values.drop(own.size).all? { |value| value.match?(/\A[()\s\w-]*\d[()\s]*\z/) }

      [inner, "if (#{all.zip(values).drop(own.size).map { |name, value| "#{name} == (#{value})" }.join(" && ")}) return #{piece.name}(#{all.first(own.size).join(", ")});", piece]
    end
    found.group_by(&:first).each do |inner, list|
      heads = list.map { |_, _, piece| "#{piece.source[/\A[^{]*/]};" }
      inner.state[1].text = "{ #{list.map { |entry| entry[1] }.join(" ")}"
      unit.assemble(inner)
      place = unit.pieces.index(inner)
      unit.pieces.insert(place, *heads.map { |text| Unit::Piece.new(text, :prototype, nil, inner.origin) })
    end
  end

  def pass(units, answer)
    near = units.flat_map { |_, unit| unit.functions.filter_map { |piece| [answer.body(piece), unit, piece.origin] if piece.source && @owners[piece.name] } }
    bits = Passing.bit(near.map(&:first))
    abort("the source of CRuby does not show one mark of a Hash that holds keywords: #{bits.join(" ")}") if bits.size != 1

    _, unit, origin = near.find { |body, _, _| body.include?(bits.first) }
    unit.pieces << Unit::Piece.new("const unsigned long root_passed = #{bits.first};", :variable, "root_passed", origin)
  end

  def standers(units, names)
    found = units.flat_map do |_, unit|
      unit.functions.flat_map do |piece|
        piece.source.to_s.scan(/\(\s*\(?(\w+)\)?\s*,\s*(?:\w+\s*)?\(*\s*"(\w+)"\s*\)*\s*,\s*\(?(\w+)\)?\s*,\s*\(?\s*0\s*\)?\s*\)/).filter_map { |home, name, body| [home, name, unit, piece.origin] if names.include?(body) }
      end
    end
    found.uniq(&:first).map do |home, name, unit, origin|
      label = "root_stands_#{home}"
      unit.pieces << Unit::Piece.new("unsigned long *const #{label} = (unsigned long *)&#{home};", :variable, label, origin)
      [label, name]
    end
  end

  def types(units, list)
    units.flat_map do |_, unit|
      unit.functions.flat_map do |piece|
        piece.source.to_s.scan(/\brb_define_alloc_func\s*\(\s*(\w+)\s*,\s*(\w+)\s*\)/).filter_map do |home, maker|
          type = list.assoc(maker)&.last or next
          next unless unit.pieces.any? { |item| item.kind == :variable && item.name == type } && units.any? { |_, other| other.pieces.any? { |item| item.kind == :variable && item.text[/\A[^={]*/].match?(/\b#{home}\b/) } }

          label = "root_typed_#{type}"
          unit.pieces << Unit::Piece.new("const void *const #{label}[] = { &#{type}, &#{home} };", :variable, label, piece.origin)
          label
        end
      end
    end.uniq
  end

  def barren(units, final)
    pieces = units.flat_map { |object, unit| unit.functions.select(&:source).map { |piece| [object, piece] } }
    stops = final.to_h { |name| [name, true] }
    never = pieces.filter_map { |_, piece| [piece.name, true] if stops[piece.source[/\A[^{]*\{\s*(\w+)\s*\(/, 1]] }.to_h
    homes = pieces.flat_map { |_, piece| piece.source.scan(/\brb_define_alloc_func\s*\(\s*(\w+)\s*,\s*(\w+)\s*\)/) }.select { |_, name| never[name] }.map(&:first).uniq
    makes = /\brb_data_typed_object_\w+\s*\(\s*\(*(?:#{homes.join("|")})\b/ if homes.any?
    halved = units.flat_map { |_, unit| unit.functions.filter_map { |piece| [piece.name.delete_suffix(Half::SUFFIX), true] if piece.name.end_with?(Half::SUFFIX) } }.to_h
    pieces.select { |_, piece| (makes && piece.source.match?(makes)) || (halved[piece.name] && piece.source.gsub(/\s+/, " ").match?(Reach::NEW)) }.map { |object, piece| [object, piece.name] }
  end

  def instants(units)
    fields = @picoruby.maker.named
    made = /\bstruct\s+(?:#{closed_tags.join("|")})\s*\*\s*(?:const\s+)?\(?\w+\)?\s*=\s*\(+\s*struct\s+(?:#{closed_tags.join("|")})\s*\*\s*\)[^;]*\brb_c(#{fields.keys.join("|")})\b/
    units.flat_map do |object, unit|
      unit.functions.filter_map do |piece|
        name = piece.source.to_s[made, 1] or next
        own, *more = Answer.parameters(piece.source)
        giver = @picoruby.maker.givers(@picoruby.flags)[[fields[name], own.last[/\A(.*?)\s*\b#{own.first}\z/m, 1].to_s.strip]] if own && more.empty?
        [object, piece.name] unless giver || @facts[piece.name]
      end
    end.uniq
  end

  def closed_tags = @tags - Core.opened - [base]

  def running(units)
    kind = units.flat_map { |_, unit| unit.functions }.lazy.filter_map { |piece| piece.source.to_s[/\A[^{]*\b(\w+)\s*\*\s*#{@native.context}\s*\(\s*void\s*\)/, 1] }.first or return
    pieces = units.flat_map { |_, unit| unit.pieces.select { |piece| %i[type tag].include?(piece.kind) } }
    tag = pieces.lazy.filter_map { |piece| piece.text[/\Atypedef\s+struct\s+(\w+)[^;{]*(?:\{.*\})?\s*#{kind}\s*;/m, 1] }.first
    members = pieces.lazy.filter_map { |piece| piece.text[/\bstruct\s+#{tag}\s*\{(.*)\}/m, 1] }.first.to_s.scan(/\b(?:struct\s+\w+|\w+_t)\s*\*\s*(\w+)\s*;/).flatten
    return unless tag && members.any?

    members |= units.flat_map { |_, unit| unit.functions }.filter_map { |piece| piece.source.to_s[/\A[^{]*\b(?:struct\s+#{tag}|#{kind})\s*\*\s*\w+\s*\)\s*\{[^{}]*\breturn\s+\w+\s*->\s*(\w+)\s*;\s*\}\s*\z/, 1] }
    [/\b(?:struct\s+#{tag}|#{kind})/, members]
  end

  def whole(units, reach)
    leans = Hash.new { |all, name| all[name] = [] }
    kinds = units.flat_map { |_, unit| unit.functions.flat_map { |piece| piece.source.to_s.scan(WRAPPED) } }.group_by(&:last).transform_values { |list| list.map(&:first).uniq }
    makes, works, called = {}, Hash.new { |all, name| all[name] = [] }, Hash.new { |all, name| all[name] = [] }
    tag, members = running(units)
    units.each do |object, unit|
      unit.functions.each do |piece|
        next unless piece.source

        piece.source.scan(/\brb_define_alloc_func\s*\(\s*(\w+)\s*,\s*(\w+)\s*\)/) { (makes[$2] ||= []) << $1 }
        piece.source.scan(/\b(\w+)\s*=\s*\w+\s*\([^;]*?"([A-Z]\w*)"[^;]*;/) { called[$2] |= [$1] }
        piece.source.split(";").each do |step|
          next if step.include?("_singleton_")

          home, name = step.match(/\(\s*\(?(\w+)\)?\s*,\s*(?:"[^"]*"|\w+\s*\(\s*"[^"]*"\s*\)|\w+)\s*,\s*\(?(\w+)\)?\s*,\s*\(?\s*-?\d+\s*\)?\s*\)\s*\z/)&.captures
          next unless home && @owners[name]

          works[home] << reach.works?([object, name])
          leans[home] |= reach.leans([object, name], kinds).flatten
        end
      end
    end
    places = units.flat_map { |object, unit| unit.functions.select(&:source).map { |piece| [piece.name, [object, piece.name]] } }.to_h
    @native.methods.each do |method|
      list = method.bodies.filter_map { |name| places[name] }
      called[method.home].each { |home| works[home] << list.all? { |key| reach.works?(key) && !(tag && reach.runs?(key, tag, members)) } }
    end
    found = makes.select { |name, homes| places[name] && homes.all? { |home| works[home].any? && works[home].all? } }
    @leans = found.flat_map { |name, homes| homes.flat_map { |home| leans[home] - found.values.flatten }.uniq.map { |other| [name, other] } }.sort
    found.keys.sort
  end

  def inside(unit)
    unit.functions.each do |piece|
      name = @inner[piece.name] or next
      next unless piece.state.is_a?(Array) && piece.source && piece.state[1].text.strip == "{"

      part = piece.state.drop(2).find { |item| item.text.match?(/\b#{name}\s*\(/) } or next
      part.text = part.text.sub(/\b#{name}\s*(?<round>\((?:[^()]|\g<round>)*\))/) { "(root_inner(), root_inner_end(#{$&}))" }
      piece.state[1].text = "{ extern void root_inner(void); extern unsigned long root_inner_end(unsigned long);"
      unit.assemble(piece)
    end
  end

  def wrapped_types(units)
    units.flat_map do |_, unit|
      held = unit.pieces.select { |piece| piece.kind == :variable }.to_h { |piece| [piece.name, piece] }
      made = unit.functions.flat_map { |piece| piece.source.to_s.scan(CLASS).map(&:first) }.uniq
      unit.functions.flat_map { |piece| piece.source.to_s.scan(WRAPPED) }.uniq.filter_map do |home, type|
        next unless made.include?(home) && held[home] && held[type]

        label = "root_typed_#{type}_#{home}"
        next label if held[label]

        unit.pieces << (held[label] = Unit::Piece.new("const void *const #{label}[] = { &#{type}, &#{home} };", :variable, label, held[type].origin))
        label
      end
    end.uniq
  end

  def bare(units, world)
    pieces = units.flat_map { |_, unit| unit.functions.select(&:source) }.uniq(&:name)
    heads = pieces.to_h { |piece| [piece.name, Unit.without(Unit.unadorned(piece.source[/\A[^{]*/])[/\A[^(]*/], %w[static inline extern const struct]).strip] }
    parts = pieces.select do |piece|
      own, *rest = Answer.parameters(piece.source).map(&:last)
      kind = heads[piece.name][/\A(\w+)\s*\*\s*#{piece.name}\z/, 1]
      kind && own.to_s.match?(/\AVALUE\s+\w+\z/) && rest.all? { |text| text.include?("*") } && world.state.include?(world.types.fetch(kind, kind))
    end.map(&:name)
    missed = Crew.map(units) { |_, unit| Missed.new(unit, parts).names }.flatten.uniq
    pieces.each do |piece|
      own, type = Answer.parameters(piece.source).map(&:first)
      kinds = Answer.parameters(piece.source).map(&:last)
      test = if missed.include?(piece.name) then "if (root_closed(#{own}, 0)) return 0;"
             elsif kinds.size == 2 && kinds[0].match?(/\AVALUE\b/) && kinds[1].match?(/\brb_data_type_t\b/) && heads[piece.name].match?(/\A(?:int|_Bool|bool)\s+#{piece.name}\z/) then "if (root_closed(#{own}, #{type})) return 1;"
             end or next
      @facts[piece.name] ||= Answer::Fact.new(piece.name, piece.source, "extern void *root_closed(unsigned long, const void *); #{test}", [])
    end
  end

  def through(units, reach, sources, pieces)
    told = sources.flat_map { |source| source.scan(NAMED) }.group_by(&:last).transform_values { |list| list.map(&:first).uniq }
    stuck = units.to_h { |object, unit| [unit, unit.functions.filter_map { |piece| piece.name if piece.source && told[piece.name]&.size == 1 && @owners[piece.name] && reach.stuck?([object, piece.name]) }] }
    homes = units.flat_map { |_, unit| unit.functions.filter_map { |piece| [piece.name, unit] if piece.source && !piece.source.match?(/\A[^{]*\bstatic\b/) } }.to_h
    near = Hash.new { |held, unit| held[unit] = unit.functions.filter_map { |piece| piece.name if piece.source } }.compare_by_identity
    ways = Crew.map(stuck.to_a) { |unit, names| Through.new(unit, names).ways.map { |way| [way, unit] } }.flatten(1)
    settled = Settled.new { |inner, unit| near[unit].include?(inner) ? unit : homes[inner] }
    ways.select { |way, unit| way.turns.all? { |name| settled.settles?(name, unit) } }.map(&:first).group_by(&:target).each do |target, list|
      name, more = list.map { |way| told[way.method].first }.uniq
      piece = pieces.find { |(object, other), _| other == target && reach.stuck?([object, other]) }&.last
      next if more || !piece

      way = list.first
      own, *rest = Answer.parameters(piece.source).map(&:first)
      given = way.kinds.drop(1).zip(rest).map { |kind, word| kind == "ID" ? "rb_id2sym(#{word})" : word }
      call = "root_ask(#{own}, #{name.dump}, #{given.size}, (const unsigned long[]){#{[*given, 0].join(", ")}})"
      @facts[piece.name] ||= Answer::Fact.new(piece.name, piece.source, "if (root_asks(#{own})) #{way.result == "void" ? "{ #{call}; return; }" : "return #{call};"}", [])
    end
  end

  def answer(unit)
    unit.functions.each do |piece|
      fact = @facts[piece.name] or next
      labels = fact.methods.map { |name| "extern void *const #{Answer.label(name)};" }.join(" ")
      if fact.whole && piece.source == fact.source
        piece.text = "#{piece.text[/\A[^{]*/]}{ #{labels} #{fact.text} __builtin_unreachable(); }"
        piece.state = nil
        next
      end
      next unless piece.source == fact.source && piece.state.is_a?(Array) && piece.state[1].text.strip == "{"

      piece.state[1].text = "{ #{labels} #{fact.text}"
      unit.assemble(piece)
    end
    asked = (@facts.values.flat_map(&:methods) + @allocating + @whole + @runners).uniq
    unit.functions.select { |piece| asked.include?(piece.name) && piece.source && !piece.origin.to_s.end_with?(".h") }.each do |piece|
      label = Answer.label(piece.name)
      unit.pieces << Unit::Piece.new("void *const #{label} = (void *)#{piece.name};", :variable, label, piece.origin)
    end
  end

  def told(known, piece, name, words, unit)
    found = piece.source.match(/\bint\s+(?<kept>\w+)\s*=\s*(?<name>\w+)\s*\((?<list>[^;{}]*)\)\s*;.*\breturn\s*\(*\s*\k<kept>\s*\)*\s*\?/m) or return
    asked = known[found[:name]] or return
    places = words.map { |word| Answer.split(found[:list]).index(word) }
    head = asked.state.first.text
    return if places.include?(nil) || asked.state[1].text.strip != "{" || !Unit.unadorned(head).match?(/\bint\s+#{asked.name}\s*\(/)

    names = kinds(head).map { |item| item[/(\w+)\s*(?:\[\s*\])?\s*\z/, 1] }
    asked.state[1].text = "{ if (root_lent((void *)#{name})) return root_told((void *)#{name}, #{places.size}, (const unsigned long[]){#{[*places.map { |place| names[place] }, 0].join(", ")}});"
    unit.assemble(asked)
  end

  def lone(piece)
    found = piece.source.match(/\A[^{]*\{\s*return\s+(?<name>\w+)\s*(?<round>\((?:"(?:\\.|[^"\\])*"|[^()"]|\g<round>)*\))\s*;\s*\}\s*\z/)
    [found[:name], found[:round][1..-2]] if found
  end

  def kinds(source) = Answer.split(source[/\A[^{]*/][/\((.*)\)/m, 1])

  def lent(piece, name, places, spread, unit)
    head = piece.state.first.text
    return unless Unit.unadorned(head).match?(/\bVALUE\s+#{piece.name}\s*\(/) && piece.state[1].text.strip == "{"

    names = kinds(head).reject { |item| item == "void" }.map { |item| item[/(\w+)\s*(?:\[\s*\])?\s*\z/, 1] }
    values = spread ? names.first(2) : [places.size, "(const unsigned long[]){#{[*places.map { |place| names[place] }, 0].join(", ")}}"]
    piece.state[1].text = "{ if (root_lent((void *)#{name})) return root_own((void *)#{name}, root_lent((void *)#{name}), #{values.join(", ")});"
    unit.assemble(piece)
  end

  def own(object, unit, owners)
    unit.functions.each do |piece|
      count = owners[piece.name] or next
      empty = blank?(piece)
      next if !empty && (!piece.state.is_a?(Array) || piece.state[1].text.strip != "{")

      head = empty ? piece.text[/\A[^{]*/] : piece.state.first.text
      names = parameters(head) or next
      self_name, size, values =
        if count == -1 && names.size == 3 then [names[2], names[0], names[1]]
        elsif names.size == count + 1 then [names[0], count, "(const unsigned long[]){#{[*names.drop(1), 0].join(", ")}}"]
        else next
        end
      none = @reads[[object, piece.name]].to_a.map { |asked, what| " && RB_NIL_P(#{asked}(#{self_name}, #{what}))" }.join
      given = "{ if (root_owned((void *)#{piece.name}, #{self_name})#{none}) return root_own((void *)#{piece.name}, #{self_name}, #{size}, #{values});"
      next piece.text = "#{head}#{given} absent(\"#{piece.name}\"); }" if empty

      piece.state[1].text = given
      unit.assemble(piece)
    end
  end

  def parameters(text)
    head = Unit.unadorned(text)
    return unless head.match?(/\bVALUE\s+\w+\s*\(/)

    list = head[/\w+\s*\((.*)\)\s*\z/m, 1].to_s.split(",")
    names = list.map { |item| item[/(\w+)\s*(?:\[\s*\])?\s*\z/, 1] }
    names if list.zip(names).all? { |item, name| name && item.strip != name }
  end

  def place(object, done = @done) = File.join(@work, *("done" if done), object.tr("/", "_"))

  def save(object, unit)
    File.binwrite("#{place(object)}.c", unit.text)
    compile(object)
  end

  def compile(object, *more, quiet: "-w")
    done = system(*flags_plain, *quiet, "-O1", "-fPIC", "-ftrivial-auto-var-init=zero", "-fno-strict-aliasing", "-fvisibility=hidden", "-ffunction-sections", "-fdata-sections", *more, "-c", "-o", place(object), "#{place(object)}.c")
    abort("#{object} does not compile") unless done
  end

  def symbols(objects, kinds) = `nm #{objects.map { |object| place(object) }.join(" ")}`.scan(/ ([#{kinds}]) (\w+)$/).map(&:last).uniq

  def link(units, world, path)
    objects = units.map(&:first)
    File.binwrite("#{place("world.o")}.c", world.text)
    compile("world.o", "-Werror=implicit-function-declaration", quiet: nil)
    ends(units, [])
    all = [*OBJECTS, "world.o", "agreed.o", *objects, "ends.o"]
    _, error, = Open3.capture3(*linking(all, path), "-Wl,-z,defs")
    abort(error[/.*multiple definition.*/]) if error.include?("multiple definition")
    lost = error.b.scan(/undefined reference to `(\w+)'/).flatten.uniq - @asked
    File.write(File.join(@work, "lost"), lost.sort.join("\n"))
    ends(units, lost | (@offered - symbols([*OBJECTS, "world.o", "agreed.o", *objects], "TDBRVWCi")))
    system(*linking(all, path), exception: true)
  end

  def agree(lost)
    parts = Dir.glob("**/*.c", base: @cruby.root).sort.map { |file| File.join(@cruby.root, file) }.select { |file| @cruby.replaced?(file) }
    texts = parts.map { |file| File.binread(file).gsub(%r{/\*.*?\*/|//[^\n]*}m, " ") }
    found = lost.filter_map do |name|
      bodies = texts.filter_map { |text| text[/^(?:\w[\w \t*]*\n)?(?:\w[\w \t*]*)?\b#{name}\([^(){};]*\)\s*\{[^{}]*\}/] }
      bodies.group_by { |body| body[/\{(.*)\}/m, 1].strip }.find { |body, same| same.size > 1 && body.match?(/\A(?:return\s+(?:true|false|NULL|\d+)\s*;)?\z/) }&.last&.first
    end
    headers = parts.map { |file| File.dirname(file, 2) }.uniq.flat_map { |directory| Dir.glob(File.join(directory, "*.h")).sort }
    File.binwrite("#{place("agreed.o")}.c", ["#include \"ruby/ruby.h\"", *headers.map { |file| "#include \"#{file}\"" }, *found].join("\n"))
    system(*flags, *%w[-w -O1 -fPIC -c -o], place("agreed.o"), "#{place("agreed.o")}.c", exception: true)
  end

  def linking(objects, path) = ["gcc", "-shared", "-Wl,--gc-sections", "-Wl,-Bsymbolic", "-Wl,-z,lazy", "-o", path, *objects.map { |object| place(object, !OBJECTS.include?(object)) }, *@cruby.libraries]

  def outermost(units)
    texts = units.flat_map { |_, unit| unit.functions.map(&:text) }.uniq
    held = texts.flat_map { |text| text.scan(/\b(rb_[a-z][A-Z]\w*)\s*=\s*\w+\s*\(([^";]*)"(\w+)"/) }
    held.filter_map { |variable, before, name| [variable, name] if name.match?(/\A[A-Z]/) && (before.scan(/\brb_[a-z][A-Z]\w*/) - ["rb_cObject"]).empty? }.to_h
  end

  def classes(units)
    units.flat_map { |_, unit| unit.pieces }.select { |piece| piece.kind == :variable && piece.origin.to_s.include?("/include/") }.filter_map { |piece| piece.text[/\bextern\b.*\bVALUE\s+(rb_[a-z]([A-Z]\w*))\s*;/, 1] }.uniq.sort
  end

  def naming
    @naming ||= begin
      found = Dir.glob("include/**/*.h", base: @cruby.root).sort.flat_map { |file| File.binread(File.join(@cruby.root, file)).scan(/\b(\w+)\(BUILTIN_TYPE\(\w+\)\)/).flatten }.uniq
      found.size == 1 ? found.first : abort("the headers of CRuby do not tell what names a type: #{found.join(" ")}")
    end
  end

  def ends(units, lost)
    warn("CRuby calls these beside what it begins, and the output does not: #{@begun.aside.join(" ")}") if @begun.aside.any?
    list, more = @begun.made(symbols(units.map(&:first), "TW"))
    lacks, makes, turns, parts, tells, pairs = [LACK, MAKE, TURN, PART, TELL, PAIR].map { |mark| units.flat_map { |_, unit| unit.pieces.filter_map { |piece| piece.name if piece.kind == :variable && piece.name.to_s.start_with?(mark) } }.uniq.sort }
    abort("no method of CRuby asks #{@pairers.join(" ")}") if @pairers.any? && pairs.empty?
    ceded = Ceded.new(units.flat_map { |_, unit| unit.functions.filter_map(&:source) }, @picoruby.scripts)
    named = outermost(units)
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
      #{[*lacks, *turns, *parts, *tells].map { |name| "extern void *const #{name};" }.join("\n")}
      #{[*makes, *pairs].map { |name| "extern void *const #{name}[];" }.join("\n")}
      void *const *const root_pairing[] = { #{[*pairs, 0].join(", ")} };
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
      void *const *const root_telling[] = { #{[*tells.map { |name| "&#{name}" }, 0].join(", ")} };
      void *const *const root_lacks[] = { #{[*lacks.map { |name| "&#{name}" }, 0].join(", ")} };
      #{Passing.new(@cruby.root).text}
      const char *const root_waits[] = { #{@picoruby.waits(File.join(FIXED, "seat.h")).flatten.map { |word| "#{word.dump}, " }.join}0 };
      const char *const root_frames[] = { #{@picoruby.frames(File.join(FIXED, "seat.h")).flatten.map { |word| "#{word.dump}, " }.join}0 };
      const char *const root_titles[] = { #{@titles.map(&:dump).join(", ")} };
      const char *const root_yielded[] = { #{ceded.names.map { |name| "#{name.dump}, ".gsub("\\$", "$") }.join}0 };
      const struct root_class { unsigned long *place; const char *name; } root_classes[] = { #{kept.map { |name| "{&#{name}, #{named[name].dump}}" }.join(", ")}, {0, 0} };
    C
    system("gcc", "-w", "-fno-builtin", "-fPIC", "-c", "-o", place("ends.o"), "#{place("ends.o")}.c", exception: true)
  end
end

class World
  BRIEF = 1000
  RECORD = /\A\{ struct (\w+) \w+ ;/
  Accessor = Struct.new(:name, :text, :tag, :function)

  SPACE = /\brb_[cm][A-Z]\w*\s*=\s*\(*\w+\s*\([^;"]*"([A-Z]\w*)"[^;"]*;/

  attr_accessor :spread, :relays, :shown
  attr_reader :state, :wanted, :tags, :types, :told, :brief, :entered, :marks
  attr_writer :entry, :context, :specials, :locks
  attr_accessor :caught, :twins, :titles

  def initialize(units, machine, root, marks)
    @root = root
    @marks = marks
    @tags = {}
    @types = {}
    [*units, *machine].each do |unit|
      unit.pieces.each do |piece|
        @tags[piece.name] ||= piece.text if piece.kind == :tag && piece.text.include?("{") && piece.text.match?(/\A\s*struct\b/)
        @types[$1] ||= :function if piece.kind == :type && piece.text =~ /\Atypedef\b[^;]*\(\s*\*?\s*(\w+)\s*\)\s*\([^;]*;\z/
        @types[$2] ||= $1 if piece.kind == :type && piece.text =~ /\Atypedef\s+struct\s+(\w+)\s+(\w+)\s*;\z/
        @types[$3], @tags[$1] = $1, "struct #{$1} #{$2};" if piece.kind == :type && piece.text =~ /\Atypedef\s+struct\s+(\w+)\s*(\{.*\})\s*(\w+)\s*;\z/m && !@types[$3]
      end
    end
    @written = machine.flat_map { |unit| included(unit).flat_map { |piece| piece.text.scan(/->\s*(\w+)\s*=[^=]/).flatten } }.uniq
    @spaces = machine.flat_map { |unit| unit.functions.select { |piece| piece.origin == main(unit) }.flat_map { |piece| (piece.source || piece.text).scan(SPACE).flatten } }.uniq
    @wanted = []
    @brief = machine.flat_map(&:functions).select { |piece| piece.text.size < BRIEF }.to_h { |piece| [piece.name, piece.text] }
    @entered = machine.flat_map(&:functions).flat_map { |piece| piece.text.scan(Twin::ENTERED).map(&:reverse) }.reverse.to_h
    @told = machine.flat_map(&:functions).select { |piece| Answer.parameters(piece.text).map(&:last).then { |list| list.size == 2 && list[0].match?(/\AVALUE\b/) && list[1].match?(/\AID\b/) } }.to_h { |piece| [piece.name, piece.text] }
    held = machine.flat_map { |unit| unit.pieces.select { |piece| made?(piece) }.filter_map { |piece| [unit, piece.name, reached(piece)] if reached(piece) } }
    tags = held.map(&:last).uniq
    @state = tags.select { |tag| tags.any? { |other| other != tag && (leads?(tag, other) || leads?(other, tag)) } }
    held.select! { |_, _, tag| @state.include?(tag) }
    @bearers = machine.flat_map { |unit| unit.pieces.select { |piece| %i[function variable prototype].include?(piece.kind) && @state.include?(reached(piece)) }.map(&:name) }.uniq
    @keeper = held.map(&:first).max_by { |unit| held.count { |entry| entry.first.equal?(unit) } }
  end

  def self.brief?(piece) = piece.text.size < BRIEF && !piece.text.match?(/\A[^{]*\bstatic\b/)

  def shut = @shut ||= @state.flat_map { |tag| members(tag).filter_map { |name, kind| kind if @written.include?(name) } }.uniq - @state


  def bearing = @bearing ||= /\b(?:#{@bearers.join("|")})\b/

  def keeper?(unit) = unit.equal?(@keeper)

  def pare(unit, given, &seen)
    main = main(unit)
    unit.guided = unit.functions.select { |piece| piece.origin == main && piece.text.match?(Core::START) }.map(&:name)
    loop do
      calls = unit.functions.select { |piece| unit.guided.include?(piece.name) }.flat_map { |piece| piece.text.scan(/[;{}]\s*(\w+)\(/).flatten }
      more = unit.functions.select { |piece| piece.origin == main && calls.include?(piece.name) && piece.text.match?(/\A[^{(]*\bvoid\b[^{(]*\(/) }.map(&:name) - unit.guided
      break if more.empty?

      unit.guided += more
    end
    @inner = unit.functions.select { |piece| piece.origin != main && piece.origin.to_s.match?(/\.(?:c|inc|def)\z/) && piece.text.match?(/\A[^{]*\bstatic\b/) }.map(&:name)
    unit.pieces.each do |piece|
      next if piece.kind == :pragma

      other = piece.origin.to_s.match?(/\.(?:c|inc|def)\z/) && piece.origin != main && %i[function variable].include?(piece.kind)
      unit.drop(piece) if other && !passed(piece, given, &seen)
    end
    unit
  end

  SHELL = /\bdo \{(?:(?!\bdo \{).)*?\bif \(\((?<state>\w+) = \((?:(?!\bif \().)*?\bsetjmp\(.*?\) == \w+\) (?<body>\{(?:[^{}]|\g<body>)*\})(?:(?!\bdo \{)[^{}])*\} while \(0\); if \(\k<state>\) \w+\((?<own>\w+), \k<state>\);/

  def bare(text)
    return text unless text.include?("setjmp(")

    flat = text.gsub(/\s+/, " ").gsub("__builtin_setjmp(", "setjmp(")
    found = SHELL.match(flat) or return text
    left = "#{found.pre_match}#{found[:body]}#{found.post_match}"
    left.gsub(/(?<=[;{}])[^;{}()=]*\b#{found[:state]};/, "").gsub(/(?<=[;{}])[^;{}()=]*\b#{found[:own]} = [^;{}]*;/, "")
  end

  def passed(piece, given)
    return if piece.kind != :function || given[piece.name]

    if (left = bare(piece.text)) != piece.text && !piece.text.match?(/\A[^{]*\bstatic\b/)
      return piece.text = Answer.calls(left[/\{.*/m]).map(&:first).uniq.select { |inner| @inner.include?(inner) }.reduce(left) { |line, inner| line.gsub(/\b#{inner}\s*(?<round>\((?:[^()]|\g<round>)*\))/, "(absent(#{inner.dump}), 0)") }
    end
    names = Answer.parameters(piece.text).map(&:first)
    return piece.text = "#{piece.text[/\A[^{]*/]}{ extern VALUE root_path(void); return root_path(); }" if names.empty? && piece.text.match?(/\A[^{]*\bVALUE\b/) && yield("part_placed", piece.text)
    name, = piece.text.to_enum(:scan, /\breturn\s+(\w+)\s*\(([^()]*)\)\s*;/).map { $~.captures }.find { |other, list| given[other] && names.any? && Answer.split(list) == names }
    return piece.text = "#{piece.text[/\A[^{]*/]}{ return #{name}(#{names.join(", ")}); }" if name
    return if names.empty? || !World.brief?(piece)

    steps = @marks.steps(piece.name)
    return if @marks.sets?(piece.name) && !steps

    name, list = alike(steps.to_a.reduce(piece.text) { |text, step| text.sub(/#{Regexp.escape(step)}(?:\s*;)?/, "") }, given)
    piece.text = "#{piece.text[/\A[^{]*/]}{ #{"extern void root_marked(int); root_marked(#{@marks.carry(piece.name)}); " if steps}return #{name}(#{list.join(", ")}); }" if name
  end

  def alike(text, given)
    body = Answer.plain(text)
    return unless body.match?(RECORD) && spare?(body)

    @roads ||= @brief.filter_map { |name, other| [name, Answer.parameters(other).map(&:first), unfolded(other)] if given[name] && Answer.plain(other).match?(RECORD) }
    seen = uses(body)
    @roads.each do |name, names, road|
      next unless road[RECORD, 1] == body[RECORD, 1] && ending(road) == ending(body)

      parts = uses(road)
      next unless parts.keys.select { |place| place.first == :set } == seen.keys.select { |place| place.first == :set }

      list = names.map { |word| parts.select { |_, value| bared(value) == word }.keys.map { |place| seen[place] && bared(seen[place]) }.uniq }
      return [name, list.map(&:first)] if list.all? { |found| found.size == 1 && found.first }
    end
    nil
  end

  def spare?(body)
    steps = body[2..-3].split(/(?<=;) /)
    steps.pop.start_with?("return ") && steps.all? { |step| step.match?(/\A(?:struct \w+ (?:\* )?\w+(?: = [^;]*)? ;|\w+ \. \w+ = [^;]* ;)\z/) }
  end

  def unfolded(text)
    body = Answer.plain(text)
    name, list = Answer.calls(body[/\breturn (.*)\z/, 1].to_s).first
    inner = name && @brief[name] or return body
    told = Answer.plain(inner)[/\A\{ (return [^;]* ;) \}\z/, 1] or return body
    names = Answer.parameters(inner).map(&:first)
    body.sub(/\breturn .*\z/) { "#{told.gsub(/\b(?:#{names.join("|")})\b/) { |word| list[names.index(word)] }} }" }
  end

  def bared(value) = value.sub(/\A(?:\( void \* \) )?/, "")

  def ending(body) = Answer.calls(body[/\breturn (.*)\z/, 1].to_s).first&.then { |name, list| [name, list.first(2)] }

  def uses(body)
    found = body.scan(/\b\w+ \. (\w+) = ([^;]*) ;/).to_h { |field, value| [[:set, field], value] }
    left = Answer.calls(body)
    while (name, list = left.shift)
      list.each_with_index { |value, at| found[[name, at]] ||= value }
      left.concat(Answer.calls(list.join(" , ")))
    end
    found
  end

  def find(units, lost)
    @units = units
    pieces = units.flat_map(&:pieces).select { |piece| %i[prototype variable].include?(piece.kind) && own?(piece.origin) && lost.include?(piece.name) }.uniq(&:name)
    @plain = pieces.select { |piece| piece.kind == :variable }
    @wanted = pieces.filter_map do |piece|
      kind = reached(piece) or next
      next unless @tags[kind] && !shut.include?(kind)

      Accessor.new(piece.name, piece.text, kind, piece.kind == :prototype)
    end
    @plain.reject! { |piece| @wanted.any? { |item| item.name == piece.name } }
  end

  def carried(tag)
    found = @units.flat_map(&:pieces).lazy.filter_map { |piece| piece.text.match(/\bstruct\s+#{tag}\s*\{[^{}]*\brb_block_call_func_t\s+(?<body>\w+)\s*;\s*const\s+void\s*\*\s*(?<data>\w+)\s*;/) if piece.kind == :tag }.first
    "root_carried(sizeof(struct #{tag}), __builtin_offsetof(struct #{tag}, #{found[:body]}), __builtin_offsetof(struct #{tag}, #{found[:data]}))" if found
  end

  def text
    unit = @units.max_by { |item| item.pieces.count { |piece| %i[tag type].include?(piece.kind) } }
    kept = unit.pieces.reject { |piece| @plain.any? { |own| own.name == piece.name } || %i[function prototype gone].include?(piece.kind) || (piece.kind == :variable && !piece.origin.to_s.end_with?(".h")) }
    kinds = @wanted.map(&:tag).uniq
    kinds |= kinds.flat_map { |tag| members(tag).filter_map(&:last) }.select { |tag| @tags[tag] && !shut.include?(tag) && between?(tag, kinds) }
    links = kinds.flat_map { |tag| members(tag).select { |_, kind| kinds.include?(kind) }.map { |name, kind| "the_#{tag}.#{name} = &the_#{kind};" } }
    landings = kinds.flat_map { |tag| members(tag).filter_map { |name, kind| [tag, name, kind] if kind && !kinds.include?(kind) && landing?(kind) } }
    links += landings.map { |tag, name, kind| "the_#{tag}.#{name} = &the_#{kind};" }
    given = @units.flat_map(&:pieces).lazy.filter_map { |piece| reached(piece) if piece.name == @context && %i[prototype function].include?(piece.kind) }.first
    grounds = given ? members(given).select { |_, kind| kind && !kinds.include?(kind) && landing?(kind) } : []
    stored = [*kinds, *landings.map(&:last), *grounds.map(&:last)].uniq
    body = <<~C
      extern void *root_carried(unsigned long, unsigned long, unsigned long);
      #{(stored - kept.filter_map { |piece| piece.text[/\bstruct\s+(\w+)\s*\{/, 1] if %i[tag type].include?(piece.kind) }).map { |tag| @tags[tag] }.join("\n")}
      #{stored.map { |tag| "static struct #{tag} the_#{tag};" }.join("\n")}
      #{@wanted.map { |item| item.function ? "struct #{item.tag} *#{item.name}(void) { return #{carried(item.tag) || "&the_#{item.tag}"}; }" : "#{"__thread " if item.text.match?(/\b(?:_Thread_local|__thread)\b/)}struct #{item.tag} *#{item.name} = &the_#{item.tag};" }.join("\n")}
      #{@plain.map { |piece| plain(piece.text) }.join("\n")}
      static void __attribute__((constructor)) join(void) { #{links.join(" ")} }
      #{@shown}
      #{@entry}
      #{@caught}
      #{@spread}
      #{@relays}
      const char *const root_spaces[] = { #{[*@spaces.map(&:dump), 0].join(", ")} };
      #{@twins}
      #{@specials}
      const unsigned long root_locks = #{[*@locks, 0].join(" | ")};
      #{"extern void *context_of(void) __asm__(\"#{@context}\");" if @context}
      void *root_context(void) { return #{@context ? "context_of()" : 0}; }
      __attribute__((visibility("default"))) void root_land(void) { #{"struct #{given} *place = context_of(); if (!place) return; #{grounds.map { |name, kind| "if (!place->#{name}) place->#{name} = &the_#{kind};" }.join(" ")}" if grounds.any?} }
    C
    "#{known(unit, kept, body)}\n#{body}"
  end

  private

  def known(unit, kept, body)
    held = unit.pieces.select { |piece| %i[function prototype].include?(piece.kind) }.group_by(&:name)
    texts = kept.to_h { |piece| [piece, piece.text] }.compare_by_identity
    left = [*kept.flat_map { |piece| piece.text.scan(/\b([A-Za-z_]\w*)\s*\(/).flatten }, *body.scan(/\b[A-Za-z_]\w*\b/)].uniq
    seen = {}
    while (name = left.shift)
      next if seen[name]

      seen[name] = true
      held.fetch(name, []).each do |piece|
        near = piece.kind == :prototype || piece.text.match?(/\A[^{]*\bstatic\b/)
        texts[piece] = near ? piece.text : "#{Unit.unadorned(piece.text[/\A[^{]*/])};"
        left.concat(texts[piece].scan(/\b[A-Za-z_]\w*\b/))
      end
    end
    unit.pieces.filter_map { |piece| texts[piece] }.join("\n")
  end

  def main(unit) = unit.pieces.reverse.find { |piece| piece.origin.to_s.end_with?(".c") && piece.kind == :function }&.origin

  def made?(piece)
    return false if piece.text.match?(/\A[^{=]*\b(?:static|extern)\b/)

    %i[function variable].include?(piece.kind)
  end

  def included(unit)
    main = main(unit)
    unit.pieces.select { |piece| piece.kind == :function && piece.origin.to_s.match?(/\.(?:c|inc|def)\z/) && piece.origin != main }
  end

  def plain(text) = Unit.without(text, %w[extern])

  def reached(piece)
    return if piece.kind != :variable && !piece.text.match?(/\A[^{]*\b#{piece.name}\s*\(\s*void\s*\)/)

    pointed(piece.text[/\A.*?\b#{piece.name}\b/m])
  end

  def own?(origin) = origin && (origin.start_with?(@root) || !origin.start_with?("/"))

  def pointed(text)
    return unless text&.match?(/\*/)

    text[/\bstruct\s+(\w+)\s*\*/, 1] || @types[text[/\b(\w+)\s*(?:const\s*)?\*/, 1]]
  end

  def landing?(tag)
    @arrays ||= begin
      types = @units.flat_map(&:pieces).filter_map { |piece| piece.text if piece.kind == :type }.uniq
      plain = types.filter_map { |text| text[/\Atypedef\b[^;{]*?\b(\w+)\s*\[\s*\d+\s*\]\s*;?\s*\z/, 1] }
      plain | types.filter_map { |text| text[/\Atypedef\s+(?:#{plain.join("|")})\s+(\w+)\s*;?\s*\z/, 1] }
    end
    members(tag).any? { |_, kind| kind == tag } && @arrays.any? && @tags[tag].to_s.match?(/[{;]\s*(?:#{@arrays.join("|")})\s+\w+\s*;/)
  end

  def members(tag)
    @members ||= {}
    @members[tag] ||= begin
      body = +@tags[tag].to_s[/\{(.*)\}/m, 1].to_s
      body = flat(body)
      body.split(";").filter_map do |line|
        name = line[/(\w+)\s*\z/, 1] or next
        [name, (pointed(line) if line.match?(/\*\s*(?:const\s*)?\w+\s*\z/) && line.count("*") == 1)]
      end
    end
  end

  def flat(text)
    level = 0
    text.split(";").reject do |line|
      inner = level.positive? || line.include?("{")
      level += line.count("{") - line.count("}")
      inner
    end.join(";")
  end

  def between?(tag, kinds)
    into = kinds.select { |kind| members(kind).any? { |_, other| other == tag } }
    from = members(tag).filter_map(&:last) & kinds
    into.any? { |kind| (from - [kind]).any? }
  end

  def leads?(tag, other)
    near = members(tag).filter_map(&:last)
    near.include?(other) || near.any? { |kind| members(kind).any? { |_, far| far == other } }
  end
end
