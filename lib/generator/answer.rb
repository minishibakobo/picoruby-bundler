require_relative "unit"

class Answer
  Fact = Struct.new(:name, :source, :text, :methods)

  CALL = /\b(?<name>[A-Za-z_]\w*)\s*(?<round>\((?:"(?:\\.|[^"\\])*"|[^()"]|\g<round>)*\))/
  NONE = /\A(?:[()\s*]|void\b)*\b0[)\s]*\z/
  MARK = /\A[^,]*\bunsigned int\b[\s)]*\w+[\s)]*\z/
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
    split(head[/\((.*)\)\s*\z/m, 1]).reject { |item| item == "void" }.map { |item| [item[/(\w+)\s*(?:\[\s*\])?\s*\z/, 1], item] }
  end

  def self.plain(text) = text[/\{.*\z/m].scan(Unit::TOKEN).reject { |word| word.match?(/\A\s/) }.join(" ")

  def initialize(units, owners, makers, opened, contents, shapes, given)
    @content = /\bstruct\s+(?:#{contents.join("|")})\b/
    @opened = /\bstruct\s+(?:#{opened.join("|")})\s*\*/
    empty, shapes = shapes.functions.reject { |piece| piece.origin.to_s.end_with?(".h") }.partition { |piece| piece.name.start_with?("empty_") }
    @empty = empty.map { |piece| Answer.plain(piece.text)[2..-3] }.uniq
    @shapes = shapes.to_h { |piece| [piece.name, shape(piece)] }
    @functions = {}
    units.each { |unit| unit.functions.each { |piece| @functions[[piece.origin.to_s, piece.name]] ||= piece if piece.source } }
    @near = @functions.values.group_by(&:name)
    @bodies = {}.compare_by_identity
    @owners, @makers, @given = owners, makers, given
    @facts = {}
    @methods = owners.keys.sort.flat_map { |name| @near.fetch(name, []) }
    truths
    outs
    counts
    absences
    walks
    makings
    marks
    places
    searches
    requires
  end

  def seen(kind, text) = @shapes.filter_map { |name, pattern| pattern.match(text) if name.start_with?(kind) }.first

  private

  def shape(piece)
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

  def body(piece) = @bodies[piece] ||= @empty.reduce(Answer.plain(piece.source)) { |text, part| text.gsub("#{part} ", "") }

  def self_of(piece)
    names = names(piece)
    @owners[piece.name] == -1 ? [names[2], names[0, 2]] : [names[0], names.drop(1)]
  end

  def calls(text) = text.to_enum(:scan, CALL).map { [$~[:name], Answer.split($~[:round][1..-2])] }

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
    answered("whole_mark") do |piece, target, own, words, extra|
      next if words.any? || extra.size != 1 || !extra.first.last.match?(MARK) || @owners[target.name] || target.source.match?(@opened)

      place, given = extra.first
      label = Answer.label(piece.name)
      fact = @facts[target.name] ||= Fact.new(target.name, target.source, +"", [])
      fact.text << " if (__builtin_constant_p(#{place}) && #{place} == #{given} && root_owned(#{label}, #{own})) return root_truth(#{label}, #{own}, #{listed([])}) ? #{place} : 0;"
      fact.methods << piece.name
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

  def requires
    @functions.each_value do |piece|
      found = seen("part_required", body(piece)) or next
      target = @functions[[piece.origin.to_s, found[:inner]]] or next
      asked = @methods.find { |item| @owners[item.name] == 1 && item.origin == piece.origin && leads?(item, piece) } or next
      own = names(target)[1]
      @facts[target.name] ||= Fact.new(target.name, target.source, "{ int told; if (root_asked(#{Answer.label(asked.name)}, #{own}, &told)) return told; }", [asked.name])
    end
  end

  def leads?(piece, target)
    word = names(piece).last
    seen = []
    until piece.nil? || seen.include?(piece)
      return true if piece.equal?(target)

      seen << piece
      name, list = calls(last(piece)).first
      return false unless name && list.first.to_s.match?(/\b#{word}\b/)

      piece = @functions[[piece.origin.to_s, name]]
      word = names(piece).first if piece
    end
    false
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

  def last(piece) = body(piece)[/\breturn ([^;]*) ; \}\z/, 1].to_s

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
      @functions.each_value do |other|
        next unless other.origin == made.first.origin && other.source.match?(/\A[^{]*\bVALUE\s+#{other.name}\b/)

        list = Answer.parameters(other.source)
        next unless list.first && list.count { |_, item| item.match?(/\bVALUE\b/) } == 1 && list.first.last.match?(/\AVALUE\b/) && list.none? { |_, item| item.include?("*") }
        next unless last(other).match?(/\b(?:#{made.map(&:name).join("|")}) \( #{list.first.first}\b/)

        add(other, "if (root_makes(#{list.first.first})) return root_make(#{list.first.first});")
      end
    end
  end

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
