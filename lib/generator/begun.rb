require_relative "crew"
require_relative "start"
require_relative "syntax"
require_relative "tree"
require_relative "unit"

class Begun
  Called = Data.define(:name, :alone)

  attr_reader :first, :later, :aside

  def initialize(units, machine)
    @units = units
    @texts = units.flat_map { |_, unit| unit.functions.map { |piece| [piece.name, (piece.source || piece.text)] } }.to_h
    @machine = machine.flat_map { |_, unit| unit.functions.map { |piece| [piece.name, (piece.source || piece.text)] } }.to_h
    plain = @texts.select { |name, text| text.match?(/\A[^{]*\bvoid\s+#{name}\s*\(\s*(?:void\s*)?\)/) }.keys
    @center = central(plain)
    @prefix = common(names(@center))
    wanted = @texts.keys.select { |name| bodies(name).any? { |word, _| word == @center || word.start_with?(@prefix) } }
    while (more = (plain - wanted).select { |name| wanted.any? { |inner| bodies(name)[inner] } }).any?
      wanted |= more
    end
    @calls = read(wanted)
    choose
    account
  end

  def open
    hidden = [*@first, *@later].select { |name| @texts[name]&.match?(/\A[^{]*\bstatic\b/) || @units.any? { |_, unit| unit.pieces.any? { |piece| hidden?(piece, name) } } }
    hidden.each do |name|
      homes = @units.select { |_, unit| unit.functions.any? { |piece| piece.name == name } }
      abort("#{name} is begun by CRuby and #{homes.size} files have one: #{homes.map(&:first).join(" ")}") if homes.size != 1

      homes.first.last.pieces.select { |piece| hidden?(piece, name) }.each { |piece| piece.text = piece.text.sub(/\A[^{]*/) { |head| Unit.without(head, %w[static]) } }
    end
  end

  def made(names)
    [@first, @later].map do |list|
      lost = (list - names).select { |name| @texts[name] }
      abort("CRuby begins these and the output has none of them: #{lost.join(" ")}") if lost.any?

      list & names
    end
  end

  private

  def hidden?(piece, name) = piece.name == name && %i[function prototype].include?(piece.kind) && piece.text.match?(/\A[^{]*\bstatic\b/)

  def words(text) = text[/\{.*/m].to_s.scan(/\b[A-Za-z_]\w*/).to_h { |word| [word, true] }

  def bodies(name) = (@bodies ||= {})[name] ||= words(@texts[name] || @machine[name])

  def central(plain)
    known = plain.to_h { |name| [name, true] }
    counts = @texts.keys.to_h { |name| [name, bodies(name).count { |word, _| known[word] }] }.sort_by { |_, count| -count }
    found = nil
    counts.each do |name, count|
      break if found && found.last >= count

      @calls = (@calls || {}).merge(read([name]))
      size = names(name).size
      found = [name, size] if found.nil? || size > found.last
    end
    found && found.last > 1 ? found.first : abort("the source of CRuby shows no function that begins the others")
  end

  def read(names)
    given = @units.map { |_, unit| [unit, unit.functions.map(&:name) & names] }.reject { |_, list| list.empty? }
    Crew.map(given) { |unit, list| Tree.of(unit, list).map { |name, node| [name, called(Syntax.new(node).body)] } }.flatten(1).to_h
  end

  def called(body)
    free = body.free.to_h { |part| [part.node.object_id, true] }
    calls = body.calls.filter_map { |call| (told = call.parts.first.bare.node["referencedDecl"]) && told["kind"] == "FunctionDecl" && Called.new(told["name"], free[call.node.object_id] && call.given.empty? && told.dig("type", "qualType").match?(/\Avoid \((?:void)?\)/)) }
    calls + (body.all.filter_map { |part| part.name if part.kind == "DeclRefExpr" && part.node.dig("referencedDecl", "kind") == "FunctionDecl" } - calls.map(&:name)).uniq.map { |name| Called.new(name, nil) }
  end

  def names(name) = @calls.fetch(name).select(&:alone).map(&:name)

  def common(names)
    names.filter_map { |name| name[/\A[^_]+_/] }.tally.max_by(&:last)&.first || abort("what #{@center} begins has no name in common")
  end

  def choose
    wrong = @calls[@center].reject(&:alone)
    abort("#{@center} begins #{wrong.map(&:name).join(" ")} in a way that no rule reads") if wrong.any?

    bound = @calls.select { |_, calls| calls.any? { |call| call.name == @center && !call.alone } }.keys
    abort("#{bound.join(" ")} begins #{@center} in a way that no rule reads") if bound.any?

    around = @calls.keys.select { |name| names(name).include?(@center) }.max_by { |name| names(name).size }
    @first = [*(around ? names(around).flat_map { |name| name == @center ? names(@center) : name } : names(@center)), Start::NAME]
    others = @texts.keys & @calls.keys - [@center, around, *within(@first)]
    @aside = others.select { |name| @calls[name].any? { |call| call.name.start_with?(@prefix) } }.flat_map { |name| @calls[name].all?(&:alone) ? [] : names(name).grep_v(/\A#{@prefix}/) }.uniq - within(@first)
    @later = others.flat_map { |name| @calls[name].all?(&:alone) ? names(name) : names(name).grep(/\A#{@prefix}/) }.uniq.select { |name| @texts[name] || @machine[name] } - within(@first)
  end

  def within(from)
    found = [*from]
    found.each { |name| found.concat(@calls.fetch(name, []).map(&:name).uniq - found) }
  end

  def reached(from)
    found, rest = from.to_h { |name| [name, true] }, [*from]
    while (name = rest.shift)
      next unless @texts[name] || @machine[name]

      bodies(name).each_key { |word| rest << word if (@texts[word] || @machine[word]) && !found[word] && found[word] = true }
    end
    found.keys
  end

  def account
    left = @texts.keys.grep(/\A#{@prefix}/) - reached([*@first, *@later])
    abort("CRuby begins these in a way that no rule reads: #{left.map { |name| [name, *@calls.select { |_, calls| calls.any? { |call| call.name == name } }.keys.first.then { |by| "in #{by}" if by }].join(" ") }.join(", ")}") if left.any?
  end
end
