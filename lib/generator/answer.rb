require_relative "unit"
require_relative "telling"
require_relative "walking"

class Answer
  Fact = Struct.new(:name, :source, :text, :methods, :whole)

  CALL = /\b(?!(?:if|for|while|switch)\b)(?<name>[A-Za-z_]\w*)\s*(?<round>\((?:"(?:\\.|[^"\\])*"|[^()"]|\g<round>)*\))/
  LIST = /(?:[^();{}]|(?<round>\((?:[^();{}]|\g<round>)*\)))*/

  attr_reader :facts

  def self.label(name) = "root_of_#{name}"

  def self.split(list)
    level = 0
    list.to_s.scan(Unit::TOKEN).slice_when do |word, _|
      level += 1 if word == "("
      level -= 1 if word == ")"
      word == "," && level.zero?
    end.map { |words| words.join.delete_suffix(",").strip }.reject(&:empty?)
  end

  def self.parameters(source)
    head = Unit.unadorned(source[/\A[^{]*/])
    split(head[/\((.*)\)\s*\z/m, 1]).reject { |item| item == "void" }.map { |item| [item[/\(\s*\*\s*(\w+)\s*\)\s*\(/, 1] || item[/(\w+)\s*(?:\[\s*\])?\s*\z/, 1], item] }
  end

  def self.calls(text) = text.to_enum(:scan, CALL).map { [$~[:name], split($~[:round][1..-2])] }

  def self.shapes(unit)
    unit.functions.reject { |piece| piece.origin.to_s.end_with?(".h") || piece.name.start_with?("empty_") }.to_h { |piece| [piece.name, shape(piece)] }
  end

  def self.shape(piece)
    seen = {}
    text = Answer.plain(piece.text)
    text = text[2..-3] if piece.name.start_with?("part_")
    parts = text.scan(/[A-Za-z_]\w*|\s+|[^A-Za-z_\s]+/).map do |word|
      name = word[/\A(?:any|list|rest)_(\w+)\z/, 1]
      if word.match?(/\A\s+\z/) then "\\s*"
      elsif name.nil? then Regexp.escape(word)
      elsif seen[name] then "\\k<#{name}>"
      else
        seen[name] = true
        "(?<#{name}>#{{ "any" => "\\b[A-Za-z_]\\w*\\b", "list" => LIST.source.gsub("round", "round_#{name}"), "rest" => "[^{}]*" }.fetch(word[/\A[a-z]+/])})"
      end
    end
    piece.name.start_with?("whole_") ? /\A#{parts.join}\z/ : /#{parts.join}/
  end

  def self.seen(shapes, kind, text) = shapes.filter_map { |name, pattern| pattern.match(text) if name.start_with?(kind) }.first

  def self.plain(text) = text[/\{.*\z/m].scan(Unit::TOKEN).reject { |word| word.match?(/\A\s/) }.join(" ")

  def initialize(units, owners, makers, opened, contents, shapes, given, methods, instants, summaries, signs, yields)
    @summaries, @signs, @yields = summaries, signs, yields
    @instants = instants
    @kinds = contents
    @direct = methods.select(&:direct)
    @content = /\bstruct\s+(?:#{contents.join("|")})\b/
    @opened = /\bstruct\s+(?:#{opened.join("|")})\s*\*/
    @shapes = Answer.shapes(shapes)
    @empty = shapes.functions.select { |piece| piece.name.start_with?("empty_") && !piece.origin.to_s.end_with?(".h") }.map { |piece| Answer.plain(piece.text)[2..-3] }.uniq
    @functions = {}
    units.each { |unit| unit.functions.each { |piece| @functions[[piece.origin.to_s, piece.name]] ||= piece if piece.source } }
    @units = units
    @near = @functions.values.group_by(&:name)
    @bodies = {}.compare_by_identity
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
    @allocating ||= @methods.filter_map do |piece|
      own = names(piece).first
      next unless @owners[piece.name] == 0 && own

      calls(body(piece)).each do |name, list|
        target = callee(piece, name) or next
        found = seen("part_alloc", body(target)) or next
        break piece.name if names(target) == [found[:make], found[:klass]] && list.last == own
      end.then { |told| told if told.is_a?(String) }
    end.uniq
  end

  def checks
    told = @functions.each_value.filter_map do |piece|
      found = body(piece).match(/\A\{ return (?<name>\w+) \( (?<list>.*) \) ; \}\z/) or next
      list = Answer.split(found[:list])
      [piece, [found[:name], list.drop(1)]] if list.size > 1
    end
    ends = told.filter_map { |piece, key| [key, piece.name] if @given[piece.name] && names(piece).empty? }.to_h
    told.filter_map { |piece, key| [piece.name, ends[key]] if ends[key] && names(piece).size == 1 }.to_h
  end

  attr_reader :standers, :types
  attr_writer :homes

  def body(piece) = @bodies[piece] ||= @empty.reduce(Answer.plain(piece.source)) { |text, part| text.gsub("#{part} ", "") }

  def inner
    makers = @facts.each_value.select { |fact| fact.text.start_with?("{ VALUE made = ") }.map(&:name)
    hidden = @shapes.fetch("part_hidden").source.sub(/\(\?<kept>.*\\b\)/) { "PLACE" }
    @functions.values.filter_map do |piece|
      name = body(piece)[/(?<kept>\w+(?: (?:->|\.) \w+)*) = (?<name>#{makers.join("|")}) \( [^()]*\) ; #{hidden.sub("PLACE", "\\\\k<kept>")}/, :name] || body(piece)[/#{hidden.sub("PLACE", "(?<name>#{makers.join("|")}) \\( [^()]*\\)")}/, :name]
      [piece.name, name] if name
    end.to_h
  end

  def standing?(piece) = @standing[[piece.origin.to_s, piece.name]]

  def reads?(piece)
    own = self_of(piece).first
    @owners[piece.name] && own && (@marked.include?(piece.name) || seen("part_put", surely(piece))&.[](:self) == own || unwraps?(piece, names(piece).index(own)) || instilled?(piece))
  end

  def instilled?(piece)
    @instilled ||= @functions.values.flat_map { |item| item.source.split(";").filter_map { |step| step[/\(\s*\(?rb_c(?:#{@homes.join("|")})\b\)?\s*,.*,\s*\(?(\w+)\)?\s*,\s*\(?\s*-?\d+\s*\)?\s*\)\s*\z/mi, 1] } }.uniq.flat_map { |name| @near.fetch(name, []) }.flat_map do |item|
      filled(item, body(item)).filter_map { |type, own| type if own == self_of(item).first }
    end.uniq
    filled(piece, surely(piece)).any? { |type, _| @instilled.include?(type) }
  end

  def filled(piece, text)
    text.scan(/\( (\w+) \* \) (\w+) \( (?:\( )*(\w+) \)/).filter_map { |type, name, own| [type, own] if (other = callee(piece, name)) && bares?(other, 0) }
  end

  def runner?(piece, members)
    @runner ||= {}
    key = [piece.origin.to_s, piece.name]
    return @runner[key] if @runner.key?(key)

    @runner[key] = false
    text = surely(piece)
    @runner[key] = text.match?(/-> (?:#{members.join("|")})\b/) || nested(text).any? { |name, _| !@given[name] && !@facts[name] && (other = callee(piece, name)) && runner?(other, members) }
  end

  LOOP = /\b(?:while|for|switch) (?<round>\((?:[^()]|\g<round>)*\)) (?<block>\{(?:[^{}]|\g<block>)*\})/

  def waits?(piece) = !@given[piece.name] && nested(body(piece).gsub(LOOP, "")).any? { |name, _| (other = callee(piece, name)) && halts?(other) }

  def halts?(piece)
    @halts ||= {}
    key = [piece.origin.to_s, piece.name]
    return @halts[key] if @halts.key?(key)

    @halts[key] = false
    text = body(piece)
    kept = text[/\bwhile \( (\w+ -> \w+) = ?= \w+ \)/, 1]
    @halts[key] = kept && names(piece).include?(kept[/\A\w+/]) && text.include?("#{kept} = ") || nested(surely(piece)).any? { |name, _| !@given[name] && !@facts[name] && (other = callee(piece, name)) && halts?(other) }
  end

  def unwraps?(piece, place) = opening?(piece, place) || bares?(piece, place)

  def seen(kind, text) = Answer.seen(@shapes, kind, text)

  private

  def add(piece, text, *methods)
    return if @owners[piece.name] || @facts[piece.name] || piece.source.match?(@opened) || !opens?(piece)

    @facts[piece.name] = Fact.new(piece.name, piece.source, text, methods.map(&:name))
  end

  def opens?(piece)
    found = [piece]
    found.each do |item|
      return true if item.source.match?(@content)

      item.source.scan(/\b([A-Za-z_]\w*)\s*\(/).flatten.uniq.each do |name|
        inner = @functions[[item.origin.to_s, name]] || @near.fetch(name, []).find { |other| other.origin.to_s.end_with?(".h") }
        found << inner if inner && !found.include?(inner)
      end
    end
    false
  end

  def self_of(piece)
    names = names(piece)
    @owners[piece.name] == -1 ? [names[2], names[0, 2]] : [names[0], names.drop(1)]
  end

  def calls(text) = Answer.calls(text)

  def callee(piece, name) = @functions[[piece.origin.to_s, name]] || @near.fetch(name, []).find { |item| item.origin.to_s.end_with?(".h") } || @near.fetch(name, []).find { |item| !item.source.match?(/\A[^{]*\bstatic\b/) }

  def names(piece) = Answer.parameters(piece.source).map(&:first)

  def listed(words) = "#{words.size}, (const unsigned long[]){#{[*words, 0].join(", ")}}"

  def tellings
    telling = @telling = Telling.new(@summaries, @owners, @given, @signs)
    @marked = telling.marks
    walking = Walking.new(@summaries, @owners, @given, @signs, @yields)
    [telling, walking].flat_map { |rule| rule.facts { |method, name| callee(@near.fetch(method).first, name) } }.each do |piece, text, methods|
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, text, methods) unless @owners[piece.name] || piece.source.match?(@opened)
    end
  end

  def scanned(piece)
    own, rest = self_of(piece)
    return [own, rest] unless @owners[piece.name] == -1

    list = calls(body(piece)).map(&:last).find { |items| items.first(2) == rest } or return [own, []]
    [own, list.drop(3).filter_map { |item| item[/\A& (\w+)\z/, 1] }]
  end

  def reaches
    fresh = @functions.values.select { |piece| (found = seen("part_fresh", body(piece))) && names(piece).size > 1 && found[:class] == names(piece).first }
    roads = @methods.filter_map { |piece| (road = road(piece, fresh)) && [piece, *road] }
    fresh.each do |maker|
      piece, = roads.select { |_, target, _| target == maker }.min_by(&:last)
      next unless piece

      own, *rest = names(maker)
      label = Answer.label(piece.name)
      @facts[maker.name] ||= Fact.new(maker.name, maker.source, "if (root_lent(#{label})) return root_own(#{label}, #{own}, #{listed(rest)});", [piece.name])
    end
  end

  def road(piece, fresh)
    held = scanned(piece).last.each_with_index.to_h
    steps = 0
    until fresh.include?(piece)
      text = body(piece)
      held = text.scan(/(\w+) = (\w+) (?=[,;])/).each_with_object(held.dup) { |(name, from), all| all[name] ||= held[from] if held[from] }
      name, list = calls(last(piece)).first
      piece = name && callee(piece, name)
      return if piece.nil? || (steps += 1) > 8

      held = names(piece).zip(list).to_h { |inner, word| [inner, held[word]] }.compact
    end
    [piece, steps] if names(piece).drop(1).each_with_index.all? { |name, index| held[name] == index }
  end

  def standings
    @methods.each do |item|
      name = @owners[item.name] == 0 && body(item)[/\A\{ return (\w+) \( \) ; \}\z/, 1] or next
      piece = callee(item, name) or next
      next unless result(piece) == "VALUE" && names(piece).empty? && (place = body(piece)[/\A\{ return (\w+ \( \) (?:(?:- ?>|\.) \w+ )+); \}\z/, 1])
      next if @functions.each_value.any? { |other| body(other).include?("#{place}= ") }

      @standing[[item.origin.to_s, item.name]] = true
      @standers << item.name
      label = Answer.label(item.name)
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "if (root_lent(#{label})) return root_own(#{label}, root_lent(#{label}), 0, (const unsigned long[]){0});", [item.name])
    end
  end

  def forwards
    roads = {}
    @functions.each_value do |piece|
      next unless @given[piece.name] && !names(piece).empty? && !piece.source.match?(/\A[^{]*\bstatic\b/)

      own = names(piece)
      calls(body(piece)).each do |name, list|
        other = callee(piece, name)
        next unless other && other.name != piece.name && !@given[name] && result(other) == result(piece) && list.size == names(other).size
        next unless list.first(own.size) == own && list.drop(own.size).all? { |item| item.match?(/\A\d+\z/) }

        guard = names(other).drop(own.size).zip(list.drop(own.size)).map { |word, value| "#{word} == #{value}" }.join(" && ")
        call = "#{piece.name}(#{names(other).first(own.size).join(", ")});"
        (roads[other] ||= []) << (result(piece) == "void" ? "if (#{guard.empty? ? 1 : guard}) { #{call} return; }" : "if (#{guard.empty? ? 1 : guard}) return #{call}")
      end
    end
    roads.each { |other, texts| @facts[other.name] ||= Fact.new(other.name, other.source, texts.uniq.join(" "), []) }
  end

  def kinds(piece) = Answer.parameters(piece.source || piece.text).map { |name, text| text.sub(/\b#{name}\b\s*\z/, "").strip }

  REGION = /\bif \( (?<open>\w+) \( (?<own>\w+) , & (?<place>\w+) ,(?:(?!\bif \().)*?\b(?<leave>\w+) \( [^;{}]*\b\k<own> , \d+ \) ; (?<block>\{(?:[^{}]|\g<block>)*\}) ; (?<close>\w+) \( \k<own> , & \k<place> \) ;/

  def regions
    @functions.each_value do |piece|
      next if piece.source.size > 10_000 || !(found = REGION.match(body(piece)))

      open, leave, close = %w[open leave close].map { |word| callee(piece, found[word]) || @near.fetch(found[word], []).first }
      next unless open && leave && close

      wake, extra = Answer.parameters(open.source).each_cons(2).find { |(_, kind), (_, other)| other.match?(/\Avoid\s*\*/) && !kind.match?(/\bvoid\b/) }&.map(&:first)
      next unless wake

      @facts[open.name] ||= Fact.new(open.name, open.source, "extern void root_wake(void (*)(void *), void *); root_wake(#{wake}, #{extra});", [])
      @facts[leave.name] ||= Fact.new(leave.name, leave.source, "extern void root_leave(void); root_leave(); return;", [], true)
      @facts[close.name] ||= Fact.new(close.name, close.source, "extern void root_return(void); root_return();", [])
      turns(close)
    end
    abort("the source of CRuby does not show where it waits without the lock of its VM") if @facts.empty?
  end

  def turns(close)
    kept = body(close).scan(/-> (\w+) = 0 ;/).flatten
    bare = @functions.values.select { |piece| names(piece).compact.empty? && result(piece) == "int" }
    asks = bare.select { |piece| kept.any? { |word| body(piece).match?(/\bif \( \w+ & & \w+ -> #{word} = = 0 \)/) } }
    near = asks.filter_map { |piece| calls(body(piece)).map(&:first).find { |name| callee(piece, name) } }
    asks.each { |piece| @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern int root_seated(void); return root_seated();", [], true) }
    bare.each do |piece|
      next unless near.any? { |name| body(piece).match?(/\A\{ [\w ]+\* (\w+) = #{name} \( \) ; return \1 ! = 0 ; \}\z/) }

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern int root_known(void); return root_known();", [], true)
    end
  end

  LEVEL = /\b(?<level>\w+) = (?<range>\w+) \( (?<state>\w+) , argc , argv , (?<least>\w+) , \w+ , & (?<count>\w+) \) ;/
  LISTED = /\Areturn \w+ \( [^;]*?, argc , argv , \w+ , \w+ , (?<way>[01]) \) ;\z/

  def reaches?(piece, name, depth)
    return false unless piece && depth.positive?

    words = body(piece).scan(/\b[A-Za-z_]\w*/).uniq
    words.include?(name) || words.any? { |word| (other = callee(piece, word)) && other != piece && other.origin == piece.origin && reaches?(other, name, depth - 1) }
  end

  def ending(piece, own)
    _, list = calls(body(piece)[/[^;{}]*; \}\z/].to_s).first
    list = list.to_a.last(own.size + 1)
    list.first if own.any? && list.size == own.size + 1 && list.drop(1) == own && list.first.match?(/\A\w+\z/)
  end

  def tells(piece, name)
    calls(body(piece)).filter_map { |inner, list| callee(piece, inner) if list == [names(piece).first] }.filter_map do |other|
      body(other)[/& (\w+)/, 1] if body(other).match?(/\breturn #{name} \( \w+ -> \w+ \) ; \}\z/)
    end.first
  end

  def frameds
    @functions.each_value do |piece|
      found = @given[piece.name] ? nil : seen("whole_framed", body(piece)) or next
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "return (*#{found[:body]})(#{found[:given]});", [], true)
    end
  end

  def ranges
    @functions.each_value do |piece|
      found = body(piece).match(/\A\{ (?<before>.*?)VALUE (?<block>\w+) = \w+ \( \w+ \) ; struct \w+ (?<room>\w+) ; (?<guard>if \( \k<block> = = 0 \) \{ [^{}]* \}) \w+ \( & \k<room> , \k<block> \) ; (?<rest>.*) \}\z/) or next
      rest = found[:rest].gsub(/\b\w+ \( & #{found[:room]} , ((?:& )?\w+) \)/) { "root_range(#{found[:block]}, #{$1})" }
      rest = rest.sub(/\bswitch \( \w+ \( & #{found[:room]} \) \) (?<round>\{(?:[^{}]|\g<round>)*\})/) { $~[:round][/\bcase \w+ : (?<way>\{ VALUE \w+ = #{found[:block]} ;(?:[^{}]|(?<round>\{(?:[^{}]|\g<round>)*\}))*\})/, "way"] || $& }
      rest = lambdas(rest) or next
      next if rest.match?(/\b#{found[:room]}\b/)

      head = found[:before][/\Aint [\w ,]+ ; /]
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "#{head}VALUE #{found[:block]}; #{found[:guard].sub(/\bif \( \w+ = = 0 \)/, "if (!rb_block_given_p())")} #{found[:block]} = rb_block_proc(); #{rest.gsub("! =", "!=").gsub("= =", "==")}", [], true)
    end
  end

  def lambdas(text)
    found = text.match(/(?<type>\w+) \* (?<held>\w+) ; [( ]*\k<held>[ )]* = \( \k<type> \* \) \w+ \( [( ]*(?<from>\w+)[ )]* \) \) ; /) or return text
    field = text[/\b#{found[:held]} - ?> ((?:\w+ \. )?\w+)/, 1] or return
    teller = @methods.find { |item| @owners[item.name] == 0 && body(item).match?(/\A\{ #{found[:type]} \* (\w+) ; .*; return [( ]*\1 - ?> #{Regexp.escape(field)} \) \?[^;]*Qtrue[^;]*; \}\z/) } or return
    text.sub(found[0], "").gsub(/\b#{found[:held]} - ?> #{Regexp.escape(field)}/, "RB_TEST(#{teller.name}(#{found[:from]}))")
  end

  def result(piece) = Unit.without(Unit.unadorned(piece.source[/\A[^{(]*/]), %w[static inline]).strip.delete_suffix(piece.name).strip

  def twin(piece)
    found = @functions.values.select { |other| !other.equal?(piece) && other.origin == piece.origin && result(other) != result(piece) && Answer.parameters(other.source) == Answer.parameters(piece.source) && literals(other.name).any? && literals(other.name) == literals(piece.name) }
    found.first if found.size == 1
  end

  def literals(name)
    @literals ||= @functions.values.select { |piece| @given[piece.name] }.filter_map do |piece|
      call = body(piece)[/\A\{ return (.*) ; \}\z/, 1] or next
      inner, list = calls(call).first
      own = names(piece)
      [inner, list.drop(own.size)] if inner && own.any? && list.first(own.size) == own && list.size > own.size
    end.group_by(&:first).transform_values { |list| list.map(&:last).uniq.sort }
    @literals.fetch(name, [])
  end

  def last(piece) = body(piece)[/\breturn (?<told>(?:[^();]|(?<round>\((?:[^()]|\g<round>)*\)))*) ; \}\z/, "told"].to_s

  def makings
    @makers.each do |maker|
      piece = @near.fetch(maker, []).first or next
      made = []
      while piece && (own = names(piece).first)
        name, list = calls(last(piece)).first
        break unless name && list.first == own && list.drop(1).none? { |item| item.match?(/\b#{own}\b/) }

        piece = @functions[[piece.origin.to_s, name]] or break
        break if made.include?(piece)

        made << piece
      end
      next if made.empty?

      next if made.any? { |item| body(item).match?(/\b(?:#{typed.join("|")}) \( #{names(item).first} ,/) }

      @functions.each_value do |other|
        next unless other.origin == made.first.origin && other.source.match?(/\A[^{]*\bVALUE\s+#{other.name}\b/)

        list = Answer.parameters(other.source)
        next unless list.first && list.count { |_, item| item.match?(/\bVALUE\b/) } == 1 && list.first.last.match?(/\AVALUE\b/) && list.none? { |_, item| item.include?("*") }
        next unless last(other).match?(/\b(?:#{made.map(&:name).join("|")}) \( #{list.first.first}\b/)

        add(other, "if (root_makes(#{list.first.first})) return root_make(#{list.first.first});")
      end
    end
  end

  def fresh
    @makers.each do |maker|
      @near.fetch(maker, []).each do |piece|
        own, *rest = names(piece)
        next if own.nil? || rest.any? || !body(piece).match?(/\b(?:#{typed.join("|")}) \( #{own} ,/)

        @facts[maker] ||= Fact.new(maker, piece.source, "if (root_makes(#{own})) return root_new(#{own});", [])
      end
    end
  end

  def folded(piece, own)
    steps = body(piece)[2..-3].split(/(?<=;) /)
    told = steps.pop.to_s[/\Areturn (.*) ;\z/, 1] or return
    names = steps.map { |step| step.match(/\A(?:const )?(?:struct )?\w+ (?:\* )*(?<name>\w+) = (?<given>.*) ;\z/) }
    return if names.any?(&:nil?)

    names.reverse_each { |step| told = told.gsub(/(?<![\w.] )(?<!-> )\b#{step[:name]}\b/) { step[:given] } }
    told.gsub(/(?<!-> )\b#{own}\b/, "@").delete("() ")
  end

  def same
    asked = @direct.reject { |method| method.name.last }.flat_map do |method|
      @near.fetch(method.bodies.first, []).filter_map { |piece| (own = names(piece)[1]) && names(piece).size == 2 && (told = folded(piece, own)) && told.include?("@") && [told, method.name.first] }
    end.to_h
    @functions.each_value do |piece|
      next if @owners[piece.name] || result(piece) != "VALUE" || names(piece).size != 1 || piece.source.match?(/\A[^{]*\bstatic\b/)

      own = names(piece).first
      name = asked[folded(piece, own)] or next
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "if (root_asks(#{own})) return root_ask(#{own}, #{name.dump}, 0, 0);", [])
    end
  end

  def asks
    same
    @direct.each do |method|
      next if method.name.last

      @near.fetch(method.bodies.first, []).each do |piece|
        _, own, *rest = names(piece)
        next unless own

        given = "#{rest.size}, #{rest.empty? ? "0" : "(const unsigned long[]){#{rest.join(", ")}}"}"
        name = method.name.first.dump
        text = body(piece)
        held = text.match(/\A\{ (?<type>(?:const )?struct \w+) (?<args>\w+) = \{ (?<list>[^{}]*) \} ; (?:return )?(?<inner>\w+) \( & \k<args>(?<more>(?: , \w+)*) \) ; (?:return #{own} ; )?\}\z/)
        place = held && held[:list][/\. (\w+) = #{own}(?= ,|\z)/, 1]
        other = place && callee(piece, held[:inner])
        if other && rest.empty?
          words = names(other)
          guard = words.drop(1).zip(held[:more].split(" , ").reject(&:empty?)).map { |word, value| " && #{word} == #{value}" }.join
          call = "root_ask(#{words.first}->#{place}, #{name}, 0, 0)"
          @facts[other.name] ||= Fact.new(other.name, other.source, "if (root_asks(#{words.first}->#{place})#{guard}) #{result(other) == "void" ? "{ #{call}; return; }" : "return #{call};"}", [])
        end
        @facts[piece.name] ||= Fact.new(piece.name, piece.source, "if (root_asks(#{own})) return root_ask(#{own}, #{name}, #{given});", []) if result(piece) == "VALUE" && !@owners[piece.name]
      end
    end
  end

  def surely(piece) = (@surely ||= {}.compare_by_identity)[piece] ||= Reach.straight(piece.source[/\{.*/m].gsub(/^#.*$/, "").gsub(/\s+/, " ")).scan(Unit::TOKEN).reject { |word| word.match?(/\A\s/) }.join(" ")

  def bares?(piece, place)
    @bares ||= {}
    key = [piece.origin.to_s, piece.name, place]
    return @bares[key] if @bares.key?(key)

    @bares[key] = false
    own = names(piece)[place] or return false
    text = names(piece).size == 1 && Unit.unadorned(piece.source[/\A[^{]*/]).match?(/\A[^(]*\bvoid\s*\*\s*#{piece.name}\s*\(/) ? body(piece) : surely(piece)
    return @bares[key] = true if held.any? { |tag, word| text.match?(/\( (?:const )?struct #{tag} \* \) (?:\( )*(?:\w+ \( )?(?:\( )*#{own} (?:\) )+-> #{word}\b/) }

    @bares[key] = nested(text).any? do |name, list|
      list.each_index.any? { |index| list[index].delete("() ") == own && (other = callee(piece, name)) && bares?(other, index) }
    end
  end

  def held = @held ||= @units.flat_map(&:pieces).filter_map { |piece| [$1, $2] if piece.kind == :tag && piece.text =~ /\Astruct\s+(\w+)\s*\{.*\bvoid\s*\*\s*(\w+)\s*;/m && @kinds.include?($1) }.uniq

  def nested(text) = (@nested ||= {})[text] ||= calls(text).flat_map { |name, list| [[name, list], *nested(list.join(" , "))] }

  def opening?(piece, place)
    @opening ||= {}
    key = [piece.origin.to_s, piece.name, place]
    return @opening[key] if @opening.key?(key)

    @opening[key] = false
    return @opening[key] = true if place.zero? && @readers.include?(piece.name)

    own = names(piece)[place] or return false
    @opening[key] = nested(body(piece)).any? do |name, list|
      list.each_index.any? { |index| list[index].delete("() ") == own && (other = callee(piece, name)) && opening?(other, index) }
    end
  end

  def under(piece, seen = {})
    return seen if seen.key?(piece.name)

    seen[piece.name] = piece
    calls(body(piece)).each { |name, _| (other = callee(piece, name)) && other.origin == piece.origin && under(other, seen) }
    seen
  end

  def stored(piece, own, key, word)
    loop do
      name, list = nested(body(piece)).find { |inner, given| given.include?(own) && given.include?(key) && given.include?(word) && inner != piece.name && callee(piece, inner) }
      return piece unless name

      piece = callee(piece, name)
      own, key, word = [own, key, word].map { |item| names(piece)[list.index(item)] }
    end
  end

  def flagged
    flag = @shapes.fetch("part_flagged")
    setters = @methods.select { |piece| @owners[piece.name] == 0 && last(piece) == names(piece).first }.filter_map do |piece|
      found = body(piece).match(/(?:#{flag.source}) (?:\w+ \( \w+ \) ; )*return \w+ ; \}\z/)
      [found[:flag], piece] if found && found[:kept] == names(piece).first
    end
    setters = setters.group_by(&:first).select { |_, list| list.size == 1 }.transform_values { |list| list.first.last }
    @functions.each_value do |piece|
      found = body(piece).match(/\A\{ VALUE (?<made>\w+) = (?<maker>\w+ \( [^();]* \)) ; (?:#{flag.source})/) or next
      setter = setters[found[:flag]]
      next unless setter && found[:kept] == found[:made] && last(piece) == found[:made]

      label = Answer.label(setter.name)
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "{ VALUE made = #{found[:maker]}; if (root_owned(#{label}, made)) return root_own(#{label}, made, 0, (const unsigned long[]){0}); }", [setter.name])
    end
  end

  def typings
    @types = @makers.flat_map do |maker|
      @near.fetch(maker, []).filter_map do |piece|
        own, *rest = names(piece)
        type = rest.empty? && own && body(piece)[/\b(?:#{typed.join("|")}) \( #{own} ,[^;]*& ?(\w+) [,)]/, 1] and [maker, type]
      end
    end.uniq
    @readers = []
    @functions.each_value do |piece|
      list = Answer.parameters(piece.source)
      next unless Unit.unadorned(piece.source[/\A[^{]*/]).match?(/\A[^(]*\bvoid\s*\*\s*#{piece.name}\s*\(/) && list.size == 2 && list[0].last.match?(/\AVALUE\b/) && list[1].last.match?(/\brb_data_type_t\b/)

      @readers |= [piece.name]
      given, type = list.map(&:first)
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern void *root_closed(unsigned long, const void *); if (root_asks(#{given})) { void *closed = root_closed(#{given}, #{type}); if (closed) return closed; }", [])
    end
  end

  def typed = @typed ||= @units.flat_map(&:pieces).filter_map { |piece| piece.name if piece.kind == :prototype && piece.text.match?(/\bVALUE\s+#{piece.name}\s*\(\s*VALUE\b[^;]*\brb_data_type_t\b/) }.uniq

  def copies(made)
    @functions.each_value do |other|
      next unless other.origin == made.first.origin

      found = seen("whole_copy", body(other)) or next
      list = Answer.split(found[:given])
      next unless made.any? { |piece| piece.name == found[:make] } && names(other).values_at(0, 1) == [found[:from], list.first]

      piece = @methods.find { |item| @owners[item.name] == 1 && calls(body(item)).include?([found[:name], names(item)]) } or next
      label = Answer.label(piece.name)
      add(other, "if (root_owned(#{label}, #{found[:from]}) && root_makes(#{list.first})) { unsigned long made = root_make(#{list.first}); root_own(#{label}, made, 1, &#{found[:from]}); return made; }", piece)
    end
  end
end
