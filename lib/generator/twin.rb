require_relative "answer"

class Twin
  ROUND = /(?<round>\((?:[^()]|\g<round>)*\))/
  BRACE = /(?<brace>\{(?:[^{}]|\g<brace>)*\})/
  STEP = /\A\{ ?(?<name>\w+) ?#{ROUND} ?; ?\}\z/
  TAIL = /\A\{ ?return (?<name>\w+) ?#{ROUND} ?; ?\}\z/
  ASIDE = /\A\{ ?(?:const )?struct \w+ ?\* ?(?<held>\w+) = (?<asked>\w+) ?#{ROUND} ?; ?if ?(?=\( ?\k<held> ?&& )\g<round> ?#{BRACE} ?else ?(?<rest>\{.*\}) ?\}\z/

  attr_reader :text, :told

  ENTERED = /"([^"]+)"\s*\)*\s*,\s*\(*\s*(\w+)\s*\)*\s*,\s*\(*\s*-1\s*\)/

  def initialize(told, given, lost, entered, checks = {})
    @checks = checks
    @told, @entered = told, entered
    @given = given
    kinds = told.select { |name, _| given[name] }.group_by { |_, source| Answer.parameters(source).size }
    @text = (lost & told.keys).sort.filter_map do |name|
      first, *rest = Answer.parameters(told[name]).map(&:first)
      framed = yield("whole_framed", Answer.plain(told[name])) and next "#{told[name][/\A[^{]*/]}{ return (*#{framed[:body]})(#{framed[:given]}); }"
      checked = rest.empty? && first.nil? && checked(name) and next "#{told[name][/\A[^{]*/]}{ #{checked}(); }"
      carried = carried(name) and next carried
      asked = asked(name) and next "#{told[name][/\A[^{]*/]}#{asked}"
      aside = aside(told[name]) and next "#{told[name][/\A[^{]*/]}#{aside}"
      next if rest.empty?

      missed = missed(name, kinds) and next missed
      open = plain(told[name], rest, first)
      other, = kinds.fetch(rest.size, []).find { |_, source| plain(source, Answer.parameters(source).map(&:first)) == open }
      "#{told[name][/\A[^{]*/]}{ return #{other}(#{rest.join(", ")}); }" if other
    end.join("\n")
  end

  private

  def tail(name) = (found = squeezed(told[name]).match(TAIL)) && [found[:name], Answer.split(found[:round][1..-2])]

  def asked(name)
    own = Answer.parameters(told[name]).map(&:first)
    target, list = tail(name)
    return unless target && own.size == 3 && (own - list).empty? && list.size > 3

    method = @entered.find do |other, _|
      next unless told[other] && other != name && (found = tail(other)) && found.first == target && found.last.size == list.size

      names = own.zip(Answer.parameters(told[other]).map(&:first)).to_h
      list.zip(found.last).all? { |one, two| names.key?(one) ? names[one] == two : one == two || (one.match?(/\A\d+\z/) && Answer.calls(two).any? { |_, given| given.empty? }) }
    end
    "{ return rb_funcall_passing_block(#{own[2]}, rb_intern(#{method.last.dump}), #{own[0]}, #{own[1]}); }" if method
  end

  def checked(name, depth = 3)
    return unless told[name][/\A[^{]*/].match?(/\bvoid\s+#{name}\s*\(/)

    list = Answer.calls(squeezed(told[name])).select { |inner, given| given.size == 1 && given.first.match?(/\A\w+\z/) && inner != name }.map(&:first)
    list.each do |inner|
        same = @checks[inner] || (depth > 0 && told[inner] && checked(inner, depth - 1)) and return same
    end
    nil
  end

  def carried(name)
    return unless told[name][/\A[^{]*/].match?(/\bvoid\s+#{name}\s*\(/)

    text = squeezed(told[name])
    while (step = text.match(STEP)) && (inner = told[step[:name]])
      text = worded(squeezed(inner), Answer.parameters(inner).map(&:first).zip(Answer.split(step[:round][1..-2])).to_h)
    end
    asked = Answer.calls(text).map(&:first).uniq
    return unless asked.size == 1 && (kind = told[asked.first].to_s[/\A\s*([\w\s]+?)\s*\*\s*#{asked.first}\s*\(\s*void\s*\)/, 1])

    "static #{kind} hold_#{name};\n#{told[name][/\A[^{]*/]}#{text.gsub(/\b#{asked.first} ?\( ?\)/, "(&hold_#{name})")}"
  end

  def missed(name, kinds)
    *rest, last = Answer.parameters(told[name]).map(&:first)
    return unless Answer.parameters(told[name]).last.last.match?(/\AVALUE\b/)

    open = none(plain(told[name], [*rest, last])).gsub("@#{rest.size}", "RUBY_Qundef")
    other, = kinds.fetch(rest.size, []).find { |_, source| none(plain(source, Answer.parameters(source).map(&:first))) == open }
    "#{told[name][/\A[^{]*/]}{ VALUE kept = #{other}(#{rest.join(", ")}); return kept == (VALUE)RUBY_Qundef ? #{last} : kept; }" if other
  end

  def none(text) = text.gsub(/\( \( VALUE \) RUBY_Qundef \)/, "RUBY_Qundef")

  def aside(source)
    text = squeezed(source)
    while (tail = text.match(TAIL)) && (inner = @told[tail[:name]]) && !@given[tail[:name]]
      text = worded(squeezed(inner), Answer.parameters(inner).map(&:first).zip(Answer.split(tail[:round][1..-2])).to_h)
    end
    found = text.match(ASIDE)
    found[:rest] if found && !@given[found[:asked]]
  end

  def squeezed(source) = source[/\{.*/m].gsub(/^#.*$/, "").gsub(/\s+/, " ").strip

  def worded(text, words) = text.gsub(/(?<!->|- > |\.|\. )\b[A-Za-z_]\w*\b/) { |word| words.fetch(word, word) }

  def plain(source, names, first = nil)
    text = Answer.plain(source)
    8.times { text = opened(text) }
    marks = names.each_with_index.to_h { |name, index| [name, "@#{index}"] }
    marks[first] = "@now" if first
    now = text[/\b\w+ \( 1 \)/]
    text = text.gsub(now, "@now") if now && !first
    worded(text, marks)
  end

  def opened(text)
    text.gsub(Answer::CALL) do |call|
      name, list = $~[:name], Answer.split($~[:round][1..-2])
      source = @told[name] or next call
      inner = Answer.plain(source)[/\A\{ return ((?:(?!return\b|;).)*) ; \}\z/, 1] or next call
      names = Answer.parameters(source).map(&:first)
      next call unless names.size == list.size

      worded(inner, names.zip(list).to_h)
    end
  end
end
