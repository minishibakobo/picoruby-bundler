require_relative "summary"

class Telling
  Told = Struct.new(:target, :method, :list, :way, :count, :flags)

  THING = 2**40
  MOST = 2**64

  def self.marks(file, flags)
    Summary.taken(file, flags).filter_map { |name, part| [name[/\Amark_(\w+)\z/, 1].to_sym, Summary.made(name, part).roads.first.told] if name.start_with?("mark_") }.to_h
  end

  def initialize(summaries, owners, given, marks)
    @summaries, @owners, @given, @marks = summaries, owners, given, marks
  end

  def list
    @list ||= @owners.flat_map do |name, count|
      next [] if count < -1 || !(summary = @summaries.of(nil, name))

      @at = @summaries.place(name)
      told(summary, count)
    end
  end

  private

  def seen(name) = name.is_a?(String) ? @summaries.of(@at, name) : nil

  def told(summary, count)
    roads = summary.roads.select(&:ended)
    return [] unless summary.whole?

    own = count == -1 ? 2 : 0
    found = {}
    roads.each do |road|
      road.steps.each do |step|
        next unless step[0] == :call && step[2].is_a?(String) && seen(step[2]) && !@given[step[2]]

        list = step.drop(3).map { |item| named(item, own, count) }
        (found[[step[2], list]] ||= []) << [road, step] if list.count(:self) == 1 && list.all? { |item| item == :self || item.is_a?(Integer) || %i[arg id out].include?(item[0]) }
      end
    end
    found.filter_map do |(name, list), uses|
      words = list.filter_map { |item| item[1] if item.is_a?(Array) && item[0] != :out }
      next unless words == words.uniq && words.sort == [*0...words.size]

      next unless count == -1 || words.size == count
      next unless uses.all? { |road, step| alone?(road, step, own, count) } && covered?(summary.roads, uses, count, words.size)

      uses = uses.select { |road, _| fits?(road, words.size) } if count == -1
      way = way(uses, seen(name)) or next
      next unless opens?(name, list.index(:self))

      Told.new(name, summary.name, list, way, words.size, flags(uses.map(&:first), own, count, words))
    end
  end

  def covered?(roads, uses, count, size)
    roads.all? do |road|
      use = uses.find { |other, _| other.equal?(road) }
      use ? road.ended : (count == -1 && !fits?(road, size)) || nameless?(road)
    end
  end

  def renamed?(told)
    told.is_a?(Array) && told[0] == :call && told.size == 4 && seen(told[2])&.kinds == ["ID"] && told[3].is_a?(Array) && told[3][0] == :call && seen(told[3][2])&.result.to_s.match?(/\bID\z/)
  end

  def fits?(road, size)
    road.known.all? do |told, yes|
      next true unless told.is_a?(Array) && told[0] == :op && told[2] == [:given, 0] && told[3].is_a?(Integer)

      { "==" => size == told[3], "!=" => size != told[3], "<" => size < told[3], ">" => size > told[3], "<=" => size <= told[3], ">=" => size >= told[3] }.fetch(told[1]) == yes
    end
  end

  def nameless?(road)
    road.known.any? { |told, yes| told.is_a?(Array) && told[0] == :op && told[3] == 0 && (told[1] == "==") == yes && told[2].is_a?(Array) && told[2][0] == :call && seen(told[2][2])&.result.to_s.match?(/\bID\z/) }
  end

  def opens?(name, place)
    @opens ||= {}
    key = [@at, name, place]
    return @opens[key] if @opens.key?(key)

    @opens[key] = false
    summary = seen(name) or return false
    own = [:given, place]
    @opens[key] = summary.roads.any? do |road|
      [road.known.map(&:first), road.told, road.steps].any? { |part| touched?(part, own) } ||
        road.steps.any? { |step| step[0] == :call && step.drop(3).each_with_index.any? { |item, index| item == own && opens?(step[2], index) } }
    end
  end

  def touched?(part, own) = part.is_a?(Array) && ((%i[field load].include?(part[0]) && part[1] == own) || part.any? { |item| touched?(item, own) })

  def alone?(road, step, own, count)
    return true if step.any? { |item| item.is_a?(Array) && item[0] == :at && item[2].nil? } && holds?(road, step, 0) && !holds?(road, step, 1)
    return true if seen(step[2]).result == "VALUE" && holds?(road, step, @marks[:undef]) && !holds?(road, step, THING)

    kept = [:given, own]
    names = step.drop(3).map { |item| named(item, own, count) }.select { |item| item.is_a?(Array) && item[0] == :id }
    void = seen(step[2]).result == "void" || (!used?(road, step) && itself?(seen(step[2])))
    road.steps.all? do |item|
      next true if item == step || names.include?(named(item, own, count)) || (void && item == road.told && renamed?(item)) || (item == road.told && number?(item, step, seen(step[2]).result.to_s))
      next item[1][0] == :local unless item[0] == :call

      list = item.drop(3)
      quiet?(item[2]) || (seen(item[2])&.result == "void" && !lone?(item[2]) && !(item[1] > step[1] && quiet?(step[2])) && list.include?(kept) && (void ? step.size > 4 && list.all? { |word| word == kept || word.is_a?(Integer) } : list == [kept]))
    end
  end

  def lone?(name)
    @lone ||= begin
      at = @at
      found = @owners.flat_map do |method, count|
        next [] if count < -1 || !(summary = @summaries.of(nil, method))

        @at = @summaries.place(method)
        own = [:given, count == -1 ? 2 : 0]
        roads = summary.roads.select(&:ended).map { |road| road.steps.reject { |step| step[0] == :call ? quiet?(step[2]) : step[1][0] == :local } }
        names = roads.map { |deeds| deeds[0][2] if deeds.size == 1 && deeds[0][0] == :call && deeds[0].drop(3) == [own] }.uniq
        names.size == 1 && names[0] ? names : []
      end
      @at = at
      found.to_h { |item| [item, true] }
    end
    @lone[name]
  end

  def quiet?(name, seen = [])
    @quiet ||= {}
    return @quiet[[@at, name]] if @quiet.key?([@at, name])
    return true if seen.include?(name)

    summary = seen(name) or return @quiet[[@at, name]] = false
    roads = summary.roads.select(&:ended)
    @quiet[[@at, name]] = summary.whole? && roads.any? && roads.all? { |road| road.steps.all? { |step| step[0] == :call ? quiet?(step[2], seen + [name]) : step[1][0] == :local } }
  end

  def flags(roads, own, count, words)
    roads.map { |road| road.known.filter_map { |told, yes| [asked(told, own, count), yes] if asked(told, own, count) && !words.include?(asked(told, own, count)) } }.reduce(:&).to_a
  end

  def asked(told, own, count)
    return unless told.is_a?(Array) && told[0] == :op && told[1] == "!=" && told[3] == 0

    call = told[2]
    call[0] == :call && call.size == 4 && (item = named(call[3], own, count)).is_a?(Array) && item[0] == :arg ? item[1] : nil
  end

  def named(item, own, count)
    return item if item.is_a?(Integer)
    return [:other] unless item.is_a?(Array)

    case item[0]
    when :given
      return :self if item[1] == own

      count >= 0 ? [:arg, item[1] - 1] : [:other]
    when :load then count == -1 && item[1] == [:given, 1] && item.size == 3 ? [:arg, item[2] / @marks[:word]] : [:other]
    when :at then item[2] ? named(item[2], own, count) : [:out]
    when :out then item[3] ? named(item[3], own, count) : [:other]
    when :call
      words = item.drop(3).map { |word| named(word, own, count) }.select { |word| word.is_a?(Array) && word[0] == :arg }
      words.size == 1 && seen(item[2])&.result.to_s.match?(/\bID\z/) ? [:id, words[0][1]] : [:other]
    else [:other]
    end
  end

  def way(uses, target)
    kind = target.result.to_s.sub(/\A(?:static|inline|const| )+/, "")
    bare = uses.all? { |road, _| road.told.nil? || road.told.is_a?(Integer) || (road.told.is_a?(Array) && road.told[0] == :given) }
    bare &&= uses.map { |road, _| road.told }.uniq.size == 1
    return (:done if bare || uses.all? { |road, _| renamed?(road.told) }) if kind == "void"
    return :kept if bare && uses.none? { |road, step| used?(road, step) } && itself?(target)

    flag = uses[0][1].drop(3).grep(Integer).find(&:positive?) if kind == "VALUE"
    ways = uses.map { |road, step| one(road, step, kind, flag) }.uniq
    return ways[0] if ways.size == 1 && %i[same number].include?(ways[0])
    return :truth if ways.sort_by(&:to_s) == %i[no yes]
    return :found if ways.include?(:held) && (ways - [:held]).all? { |way| way == :absent }

    :undef if ways.include?(:same) && uses.any? { |road, _| handed?(road) } && (ways - [:same]).all? { |way| way == :absent }
  end

  def one(road, step, kind, flag)
    none, some = kind == "VALUE" && !flag ? [@marks[:undef], [@marks[:nil], THING]] : [0, flag ? [flag] : kind == "_Bool" ? [1] : [1, 2, 256, 2**31 - 1]]
    empty = holds?(road, step, none)
    full = some.all? { |value| holds?(road, step, value) }
    if kind == "VALUE" && !flag
      return :same if road.told == step && full
      return :absent if empty && some.none? { |value| holds?(road, step, value) }

      return
    end
    return :number if number?(road.told, step, kind) && empty && full
    return :held if road.told.is_a?(Array) && road.told.first(2) == [:out, step[1]] && full && !empty
    return :yes if road.told == @marks[:true] && full && !empty
    return unless empty && !full

    [@marks[:false], @marks[:nil], step].include?(road.told) ? :no : (:absent unless flag)
  end

  def holds?(road, step, given)
    road.known.all? do |told, yes|
      next true unless within?(told, step)

      value = value(told, [], step, given)
      !value.nil? && yes.equal?(value != 0)
    end
  end

  def within?(item, step) = item == step || (item.is_a?(Array) && item.any? { |inner| within?(inner, step) })

  def number?(told, step, kind)
    return false if kind.match?(/\*|\b(?:VALUE|ID|_Bool|double|float|struct|union)\b/)

    value(told, [], step, 1) == @marks[:one] && value(told, [], step, 1000) == @marks[:many]
  end

  def value(told, list, step = nil, given = nil, depth = 0)
    return given if step && told == step
    return told % MOST if told.is_a?(Integer)
    return if depth > 8 || !told.is_a?(Array)

    case told[0]
    when :given then list[told[1]]
    when :op
      sides = told.drop(2).map { |item| value(item, list, step, given, depth) }
      return if sides.any?(&:nil?)

      result = sides.size == 1 ? { "~" => ~sides[0], "-" => -sides[0], "!" => sides[0].zero? }[told[1]] : (sides[0].public_send(told[1], sides[1]) unless told[1] == "/" || told[1] == "%")
      result.is_a?(Integer) ? result % MOST : { true => 1, false => 0 }[result]
    when :call
      summary = seen(told[2]) or return
      words = told.drop(3).map { |item| value(item, list, step, given, depth) }
      road = summary.whole? && summary.roads.find { |item| item.ended && item.steps.all? { |inner| inner[0] == :call } && item.known.all? { |test, yes| (held = value(test, words, nil, nil, depth + 1)) && yes.equal?(held != 0) } }
      value(road.told, words, nil, nil, depth + 1) if road
    end
  end

  def handed?(road)
    told = road.told
    asks = road.known.any? { |test, _| test.is_a?(Array) && test[2].is_a?(Array) && test[2][0] == :call && test[2].size == 3 && @given[test[2][2]] }
    asks && told.is_a?(Array) && told[0] == :call && told.size == 4 && @given[told[2]] && told[3].is_a?(Array) && told[3][0] == :given
  end

  def used?(road, step) = [road.told, *road.known.map(&:first), *road.steps.reject { |item| item == step }].flatten(1).any? { |item| item == step }

  def itself?(target) = target.kinds.first == "VALUE" && target.whole? && target.roads.select(&:ended).then { |roads| roads.any? && roads.all? { |road| road.told == [:given, 0] } }
