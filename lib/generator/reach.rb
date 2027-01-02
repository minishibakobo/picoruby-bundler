require_relative "answer"

class Reach
  WORD = /[A-Za-z_]\w*/
  NEW = /\bstruct (R\w+) ?\*\)? ?(?:\w+ = )?[^;]{0,80}\w*new\w*obj\w*/i

  attr_writer :begins

  def place(homes, ups) = (@homes, @ups = homes, ups)

  def initialize(functions, final, methods, contents, asked, keeps, given, lost, facts)
    @keeps = keeps
    @near, @far = {}, {}
    functions.each do |place, name, source|
      @near[[place, name]] = source
      @far[name] ||= [place, name] unless source.match?(/\A[^{]*\bstatic\b/)
    end
    @tests = functions.filter_map { |_, name, source| name if source[/\A[^{]*/].then { |head| head.match?(/\benum\s+ruby_value_type\b/) && !Unit.unadorned(head).match?(/\A[^(]*\bvoid\b/) } }.uniq
    @shown = functions.flat_map { |_, _, source| source.scan(/\b(#{WORD})\s*=[^;"]{0,300}?"@\w+"/).flatten }.to_h { |name| [name, true] }
    @final = final.to_h { |name| [name, true] }
    @methods, @given, @lost, @facts = methods, given, lost, facts
    @begins, @homes, @ups, @up = [], {}, {}, {}
    @bodies, @opens, @fails, @strands, @stuck, @names = {}, {}, {}, {}, {}, {}
    widen(functions)
    contents -= asked.filter_map { |name| made(name) }
    @cast = /\(\s*(?:const\s+)?struct\s+(?:#{contents.join("|")})\s*\*\s*\)\s*(?<held>\((?:[^()]|\g<held>)*\)|#{WORD})|(?<behind>#{WORD})[\s)]*\+\s*sizeof\s*\(\s*struct\s+(?:#{contents.join("|")})\s*\)/
  end

  def stuck?(key)
    return @stuck[key] if @stuck.key?(key)

    @stuck[key] = false
    steps = calls(plain(body(key)))
    return false if steps.any? { |name, _| ends?(key, name) }

    @stuck[key] = steps.any? { |name, _| @lost[name] && !near?(key, name) || (other = find(key, name)) && other != key && !settled?(name) && (@lost[other] || stuck?(other)) }
  end

  def runs?(key, tag, words, known = {})
    return false if known[key]

    known[key] = true
    text = body(key)
    return true if text.match?(/\b\w+ ?- ?> ?(?:#{words.join("|")})\b/) && held(key, tag)

    calls(plain(text)).any? { |name, list| (other = find(key, name)) && list.any? { |item| (word = item.strip) == held(key, tag) || (inner = word[/\A(\w+) ?\(/, 1]) && @near.key?(near = find(key, inner)) && @near[near][/\A[^{]*/].match?(/(?:#{tag.source})\s*\*\s*#{inner}\b/) } && runs?(other, tag, words, known) }
  end

  def held(key, tag) = @near[key][/\A[^{]*/][/(?:#{tag.source})\s*\*\s*(\w+)/, 1]

  def owned(words, &opener)
    @opener = opener
    @owned = @near.filter_map { |(_, name), _| name if names([_, name]).empty? && body([_, name]).match?(/\A\{ ?return \w+\(rb_c(?:#{words.join("|")})\b[^;]*\); ?\}\z/i) }.uniq
  end

  def lost?(key) = @lost[key]

  def leans(key, kinds) = (@near.key?(key) ? names(key) : []).each_index.reject { |place| place == self_of(key) }.flat_map { |place| leaned(key, place, kinds, {}) }.uniq

  def leaned(key, place, kinds, known)
    return [] if known[[key, place]]

    known[[key, place]] = true
    return [] unless @near.key?(key) && (own = names(key)[place])

    held = aliases(body(key), own)
    calls(Reach.straight(body(key))).flat_map do |name, list|
      next [] unless list.any? { |item| bare(item, held) }

      list.filter_map { |item| kinds[item[/\A[(\s]*&[(\s]*(\w+)[)\s]*\z/, 1]] } +
        list.each_index.select { |index| bare(list[index], held) }.flat_map { |index| (other = find(key, name)) && other != key ? leaned(other, index, kinds, known) : [] }
    end
  end

  def vain?(key)
    @vain ||= {}
    return @vain[key] if @vain.key?(key)

    @vain[key] = false
    @vain[key] = calls(Reach.straight(body(key), true)).any? { |name, _| @lost[name] && !near?(key, name) || (other = find(key, name)) && other != key && (@lost[other] || !settled?(name) && (fails?(other) || vain?(other))) }
  end

  def never?(key) = @near.key?(key) && fails?(key)

  def works?(key) = !@near.key?(key) || !(kind(key).then { |kind| kind && kind != :opens } || stuck?(key))

  def strays?(key, place) = strands?(key, place, {})

  def shut
    @near.keys.select { |key| @methods[key.last] }.filter_map { |key| (kind = kind(key)) && [key, kind] }.to_h
  end

  private

  def kind(key)
    return :fails if fails?(key)
    return :strands if strands?(key, self_of(key), {})

    :opens if opens?(key, self_of(key))
  end

  def settled?(name) = @methods[name] || @facts[name]

  def widen(functions)
    asks = functions.select { |_, _, source| Unit.unadorned(source[/\A[^{]*/]).match?(/\A[^(]*\b(?:bool|_Bool|int)\b[^(]*\([^,]*\)\s*\z/) }.uniq { |_, name, _| name }.map { |place, name, _| [place, name] }
    loop do
      more = asks.select { |key| !@tests.include?(key.last) && body(key).scan(/\breturn\b[^;]*/).any? { |told| !told.include?("&&") && calls(told).any? { |name, list| @tests.include?(name) && list.any? { |item| bare(item, names(key).first(1)) } } } }
      break if more.empty?

      @tests |= more.map(&:last)
    end
  end

  def self_of(key) = { -1 => 2 }.fetch(@methods[key.last], 0)

  def entered(key)
    own = names(key).compact
    return body(key) if own.empty?

    body(key).sub(/\bwhile ?\( ?(?:\w+ ?\()+ ?\(*(?:#{own.map { |name| Regexp.escape(name) }.join("|")})\)*[\s)]*\) ?(?<block>\{(?:[^{}]|\g<block>)*\})/) { $~[:block][1..-2] }
  end

  def names(key) = @names[key] ||= Answer.parameters(@near[key]).map(&:first)

  def body(key) = @bodies[key] ||= @near[key][/\{.*/m].to_s.gsub(/^#.*$/, "").gsub(/\s+/, " ")

  def find(key, name)
    return if @given[name]

    near = [key.first, name]
    @near.key?(near) ? near : @far[name]
  end

  def near?(key, name) = @near.key?([key.first, name])

  def opens?(key, place, homes = @homes[key.last])
    mark = [key, place, homes]
    return @opens[mark] if @opens.key?(mark)

    @opens[mark] = false
    own = names(key)[place] or return false
    held = aliases(body(key), own)
    steps = calls(body(key))
    tests = ->(name, list) { @tests.include?(name) && list.any? { |item| bare(item, held) } }
    first = steps.none? { |name, _| ends?(key, name) } && steps.any? { |name, list| tests.(name, list) }
    steps = calls(Reach.straight(entered(key))).take_while { |name, list| !tests.(name, list) } if first

    @opens[mark] = !first && (body(key).to_enum(:scan, @cast).any? { ($~[:held] || $~[:behind]).scan(WORD).intersect?(held) } || hides?(key, held)) || steps.any? do |name, list|
      list.each_index.any? { |index| bare(list[index], held) && !ends?(key, name) && (other = find(key, name)) && other != key && (!settled?(name) || strange?(name, homes)) && opens?(other, index, homes) } ||
        (list.any? { |item| bare(item, held) } && list.any? { |item| item.to_s.match?(/\A#{WORD}\z/) && !names(key).include?(item) && (other = find(key, item)) && other != key && !settled?(item) && opens?(other, 0, homes) })
    end
  end

  def strange?(name, homes) = homes && !@facts[name] && @homes[name]&.all? { |home| @ups[home] && homes.all? { |own| @ups[own] && !up(own).include?(home) } }

  def up(home) = @up[home] ||= [home].tap { |list| list << @ups[list.last] while @ups[list.last] && !list.include?(@ups[list.last]) }

  def hides?(key, held) = hidden(key, held).any? { |name, _| set[name] && !born[name] }

  def born
    @born ||= @near.keys.select { |key| @begins.include?(key.last) }.flat_map do |key|
        flat = body(key)[1..-2]
        nil while flat.gsub!(/\{[^{}]+\}/, "{}")
      held = aliases(body(key), self_of(key).then { |place| names(key)[place] })
      flat.split(";").reject { |step| step.match?(/\{\}|\b(?:if|else|while|for|return)\b/) }.flat_map { |step| calls(step) }.filter_map do |name, list|
        list[1] if @keeps.include?(name) && list.size > 2 && bare(list.first.to_s, held) && list[1].to_s.match?(/\A#{WORD}\z/)
      end
    end.to_h { |name| [name, true] }
  end

  def hidden(key, held)
    calls(body(key)).filter_map do |name, list|
      next unless @keeps.include?(name) && bare(list.first.to_s, held) && list[1].to_s.match?(/\A#{WORD}\z/)

      [list[1], list.size > 2] if !names(key).include?(list[1]) && list[1].start_with?("id") && !@shown[list[1]]
    end
  end

  def set
    @set ||= begin
      found = {}
      seen = {}
      left = @near.keys.select { |key| @methods[key.last] }.map { |key| [key, self_of(key)] }
      while (mark = left.pop)
        next if seen[mark]

        seen[mark] = true
        key, place = mark
        own = names(key)[place] or next
        held = aliases(body(key), own)
        hidden(key, held).each { |name, sets| found[name] = true if sets }
        calls(body(key)).each do |name, list|
          list.each_index { |index| bare(list[index], held) && !ends?(key, name) && (other = find(key, name)) && !settled?(name) and left << [other, index] }
        end
      end
      found
    end
  end

  def made(name)
    seen = [@far[name]].compact
    seen.each do |key|
      kind = body(key)[NEW, 1] and return kind
      calls(body(key)).each { |inner, _| (other = find(key, inner)) && !seen.include?(other) and seen << other }
    end
    nil
  end

  def calls(text) = Answer.calls(text).flat_map { |name, list| [[name, list], *list.flat_map { |item| item.include?("(") ? calls(item) : [] }] }

  def ends?(key, name) = @final[name] || @near[[key.first, name]].to_s[/\A[^{]*/].to_s.match?(/\b_*[Nn]oreturn_*\b/)

  def bare(text, held) = held.include?(text.gsub(/\A[(\s]+|[)\s]+\z/, "").sub(/\A(?:VALUE|const VALUE|unsigned long)\s*\)\s*\(*\s*/, ""))

  def aliases(text, own) = [own, *text.scan(/\b(#{WORD}) = \(*#{own}\)* ?[;,]/).flatten]

  def fails?(key)
    return @fails[key] if @fails.key?(key)

    @fails[key] = false
    @fails[key] = calls(Reach.straight(entered(key))).any? { |name, _| @lost[name] && !near?(key, name) || (other = find(key, name)) && other != key && (@lost[other] || !settled?(name) && fails?(other)) }
    @fails[key] ||= calls(Reach.straight(entered(key))).any? { |name, list| (other = find(key, name)) && list.each_index.any? { |index| owned?(key, list[index]) && @opener.call(other, index) } }
  end

  def owned?(key, item)
    return true if (name = item[/\A(\w+) ?\( ?\)\z/, 1]) && @owned.include?(name)
    return false unless item.match?(/\A#{WORD}\z/) && !names(key).include?(item)

    given = body(key).scan(/\b#{item} = ([^;]*);/).flatten
    given.any? && given.all? { |text| (made = calls(text).map(&:first)).any? && made.all? { |name| @owned.include?(name) } }
  end

  def strands?(key, place, bound)
    mark = [key, place, bound]
    return @strands[mark] if @strands.key?(mark)

    @strands[mark] = false
    own = names(key)[place] or return false
    held = aliases(body(key), own)
    steps = calls(plain(body(key)))
    return false if steps.any? { |name, _| ends?(key, name) }

    @strands[mark] = steps.any? do |name, list|
      name = bound.fetch(name, name)
      next true if @lost[name] && !near?(key, name)
      next unless (other = find(key, name)) && other != key && !settled?(name)
      next true if @lost[other] || fails?(other)
      next if list.none? { |item| bare(item, held) }

      given = names(other).zip(list).filter_map { |inner, item| [inner, item] if item.to_s.match?(/\A#{WORD}\z/) && find(key, item) }.to_h
      outer?(other) || list.each_index.any? { |index| bare(list[index], held) && strands?(other, index, given) }
    end
  end

  def outer?(key) = names(key).one? && body(key).match?(/\breturn[^;]*->\s*flags\s*\)*\s*>>[^;]*;\s*\}\s*\z/)

  def plain(text)
    depth, line, lines = 0, [], []
    text.scan(Unit::TOKEN) do |word|
      depth -= 1 if word == "}"
      line << word if depth == 1 && !"{}".include?(word)
      depth += 1 if word == "{"
      next unless depth == 1 && [";", "}"].include?(word)

      lines << line.join.strip
      line = []
    end
    lines.reject { |item| item.match?(/\A(?:else|if|while|for|do|case|switch)\b/) || item.match?(/&&|\|\||\?/) }.join("\n")
  end

  def self.always(line)
    return line unless (round = line[/\A\s*(?:if|switch|while)\s*(?<round>\((?:[^()]|\g<round>)*\))/, "round"]) || line.match?(/\A\s*(?:else|if|while|for|do|case|switch)\b|&&|\|\||\?/)

    "#{round.split(/&&|\|\||\?/).first};" if round
  end

  EMPTY = /\Areturn\s+(?:\(+\s*VALUE\s*\)\s*RUBY_Q(?:nil|false)\s*\)*|\w+\s*\(\s*\))\s*;\z/m

  def self.straight(text, past = false)
    depth, line, lines, left, way = 0, [], [], false, nil
    text.scan(Unit::TOKEN) do |word|
      depth -= 1 if word == "}"
      left ||= %w[return goto].include?(word) && !line.join.match?(/\A\s*if\s*\(\s*!\s*#{WORD}\s*\)/)
      way = [] if past && word == "return"
      way&.push(word)
      line << word if depth == 1 && !"{}".include?(word)
      depth += 1 if word == "{"
      next unless depth == 1 && [";", "}"].include?(word)

      lines << line.join.strip
      left = false if way && lines.last.match?(/\Aif\b/) && way.join[/\A[^;]*;/].to_s.match?(EMPTY)
      way = nil
      break if left

      line = []
    end
    lines.filter_map { |line| always(line) }.join("\n")
  end
end
