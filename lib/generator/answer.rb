require_relative "unit"

class Answer
  Fact = Struct.new(:name, :source, :text, :methods, :whole)

  CALL = /\b(?!(?:if|for|while|switch)\b)(?<name>[A-Za-z_]\w*)\s*(?<round>\((?:"(?:\\.|[^"\\])*"|[^()"]|\g<round>)*\))/
  NONE = /\A(?:[()\s*]|void\b)*\b0[)\s]*\z/
  MARK = /\A(?:[^,]*\bunsigned int\b[\s)]*\w+[\s)]*|\w+)\z/
  LIST = /(?:[^();{}]|(?<round>\((?:[^();{}]|\g<round>)*\)))*/

  RANGED = /\A\{ (?<before>.*?)VALUE (?<block>\w+) = \w+ \( \w+ \) ; struct \w+ (?<room>\w+) ; (?<guard>if \( \k<block> = = 0 \) \{ [^{}]* \}) \w+ \( & \k<room> , \k<block> \) ; (?<rest>.*) \}\z/
  CASES = /\bswitch \( \w+ \( & \w+ \) \) (?<round>\{(?:[^{}]|\g<round>)*\})/
  MARKED = /\bcase \w+ : \{ (?:const )?struct \w+ \* (?<held>\w+) = [^;]* ; if \( \k<held> -> (?<bit>\w+ & [^;]*) \) return (?<told>\d+) ; \}/

  attr_reader :facts, :pairers, :bits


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

  def self.set(mark) = mark[:bit].sub(" & ", " | = ")

  def self.bit(text)
    return unless text.match?(/\bswitch\b/) && (found = plain(text).match(RANGED)) && (cases = found[:rest].match(CASES))

    mark = cases[:round].match(MARKED)
    mark && set(mark)
  end

  def self.plain(text) = text[/\{.*\z/m].scan(Unit::TOKEN).reject { |word| word.match?(/\A\s/) }.join(" ")

  def initialize(units, owners, makers, opened, contents, shapes, given, methods, instants)
    @instants = instants
    @kinds = contents
    @direct = methods.select(&:direct)
    @content = /\bstruct\s+(?:#{contents.join("|")})\b/
    @opened = /\bstruct\s+(?:#{opened.join("|")})\s*\*/
    @shapes = Answer.shapes(shapes)
    @empty = shapes.functions.select { |piece| piece.name.start_with?("empty_") && !piece.origin.to_s.end_with?(".h") }.map { |piece| Answer.plain(piece.text)[2..-3] }.uniq
    @likes = shapes.functions.select { |piece| piece.name.start_with?("like_") }.to_h { |piece| [piece.name, kinds(piece)] }
    @functions = {}
    units.each { |unit| unit.functions.each { |piece| @functions[[piece.origin.to_s, piece.name]] ||= piece if piece.source } }
    @units = units
    @near = @functions.values.group_by(&:name)
    @bodies = {}.compare_by_identity
    @owners, @makers, @given = owners, makers, given
    @facts = {}
    @standing, @standers, @pairers, @bits = {}, [], [], []
    @methods = owners.keys.sort.flat_map { |name| @near.fetch(name, []) }
    regions
    truths
    outs
    counts
    absences
    walks
    makings
    fresh
    handings
    pairs
    unmade
    flagged
    typings
    values
    parts
    marks
    halves
    places
    searches
    loads
    leads
    lasts
    unsets
    standings
    forwards
    reveals
    agreed
    asked_variables
    shared
    letters
    counted
    removed
    reals
    throughs
    pins
    looks
    titles
    lifts
    entries
    asks
    tolds
    blocks
    ranges
    frameds
    keeps
    jumps
    reaches
    starts
    changes
    alikes
    traces
    fills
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

  attr_reader :likes, :standers, :types, :hands, :twice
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

  def waits?(piece) = !@given[piece.name] && nested(body(piece).gsub(LOOP, "")).any? { |name, _| !@given[name] && (other = callee(piece, name)) && halts?(other) }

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

  def locks = @locks ||= @functions.values.filter_map { |piece| seen("part_lock", body(piece))&.[](:flag) }.uniq.sort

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

  def asked(piece, target, list)
    own, rest = self_of(piece)
    return if @owners[piece.name] == -1 || list.first != own

    places = names(target)
    words = rest.map { |word| places[list.index(word) || (return)] }
    extra = list.each_index.reject { |index| index.zero? || rest.include?(list[index]) }
    [places.first, words, extra.map { |index| [places[index], list[index]] }]
  end

  def answered(kind)
    @methods.each do |piece|
      found = seen(kind, body(piece)) or next
      target = callee(piece, found[:name]) or next
      own, words, extra = asked(piece, target, Answer.split(found.names.include?("given") ? found[:given] : found[:self]))
      yield piece, target, own, words, extra if own
    end
  end

  def truths
    @truths = {}
    answered("whole_truth") do |piece, target, own, words, extra|
      next if extra.size > 1 || extra.any? { |_, given| !given.match?(NONE) } || pointers(target, extra.map(&:first)).size != extra.size

      @truths[target.name] ||= [piece, target, own, words, extra.first&.first]
      add(target, "if (root_owned(#{Answer.label(piece.name)}, #{own})) return root_truth(#{Answer.label(piece.name)}, #{own}, #{listed(words)});", piece) if extra.empty?
    end
  end

  def pointers(piece, names) = Answer.parameters(piece.source).select { |name, item| names.include?(name) && item.include?("*") }

  def outs
    @methods.each do |piece|
      found = seen("part_out", body(piece)) or next
      truth, target, own, words, out = @truths[found[:name]]
      next unless out && truth.origin == piece.origin && @owners[piece.name] != -1

      place = "&#{found[:kept]}"
      list = Answer.split(found[:given]).map { |item| item.delete(" ") }
      mine, rest = self_of(piece)
      next unless list.include?(place) && list - [place] == [mine, *rest] && rest.size == words.size

      one, two = Answer.label(truth.name), Answer.label(piece.name)
      add(target, "if (root_owned(#{one}, #{own}) && root_owned(#{two}, #{own})) { if (!root_truth(#{one}, #{own}, #{listed(words)})) return 0; if (#{out}) *#{out} = root_own(#{two}, #{own}, #{listed(words)}); return 1; }", truth, piece)
    end
  end

  def counts
    answered("whole_count") do |piece, target, own, _, extra|
      next if extra.any? || @owners[piece.name] != 0

      add(target, "if (root_owned(#{Answer.label(piece.name)}, #{own})) return root_count(#{Answer.label(piece.name)}, #{own});", piece)
    end
  end

  def absences
    answered("part_absence") do |piece, target, own, words, extra|
      next if extra.any?

      add(target, "if (root_owned(#{Answer.label(piece.name)}, #{own})) return root_present(#{Answer.label(piece.name)}, #{own}, #{listed(words)});", piece)
    end
  end

  def walks
    found = @methods.flat_map do |piece|
      own, = self_of(piece)
      calls(body(piece)).filter_map do |name, list|
        step = @functions[[piece.origin.to_s, list[1]]]
        [name, piece, body(step)] if list.size == 3 && list.first == own && step
      end
    end
    found.group_by(&:first).each do |name, list|
      one, two = %w[whole_each whole_away].map { |kind| list.find { |_, _, step| seen(kind, step) }&.at(1) }
      next unless one && two

      target = callee(one, name) or next
      own, step, given = names(target)
      add(target, "if (root_owned(#{Answer.label(one.name)}, #{own})) { root_walk(#{Answer.label(one.name)}, #{Answer.label(two.name)}, #{own}, (void *)#{step}, #{given}); return; }", one, two)
    end
  end

  def marks
    @marked = []
    answered("whole_mark") do |piece, target, own, words, extra|
      next if words.any? || extra.size != 1 || !extra.first.last.match?(MARK) || @owners[target.name] || target.source.match?(@opened)

      place, given = extra.first
      given = settled(given) or next
      @marked |= [piece.name]
      sets(piece, target, extra.first.last)
      label = Answer.label(piece.name)
      fact = @facts[target.name] ||= Fact.new(target.name, target.source, +"", [])
      fact.text << " if (__builtin_constant_p(#{place}) && #{place} == #{given} && root_owned(#{label}, #{own})) return root_truth(#{label}, #{own}, #{listed([])}) ? #{place} : 0;"
      fact.methods << piece.name
    end
  end

  def settled(word)
    return word unless word.match?(/\A[A-Za-z_]\w*\z/)

    @settled ||= {}
    @settled[word] ||= @units.lazy.flat_map(&:pieces).filter_map { |piece| piece.text[/[{,]\s*#{word}\s*=\s*([^,{}]+?)\s*[,}]/, 1] if piece.kind != :function }.first
  end

  def sets(piece, target, given)
    @methods.each do |item|
      next unless @owners[item.name] == 0 && item.origin == piece.origin

      name = calls(body(item)).find { |callee, list| list == [self_of(item).first, given] && callee != target.name }&.first or next
      setter = callee(item, name) or next
      own, place = names(setter)
      next unless Unit.unadorned(setter.source[/\A[^{]*/]).match?(/\A[^(]*\bvoid\b/) && !setter.source.match?(@opened)

      label = Answer.label(item.name)
      fact = @facts[setter.name] ||= Fact.new(setter.name, setter.source, +"", [])
      fact.text << " if (__builtin_constant_p(#{place}) && #{place} == #{settled(given)} && root_owned(#{label}, #{own})) { root_own(#{label}, #{own}, #{listed([])}); return; }"
      fact.methods << item.name
    end
  end

  def places
    @functions.each_value do |piece|
      found = seen("part_place", body(piece)) or next
      target = callee(piece, found[:name]) or next
      own, place = names(target)
      add(target, "if (root_near(#{own})) return root_member(#{own}, #{place});")
    end
  end

  def searches
    @functions.each_value do |piece|
      found = seen("part_sought", body(piece)) or next
      target = @functions[[piece.origin.to_s, found[:name]]] or next
      list = Answer.split(found[:given])
      own = names(target)
      next unless names(piece) == list[0..-2] && list.last.start_with?("&") && own.size == list.size && Answer.parameters(target.source).last.last.include?("*")

      pair = twin(piece) or next
      tells, gives = [pair, piece].map { |item| "((#{result(item)} (*)(#{Answer.parameters(item.source).map(&:last).join(", ")}))#{Answer.label(item.name)})(#{own[0..-2].join(", ")})" }
      add(target, "if (!#{own.last}) return #{tells} ? #{gives} : root_none;", pair, piece)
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

  def starts
    @functions.each_value do |piece|
      found = @given[piece.name] ? nil : seen("whole_started", body(piece))
      next unless found && !piece.source.match?(/\A[^{]*\bstatic\b/)

      list = Answer.split(found[:given])
      other = @methods.find do |item|
        own, rest = scanned(item)
        given = item != piece && calls(body(item)).find { |name, items| name == found[:start] && items.first == own }&.last
        given && given.size == list.size + 1 && rest.size >= list.size && list.each_index.all? { |index| given[index + 1].match?(/\b#{rest[index]}\b/) }
      end
      next unless other

      label = Answer.label(other.name)
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "if (root_lent(#{label})) return root_started(#{found[:class]}, #{listed(list)});", [other.name])
    end
  end

  def jumps
    @functions.each_value do |piece|
      own = names(piece)
      next unless @given[piece.name] && own.size == 1 && Unit.unadorned(piece.source[/\A[^{]*/]).match?(/\A[^(]*\bvoid\b/)

      name, list = calls(body(piece)[/[;}] (\w+ \([^;{}]*\)) ; \}\z/, 1].to_s).first
      target = callee(piece, name) if name && list.size == 2 && list.last == own.first
      next unless target && target.source.match?(/\bstatic\b/) && target.source.match?(/longjmp/) && names(target).size == 2

      @facts[target.name] ||= Fact.new(target.name, target.source, "#{piece.name}(#{names(target).last});", [], true)
    end
  end

  def keeps
    marked, bare = %w[whole_kept_marked part_kept_bare].map do |kind|
      @methods.filter_map { |piece| (found = seen(kind, body(piece))) && found[:self] == self_of(piece).first && [[piece.origin, found[:name], found[:flag]], piece, found] }.to_h { |key, *rest| [key, rest] }
    end
    marked.each do |key, (piece, found)|
      other, = bare[key] || next
      held, test = [found[:name], found[:test]].map { |name| callee(piece, name) }
      flag = settled(found[:flag]) || found[:flag]
      next unless held && test && !test.source.match?(@opened) && flag.match?(/\W/)

      one, two = Answer.label(piece.name), Answer.label(other.name)
      own = names(held).first
      none = "(const unsigned long[]){0}"
      add(held, "if (root_owned(#{one}, #{own}) && root_owned(#{two}, #{own})) { unsigned long kept = root_own(#{one}, #{own}, 0, #{none}); return kept != (unsigned long)RUBY_Qnil ? kept : root_own(#{two}, #{own}, 0, #{none}); }", piece, other)
      own, place = names(test)
      fact = @facts[test.name] ||= Fact.new(test.name, test.source, +"", [])
      fact.text << " if (__builtin_constant_p(#{place}) && #{place} == #{flag} && root_owned(#{one}, #{own})) return root_own(#{one}, #{own}, 0, #{none}) != (unsigned long)RUBY_Qnil ? #{place} : 0;"
      fact.methods << piece.name
    end
  end

  def leads
    @functions.each_value do |piece|
      first, second, *more = names(piece)
      next unless second && more.empty? && result(piece) == "int" && body(piece).match?(/\bif \( #{first} = = #{first} -> (?:\w+ (?:->|\.) )*\w+ \)/)

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern int root_lead(void *, void *, int, int *); int led; if (root_lead((void *)#{piece.name}, #{first}, #{second}, &led)) return led;", [])
    end
  end

  def lasts
    @functions.each_value do |piece|
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "{ return root_last(); }", [], true) if seen("part_last", body(piece))
    end
  end

  def unsets
    @functions.each_value do |piece|
      found = seen("part_unset", body(piece)) or next
      get, set = %i[get set].map { |name| callee(piece, found[name]) }
      next unless get && set

      @facts[get.name] ||= Fact.new(get.name, get.source, "{ return root_variable(#{names(get).first}); }", [], true)
      value, name = names(set)
      @facts[set.name] ||= Fact.new(set.name, set.source, "{ root_variable_set(#{name}, #{value}); return; }", [], true)
    end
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
        next unless list.first(own.size) == own && list.drop(own.size).any? && list.drop(own.size).all? { |item| item.match?(/\A\d+\z/) }

        guard = names(other).drop(own.size).zip(list.drop(own.size)).map { |word, value| "#{word} == #{value}" }.join(" && ")
        call = "#{piece.name}(#{names(other).first(own.size).join(", ")});"
        (roads[other] ||= []) << (result(piece) == "void" ? "if (#{guard}) { #{call} return; }" : "if (#{guard}) return #{call}")
      end
    end
    roads.each { |other, texts| @facts[other.name] ||= Fact.new(other.name, other.source, texts.uniq.join(" "), []) }
  end

  def reveals
    @functions.each_value do |piece|
      own = names(piece)
      found = @given[piece.name] && own.any? && body(piece).match(/\A\{ if \( ! \w+ \( #{own.first} \) \) \{ (?<name>\w+) \( #{own.join(" , ")} \) ; \} return #{own.first} ; \}\z/) or next
      other = callee(piece, found[:name]) or next
      next if @given[other.name] || result(other) != "void"

      @facts[other.name] ||= Fact.new(other.name, other.source, "#{result(piece)} #{piece.name}(#{Answer.parameters(piece.source).map(&:last).join(", ")}); #{piece.name}(#{names(other).join(", ")}); return;", [])
    end
  end

  def agreed
    @functions.keys.map(&:first).uniq.select { |path| path.match?(/\.[ch]\z/) && File.file?(path) }.sort.each do |path|
      File.read(path, encoding: "UTF-8").scrub.scan(/\b[A-Z_]*ASSERT\((\w+)\((\w+)\) == (\w+)\(\2\)\);/) do |one, _, two|
        [[one, two], [two, one]].each do |asks, tells|
          @near.fetch(tells, []).each do |piece|
            own = names(piece)
            next unless own.size == 1 && @near.fetch(asks, []).any? { |other| !other.source.match?(/\A[^{]*\bstatic\b/) && result(other) == result(piece) } && calls(body(piece)).any? { |name, list| name == asks && list == own }

            @facts[tells] ||= Fact.new(tells, piece.source, "return #{asks}(#{own.first});", [], true)
          end
        end
      end
    end
  end

  def asked_variables
    @functions.values.each do |piece|
      body(piece).to_enum(:scan, /\bif \( (?<has>\w+) \( (?<own>\w+) \) \) (?<block>\{(?:[^{}]|\g<block>)*\})/).map { $~ }.each do |found|
        next unless seen("part_held", found[:block])&.[](:own) == found[:own] && (target = callee(piece, found[:has]))

        @facts[target.name] ||= Fact.new(target.name, target.source, "return rb_ivar_count(#{names(target).first}) != 0;", [], true) if names(target).size == 1 && result(target) == "_Bool"
      end
    end
  end

  def shared
    @functions.values.each do |piece|
      found = seen("part_shared", body(piece)) or next
      next unless names(piece) == [found[:own]] && result(piece) == "void"

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "((struct RBasic *)root_view(#{found[:own]}, sizeof(struct RBasic)))->flags |= RUBY_FL_SHAREABLE; return;", [], true)
    end
  end

  def letters
    @functions.values.each do |piece|
      next if piece.source.match?(/\A[^{]*\bstatic\b/)

      found = body(piece).match(/\breturn \( \* (?<option>\w+) = (?<name>\w+) \( (?<letter>\w+) \) \) ;/) or next
      target = callee(piece, found[:name])
      next unless target && names(piece).size == 3 && names(piece).first(2) == [found[:letter], found[:option]] && names(target).size == 1

      letter = names(target).first
      @facts[target.name] ||= Fact.new(target.name, target.source, "static int asked; int option = 0, kind = 0; if (!asked) { asked = 1; #{piece.name}(#{letter}, &option, &kind); asked = 0; if (option && kind >= 0 && kind != rb_ascii8bit_encindex() && kind != rb_utf8_encindex()) rb_raise(rb_eNotImpError, \"option %c of a pattern is not on PicoRuby\", #{letter}); if (option) return option; }", [])
    end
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

  def fills
    @facts.values.select { |fact| fact.text.include?("root_own(") && fact.text.include?(", made, 1, &") }.each do |fact|
      copy = @near.fetch(fact.name).first
      found = seen("whole_copy", body(copy)) or next
      filled = callee(copy, found[:name])
      one, two = names(filled)
      next if @facts[filled.name] || last(filled) != one

      whole = @near.fetch(fact.methods.first).first
      own, given = names(whole)
      more = calls(body(whole)).select { |name, list| name != filled.name && [own, given].all? { |word| list.any? { |item| item.match?(/\b#{word}\b/) } } }.filter_map { |name, _| callee(whole, name) }
      label = Answer.label(whole.name)
      undone = more.map { |step| undo(step, one) }
      next abort("the source of CRuby does not show how to take back what #{whole.name} copies besides the table") if undone.any?(&:nil?)

      @facts[filled.name] = Fact.new(filled.name, filled.source, "if (root_owned(#{label}, #{one})) { root_own(#{label}, #{one}, 1, (const unsigned long[]){#{two}, 0}); #{undone.join(" ")} return #{one}; }", [whole.name])
    end
  end

  def undo(step, own)
    setter = calls(body(step)).filter_map { |name, _| callee(step, name)&.then { |piece| @facts[piece.name] } }.find { |fact| fact.text.match?(/\Aif \(root_owned\(\w+, (\w+)\)\) \{ root_own\(\w+, \1, 1, [^;]*; return \1; \}\z/) }
    "#{setter.name}(#{own}, RUBY_Qnil);" if setter
  end

  def alikes
    @functions.values.each do |piece|
      found = seen("whole_alike", body(piece)) or next
      next unless names(piece) == [found[:one], found[:two]]

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern VALUE root_alike(VALUE, VALUE); return root_alike(#{names(piece).join(", ")});", [], true)
    end
  end

  LEVEL = /\b(?<level>\w+) = (?<range>\w+) \( (?<state>\w+) , argc , argv , (?<least>\w+) , \w+ , & (?<count>\w+) \) ;/
  LISTED = /\Areturn \w+ \( [^;]*?, argc , argv , \w+ , \w+ , (?<way>[01]) \) ;\z/

  def traces
    @methods.each do |piece|
      next unless @owners[piece.name] == -1 && (found = LEVEL.match(body(piece))) && last(piece).match?(/RUBY_Qnil/)

      taken = calls(body(piece)).find { |name, list| list.first == found[:state] && list[1] == found[:level] && list[2] == found[:count] && list.last == "1" && callee(piece, name) } or next
      steps = callee(piece, taken.first).then { |first| [first, *calls(body(first)).filter_map { |name, _| callee(first, name) }] }
        yielded = steps.filter_map { |step| seen("part_given", body(step))&.[](:made) }.first or next
      partner = @methods.find { |other| lists?(other, piece, found[:range], taken.first, yielded) } or next
      own, = self_of(piece)
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern VALUE root_traced(void *, VALUE, int, const VALUE *, int); return root_traced(#{Answer.label(partner.name)}, #{own}, argc, argv, #{found[:least]});", [partner.name], true)
    end
  end

  def lists?(piece, near, range, taken, yielded)
    return false unless @owners[piece.name] == -1 && piece.origin == near.origin && (way = body(piece)[/\A\{ (return .* ;) \}\z/, 1]&.match(LISTED))

    inner = callee(piece, calls(body(piece)).first.first) or return false
    text = body(inner)
    return false unless text.include?("#{range} (") && text.include?("#{taken} (") && (sides = text.match(/\bif \( \w+ \) \{ \w+ = (?<one>\w+) \( \w+ \) ; \} else \{ \w+ = (?<zero>\w+) \( \w+ \) ; \}/))

    reaches?(callee(inner, sides[way[:way] == "1" ? :one : :zero]), yielded, 3)
  end

  def reaches?(piece, name, depth)
    return false unless piece && depth.positive?

    words = body(piece).scan(/\b[A-Za-z_]\w*/).uniq
    words.include?(name) || words.any? { |word| (other = callee(piece, word)) && other != piece && other.origin == piece.origin && reaches?(other, name, depth - 1) }
  end

  def counted
    @functions.values.each do |piece|
      next unless result(piece) == "VALUE" && kinds(piece) == @likes.fetch("like_counted")

      list = names(piece).join(", ")
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern VALUE root_counted(#{@likes.fetch("like_counted").join(", ")}); return root_counted(#{list});", [], true)
    end
  end

  def removed
    @functions.values.each do |piece|
      next unless result(piece) == "VALUE" && kinds(piece) == @likes.fetch("like_removed")

      found = seen("part_removed", body(piece)) or next
      own, *rest = names(piece)
      next unless rest == [found[:id], found[:undef]]

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "extern VALUE root_removed(#{@likes.fetch("like_removed").join(", ")}); return root_removed(#{[own, *rest].join(", ")});", [], true)
    end
  end

  def reals
    @functions.values.each do |piece|
      found = seen("part_actual", body(piece)) or next
      target = callee(piece, found[:real]) or next
      next unless names(piece) == [found[:own]] && names(target).size == 1

      @facts[target.name] ||= Fact.new(target.name, target.source, "extern VALUE root_real(VALUE); return root_real(#{names(target).first});", [], true)
    end
  end

  def throughs
    called = @functions.values.flat_map { |piece| piece.source.scan(/,\s*(?:\w+\s*)?\(*\s*"((?:[^"\\]|\\.)+)"\s*\)*\s*,\s*\(*\s*(\w+)\s*\)*\s*,\s*\(*\s*\d+\s*\)/) }.to_h { |name, inner| [inner, name] }
    called.each do |entry, name|
      @near.fetch(entry, []).select { |piece| @owners[piece.name].to_i.positive? }.each do |piece|
        own, *rest = names(piece)
        found = body(piece).match(/\A\{ return (?<inner>\w+) \( #{own}(?<more>(?: , [^,;]+)+) \) ; \}\z/)
        other = found && callee(piece, found[:inner]) or next
        given = found[:more].split(" , ").drop(1)
        first, *kinds = Answer.parameters(other.source).map { |word, text| [word, text.sub(/\b#{word}\b\s*\z/, "").strip] }
        next unless result(other) == "VALUE" && [kinds.size, given.size].uniq == [rest.size] && kinds.any? { |_, kind| kind == "ID" }
        next unless kinds.zip(rest, given).all? { |(_, kind), word, text| kind == "VALUE" ? text == word : kind == "ID" && text.match?(/\A\w+ \( #{word} \)\z/) }

        list = kinds.map { |word, kind| kind == "ID" ? "rb_id2sym(#{word})" : word }.join(", ")
        @facts[other.name] ||= Fact.new(other.name, other.source, "if (root_asks(#{first.first})) return root_ask(#{first.first}, \"#{name}\", #{rest.size}, (const unsigned long[]){#{list}});", [])
      end
    end
  end

  def looks
    @functions.values.each do |piece|
      next unless @given[piece.name] && (found = body(piece).match(/\A\{ return (?<inner>\w+) \( (?<list>\w+ , \w+) , (?<none>.+) \) ; \}\z/))
      next unless names(piece).join(" , ") == found[:list] && found[:none].match?(/\bRUBY_Qnil\b/) && (target = callee(piece, found[:inner]))
      next unless kinds(piece) == %w[VALUE ID] && names(target).size == 3

      @facts[target.name] ||= Fact.new(target.name, target.source, "extern VALUE root_looked(VALUE, ID, VALUE); return root_looked(#{names(target).join(", ")});", [], true)
    end
  end

  def titles
    @functions.values.each do |piece|
      next unless @owners[piece.name] && names(piece).size == 1 && (found = seen("whole_named", body(piece))) && found[:own] == names(piece).first
      next unless (target = callee(piece, found[:tell])) && kinds(target).first == "VALUE" && names(target).size == 2

      @facts[target.name] ||= Fact.new(target.name, target.source, "extern VALUE root_named(VALUE, _Bool *); return root_named(#{names(target).join(", ")});", [], true)
    end
  end

  def pins
    @functions.values.each do |piece|
      own, *rest = names(piece)
      next unless own && result(piece) == "void"

      if rest.empty? && @given[piece.name] && (found = seen("part_pinned", body(piece))) && found[:own] == own && (target = callee(piece, found[:pin]))
        @facts[target.name] ||= Fact.new(target.name, target.source, "#{piece.name}(#{names(target).first}); return;", [], true)
      end
      if rest.empty? && seen("part_frozen", body(piece))&.[](:own) == own
        @facts[piece.name] ||= Fact.new(piece.name, piece.source, "if (RB_FL_ABLE(#{own})) ((struct RBasic *)root_view(#{own}, sizeof(struct RBasic)))->flags |= RUBY_FL_FREEZE; return;", [], true)
      end
      found = seen("part_hooked", body(piece)) or next
      next unless rest.include?(found[:place]) && (target = callee(piece, found[:mark])) && seen("part_reached", body(target))

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "if (#{found[:place]}) rb_gc_register_address(#{found[:place]});", [])
    end
  end

  def lifts
    ends = @functions.each_value.select { |piece| @given[piece.name] }.filter_map { |piece| (word = ending(piece, names(piece))) && [[word, names(piece).size, result(piece)], piece.name] }.to_h
    @functions.each_value do |piece|
      *own, last = Answer.parameters(piece.source)
      next if own.empty? || @given[piece.name] || !last.last.match?(/\A(?:unsigned )?int\b/) || !body(piece).match?(/\bfor \( [^;]*;[^;]*< #{last.first} ;/)

      other = result(piece) == "void" && ends[[ending(piece, own.map(&:first)), own.size, "void"]] or next
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "root_lift((int)#{last.first}); #{other}(#{own.map(&:first).join(", ")}); root_lift(-(int)#{last.first}); return;", [], true)
    end
  end

  def ending(piece, own)
    _, list = calls(body(piece)[/[^;{}]*; \}\z/].to_s).first
    list = list.to_a.last(own.size + 1)
    list.first if own.any? && list.size == own.size + 1 && list.drop(1) == own && list.first.match?(/\A\w+\z/)
  end

  def entries
    @functions.each_value do |piece|
      found = body(piece).match(/\A\{ (?:const )?(?<type>\w+) \* (?<held>\w+) = (?<look>\w+) \( (?<home>\w+) , (?<name>\w+) \) ; if \( ! \k<held> \) return (?<none>\w+) ; return (?<tell>\w+) \( \k<held> \) ; \}\z/) or next
      next unless names(piece) == [found[:home], found[:name]] && piece.source.match?(/\A[^{(]*\bint\b/)

      kind = nil
      teller = @methods.find { |item| @owners[item.name] == 0 && (kind = tells(item, found[:tell])) } or next
      maker = @methods.select { |item| @owners[item.name] == 1 }.min_by { |item| finds(item, found[:type], kind) || 1.0 / 0 }
      next unless maker && finds(maker, found[:type], kind)

      one, two = [maker, teller].map { |item| Answer.label(item.name) }
      text = "extern void *const #{one}, *const #{two}; if (!rb_method_boundp(#{found[:home]}, #{found[:name]}, 0)) return #{found[:none]}; return (int)rb_num2long(root_own(#{two}, root_own(#{one}, #{found[:home]}, 1, (const unsigned long[]){rb_id2sym(#{found[:name]}), 0}), 0, (const unsigned long[]){0}));"
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, text, [maker.name, teller.name], true)
    end
  end

  def tells(piece, name)
    calls(body(piece)).filter_map { |inner, list| callee(piece, inner) if list == [names(piece).first] }.filter_map do |other|
      body(other)[/& (\w+)/, 1] if body(other).match?(/\breturn #{name} \( \w+ -> \w+ \) ; \}\z/)
    end.first
  end

  def finds(piece, type, kind)
    calls(body(piece)).each do |name, list|
      next unless list.size > 1 && list.first == names(piece).first && (other = callee(piece, name))

      own = names(other).first
      next unless body(other).match?(/\b#{type} \* \w+ ;.*\b\w+ = \w+ \( #{own} , #{names(other)[1]}\b/) && within(other).any? { |item| body(item).match?(/& #{kind}\b/) }

      return list.drop(2).count { |item| item.match?(/\A[1-9(]*[1-9]/) }
    end
    nil
  end

  def within(piece)
    found = [piece]
    found.each { |item| calls(body(item)).each { |name, _| (other = @functions[[item.origin.to_s, name]]) && !found.include?(other) and found << other } }
  end

  def tolds
    @methods.each do |piece|
      found = body(piece).match(/\A\{ (?:int|long) (?<held>\w+) = (?<name>\w+) \( (?<own>\w+) \) ; return (?<told>[^;]*) ; \}\z/) or next
      next unless @owners[piece.name] == 0 && found[:own] == names(piece).first && found[:told].match?(/\b#{found[:held]}\b/)

      target = callee(piece, found[:name]) or next
      next unless names(target).size == 1 && target.source.match?(/\A[^{(]*\b(?:int|long)\b/)

      own = names(target).first
      add(target, "if (root_owned(#{Answer.label(piece.name)}, #{own})) return root_count(#{Answer.label(piece.name)}, #{own});", piece)
    end
  end

  def blocks
    @functions.each_value do |piece|
      next unless names(piece).empty?

      found = body(piece).match(/\b(?<block>\w+) = \w+ \( \w+ \) ; .*?(?<guard>if \( \k<block> = = 0 \) \{ [^{}]* \}) .*\bcase \w+ : return (?<tell>\w+) \( \k<block> \) ;/) or next
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "#{found[:guard].sub(/\bif \( \w+ = = 0 \)/, "if (!rb_block_given_p())")} return #{found[:tell]}(rb_block_proc());", [], true)
    end
  end

  def frameds
    @functions.each_value do |piece|
      found = @given[piece.name] ? nil : seen("whole_framed", body(piece)) or next
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "return (*#{found[:body]})(#{found[:given]});", [], true)
    end
  end

  def ranges
    @functions.each_value do |piece|
      found = body(piece).match(RANGED) or next
      rest = found[:rest].gsub(/\b\w+ \( & #{found[:room]} , ((?:& )?\w+) \)/) { "root_range(#{found[:block]}, #{$1})" }
      rest = rest.sub(/\bswitch \( \w+ \( & #{found[:room]} \) \) (?<round>\{(?:[^{}]|\g<round>)*\})/) { way($~[:round], found[:block], piece.name) || $& }
      rest = lambdas(rest) or next
      next if rest.match?(/\b#{found[:room]}\b/)

      head = found[:before][/\Aint [\w ,]+ ; /]
      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "#{head}VALUE #{found[:block]}; #{found[:guard].sub(/\bif \( \w+ = = 0 \)/, "if (!rb_block_given_p())")} #{found[:block]} = rb_block_proc(); #{rest.gsub("! =", "!=").gsub("= =", "==")}", [], true)
    end
  end

  def way(round, block, name)
    way = round[/\bcase \w+ : (?<way>\{ VALUE \w+ = #{block} ;(?:[^{}]|(?<round>\{(?:[^{}]|\g<round>)*\}))*\})/, "way"] or return
    left = round.sub(way, "")
    mark = left.match(MARKED)
    return if left.sub(mark.to_s, "").match?(/\bif\b/)

    @pairers |= [name] if mark
    @bits |= [Answer.set(mark)] if mark
    "#{"if (root_marks(#{block})) return #{mark[:told]}; " if mark}#{way}"
  end

  def lambdas(text)
    found = text.match(/(?<type>\w+) \* (?<held>\w+) ; [( ]*\k<held>[ )]* = \( \k<type> \* \) \w+ \( [( ]*(?<from>\w+)[ )]* \) \) ; /) or return text
    field = text[/\b#{found[:held]} - ?> ((?:\w+ \. )?\w+)/, 1] or return
    teller = @methods.find { |item| @owners[item.name] == 0 && body(item).match?(/\A\{ #{found[:type]} \* (\w+) ; .*; return [( ]*\1 - ?> #{Regexp.escape(field)} \) \?[^;]*Qtrue[^;]*; \}\z/) } or return
    text.sub(found[0], "").gsub(/\b#{found[:held]} - ?> #{Regexp.escape(field)}/, "RB_TEST(#{teller.name}(#{found[:from]}))")
  end

  def loads
    @functions.each_value do |piece|
      found = seen("part_loaded", body(piece)) or next
      next if @given.include?(found[:look]) || !names(piece).include?(found[:place]) || !body(piece).match?(/\bif \( ! #{found[:held]} \) \{.*\b\w+ \( #{found[:held]}\b[^;]*\) ; \}\z/)

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "{ root_load(#{found[:place]}); return; }", [], true)
    end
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

      copies(made)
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
      list.each_index.any? { |index| list[index].delete("() ") == own && (other = opener(piece, name)) && bares?(other, index) }
    end
  end

  def opener(piece, name) = (other = callee(piece, name)) && (!@given[name] || @readers.include?(name) || Unit.unadorned(other.source[/\A[^{]*/]).match?(/\*\s*#{name}\s*\(/)) ? other : nil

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
      list.each_index.any? { |index| list[index].delete("() ") == own && (other = opener(piece, name)) && opening?(other, index) }
    end
  end

  def handings
    @hands = {}
    @methods.each do |method|
      next unless @owners[method.name] == -1

      count, list, own = names(method)
      found = body(method).match(/\A\{ VALUE (?<made>\w+) , (?<word>\w+) = [^;]* ; if \( #{count} > 0 \) \{ -- #{count} ; \k<word> = \* #{list} \+\+ ; \} \k<made> = (?<hand>\w+) \( #{own} , \k<word> , #{count} , #{list} , 0 \) ;/) or next
      piece = callee(method, found[:hand])
      seen = []
      until piece.nil? || seen.include?(piece) || (made = body(piece).match(/\b(?<maker>#{@makers.join("|")}) \( (?<home>rb_c\w+) \)/))
        seen << piece
        name, given = calls(last(piece)).first
        piece = name && given.first(4) == names(piece).first(4) ? callee(piece, name) : nil
      end
      next unless made && names(piece).size == 6 && !@facts[piece.name]

      one, two, three, four, five, six = names(piece)
      @hands[method.name] = made[:maker]
      @facts[piece.name] = Fact.new(piece.name, piece.source, "extern unsigned long root_handed(void *, unsigned long, unsigned long, int, const unsigned long *, void *, int); if (root_makes(#{made[:home]})) { unsigned long handed = root_handed(#{Answer.label(method.name)}, #{one}, #{two}, #{three}, #{four}, (void *)#{five}, #{six}); if (handed) return handed; }", [method.name])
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

  def pairs
    @functions.each_value do |piece|
      found = body(piece).match(/\bfor \( (?<at>\w+) = 0 ; \k<at> < (?<count>\w+) ; \) \{ \w+ (?<key>\w+) = (?:\w+ \( \w+ , )?(?<list>\w+) \[ \k<at> \+\+ \](?: \))? ; \w+ (?<word>\w+) = \k<list> \[ \k<at> \+\+ \] ; (?<store>\w+) \( (?<own>\w+) , \k<key> , \k<word> \) ;/) or next
      place = callee(piece, found[:store]) or next
      last = stored(place, *names(place).first(3))
      asked = @methods.select { |method| @owners[method.name] == 2 && method.origin == piece.origin && under(method).key?(last.name) }
      next unless asked.size == 1

      given = [found[:own], found[:count], found[:list]]
      [[piece, given], *@functions.values.filter_map { |other| calls(body(other)).filter_map { |name, list| [other, given.map { |item| list[names(piece).index(item)] }] if name == piece.name && callee(other, name) == piece && list.sort == names(other).sort }.first }].each do |target, (own, count, list)|
        label = Answer.label(asked.first.name)
        @facts[target.name] ||= Fact.new(target.name, target.source, "if (root_owned(#{label}, #{own})) { long at; for (at = 0; at < #{count}; at += 2) root_own(#{label}, #{own}, 2, #{list} + at); return; }", [asked.first.name]) if result(target) == "void"
      end
    end
  end

  def unmade
    @twice = []
    @methods.each do |piece|
      next unless @owners[piece.name] == 0 && (own = names(piece).first) && !@facts[piece.name]

      made = seen("part_again", body(piece)) or next
      next unless made[:self] == own && last(piece).match?(/\A\w+ \( #{own} , #{made[:kept]} \)\z/)

      @twice << piece.name
      @facts[piece.name] = Fact.new(piece.name, piece.source, "extern int root_beside(unsigned long); if (root_beside(#{own}) && root_owned((void *)#{piece.name}, #{own})) return root_own((void *)#{piece.name}, #{own}, 0, (const unsigned long[]){0});", [])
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

  def parts
    walks = @facts.each_value.select { |fact| fact.text.include?("root_walk(") }.to_h { |fact| [@near.fetch(fact.name).first.origin, fact] }
    @functions.values.each do |piece|
      if seen("whole_walked", body(piece)) && (fact = walks[piece.origin])
        own = names(piece)
        from = names(@near.fetch(fact.name).first)
        text = fact.text.gsub(/\b(?:#{from.join("|")})\b/) { |word| own[from.index(word)] }.sub("return;", "return 0;")
        @facts[piece.name] ||= Fact.new(piece.name, piece.source, text, fact.methods)
      elsif (found = seen("whole_taken", body(piece))) && (fact = @facts[piece.name]) && (target = callee(piece, found[:name])) && !@facts[target.name]
        own, key, value = names(target)
        guard = fact.text[/\Aif \((root_owned\(\w+, )#{found[:self]}\)\)/, 1] or next
        @facts[target.name] = Fact.new(target.name, target.source, "extern unsigned long #{piece.name}(unsigned long, unsigned long); if (#{guard}#{own})) { unsigned long taken = #{piece.name}(#{own}, *#{key}); if (taken == root_none) return 0; if (#{value}) *#{value} = taken; return 1; }", fact.methods)
      end
    end
  end

  def changes
    @functions.values.each do |piece|
      next if @facts[piece.name] || !seen("whole_changed", body(piece))

      own, key, step, given = names(piece)
      near = @facts.values.select { |fact| @near.fetch(fact.name, []).first&.origin == piece.origin }
      has, get = near.filter_map { |fact| fact.text.match(/!root_truth\((\w+), .*?= root_own\((\w+), /)&.captures }.first
      gone = near.filter_map { |fact| fact.text[/unsigned long taken = (\w+)\(/, 1] }.first
      put = @methods.find { |other| stores?(other, piece) } or next
      next unless has && gone

      label = Answer.label(put.name)
      taking = near.find { |fact| fact.name == gone }.methods
      used = near.find { |fact| fact.text.include?("!root_truth(#{has}, ") }.methods
      @facts[piece.name] = Fact.new(piece.name, piece.source, "extern unsigned long #{gone}(unsigned long, unsigned long); if (root_owned(#{has}, #{own}) && root_owned(#{label}, #{own})) { unsigned long at = #{key}, held = 0; int known = root_truth(#{has}, #{own}, 1, (const unsigned long[]){#{key}, 0}), told; if (known) held = root_own(#{get}, #{own}, 1, (const unsigned long[]){#{key}, 0}); told = #{step}(&at, &held, #{given}, known); if (told == ST_CONTINUE) root_own(#{label}, #{own}, 2, (const unsigned long[]){at, held, 0}); else if (told == ST_DELETE && known) #{gone}(#{own}, #{key}); return known; }", [*used, *taking, put.name].uniq)
    end
  end

  def stores?(piece, table)
    own, key, value = names(piece)
    return false unless @owners[piece.name] == 2 && last(piece) == value

    calls(body(piece)).any? do |name, list|
      list.size == 4 && [own, key].each_with_index.all? { |word, place| list[place].delete("() ") == word } && list.last.match?(/\b#{value}\b/) && (inner = callee(piece, name)) && calls(body(inner)).any? { |word, _| word == table.name }
    end
  end

  def halves
    plain = @methods.select { |piece| [0, 1, -1].include?(@owners[piece.name]) }
    plain.each do |first|
      found = seen("whole_parted", body(first)) or next
      near = callee(first, found[:name]) or next
      second = plain.find { |piece| piece != first && @owners[piece.name] != 1 && (word = last(piece)) && body(piece).include?("; #{word} = #{found[:name]} ( #{self_of(piece).first} ) ;") } or next
      one, two = Answer.label(first.name), Answer.label(second.name)
      own, = names(near)
      asked = "root_own(#{one}, #{own}, 0, (const unsigned long[]){0})"
      @facts[near.name] ||= Fact.new(near.name, near.source, "if (root_owned(#{one}, #{own}) && root_owned(#{two}, #{own})) { VALUE part = #{asked}; return RB_NIL_P(part) ? root_own(#{two}, #{own}, 0, (const unsigned long[]){0}) : part; }", [first.name, second.name])
      flag = settled(found[:flag])
      @facts.each_value do |fact|
        place, whom = fact.text.match(/\(__builtin_constant_p\((\w+)\) && \1 == [^&]* && root_owned\(\w+, (\w+)\)\) return root_truth\(/)&.captures
        next if whom.nil? || fact.text.include?(one)

        fact.text << " if (__builtin_constant_p(#{place}) && #{place} == #{flag} && root_owned(#{one}, #{whom})) return RB_NIL_P(root_own(#{one}, #{whom}, 0, (const unsigned long[]){0})) ? 0 : #{place};"
        fact.methods << first.name
      end
      puts_in(plain, first)
    end
  end

  def puts_in(plain, near)
    plain.each do |piece|
      next unless @owners[piece.name] == 1 && piece.origin == near.origin

      own, given = names(piece)
      text = surely(piece)
      next if last(piece) != given || seen("part_put", text)

      name, = nested(text).find { |inner, list| list.map { |item| item.delete_prefix("( VALUE ) ") } == [own, given] && (other = callee(piece, inner)) && result(other) == "VALUE" && last(other) == names(other).first }
      next unless name

      setter = callee(piece, name)
      whom, word = names(setter)
      label = Answer.label(piece.name)
      @facts[setter.name] ||= Fact.new(setter.name, setter.source, "if (root_owned(#{label}, #{whom})) { root_own(#{label}, #{whom}, 1, (const unsigned long[]){#{word}, 0}); return #{whom}; }", [piece.name])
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

  def values
    @functions.each_value do |piece|
      found = body(piece).match(/\b(?:_Bool|bool|int) (?<told>\w+) = \( (?:_Bool|bool|int) \) (?<given>\w+) ;.*\bif \( \k<told> \) (?<taken>\{(?:[^{}]|\g<taken>)*\}) else (?<left>\{(?:[^{}]|\g<left>)*\})/) or next
      next unless names(piece).include?(found[:given]) && @instants.any? { |name| found[:taken].match?(/\) \w+ \( [^;]*\b#{name}\b/) } && @instants.none? { |name| found[:left].include?(name) }

      @facts[piece.name] ||= Fact.new(piece.name, piece.source, "#{found[:given]} = 0;", [])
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