end

class Telling
  def marks = list.select { |item| item.way == :truth && item.count.zero? && item.list.size == 2 && item.list[1].is_a?(Integer) }.map(&:method)

  def facts
    list.group_by(&:target).filter_map do |name, told|
      piece = yield(told.first.method, name) or next
      text = lines(told, Answer.parameters(piece.source).map(&:first)) or next
      [piece, text, told.map(&:method)]
    end
  end

  private

  def lines(told, names)
    has = told.find { |item| item.way == :truth && item.list.last == 0 && item.count.positive? }
    texts = told.uniq { |item| [item.list, item.way] }.sort_by { |item| -item.list.count { |word| word.is_a?(Integer) } }.filter_map { |item| line(item, names, has) }
    texts << unread(told, names) if texts.any? && flagged(told).any?
    texts.join(" ") if texts.any?
  end

  def flagged(told) = told.select { |item| item.way == :truth && item.count.zero? && item.list.any? { |word| word.is_a?(Integer) && word.anybits?(@marks[:kind]) } }

  def unread(told, names)
    own, flag = names[told.first.list.index(:self)], names[flagged(told).first.list.index { |word| word.is_a?(Integer) }]
    guard = flagged(told).map { |item| "root_owned(#{Answer.label(item.method)}, #{own})" }.uniq.join(" || ")
    "if ((#{flag} & #{@marks[:kind]}UL) && !(((struct RBasic *)root_view(#{own}, sizeof(struct RBasic)))->flags & #{flag}) && (#{guard})) absent(\"#{told.first.target}\");"
  end

  def line(item, names, has)
    return if item.list.size != names.size || item.flags.any?

    own = names[item.list.index(:self)]
    words = Array.new(item.count) do |index|
      place = item.list.index { |word| word.is_a?(Array) && word[1] == index }
      item.list[place][0] == :id ? "rb_id2sym(#{names[place]})" : names[place]
    end
    fixed = item.list.each_with_index.filter_map { |word, place| [names[place], word] if word.is_a?(Integer) }
    label = Answer.label(item.method)
    given = "(#{label}, #{own}, #{words.size}, (const unsigned long[]){#{[*words, 0].join(", ")}})"
    guard = ["root_owned(#{label}, #{own})", *fixed.map { |place, value| "#{place} == #{value}" }]
    out = item.list.index([:out])
    act =
      case item.way
      when :same then "return root_own#{given};"
      when :done then "{ root_own#{given}; return; }"
      when :kept then "{ root_own#{given}; return #{own}; }"
      when :number then item.count.zero? ? "return root_count(#{label}, #{own});" : return
      when :undef then "{ int lost __attribute__((aligned(8))) = 0; unsigned long none(unsigned long one, unsigned long more, int count, const unsigned long *list, unsigned long block) { *(int *)(more & ~1UL) = 1; return #{@marks[:nil]}; } unsigned long got = root_with#{given.delete_suffix(")")}, (void *)none, (unsigned long)&lost | 1); return lost ? #{@marks[:undef]} : got; }"
      when :truth then "return root_truth#{given}#{" ? #{fixed.last.first} : 0" if fixed.any? { |_, value| value.positive? }};"
      when :found
        return unless has && out

        tells = Answer.label(has.method)
        guard << "root_owned(#{tells}, #{own})"
        "{ if (!root_truth(#{tells}, #{own}, #{words.size}, (const unsigned long[]){#{[*words, 0].join(", ")}})) return 0; if (#{names[out]}) *#{names[out]} = root_own#{given}; return 1; }"
      end
    return if out && item.way != :found

    "if (#{guard.join(" && ")}) #{act}"
  end
end
