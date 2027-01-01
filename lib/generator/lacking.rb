class Lacking
  attr_reader :found

  def initialize(summaries, given, lost, heads, undef_mark)
    @summaries, @undef = summaries, undef_mark
    forms = given.keys.sort.filter_map { |name| (form = form(name)) && [name, *form] }
    @found = lost.sort.filter_map do |name|
      next unless (head = heads[name]) && (summary = @summaries.of(nil, name)) && summary.result == "VALUE"

      last, list = form(name) || [name, Array.new(summary.kinds.size) { |place| [:given, place] }]
      place = list.each_index.select { |index| list[index].is_a?(Array) && summary.kinds[list[index][1]] == "VALUE" && returned?(last, index) }
      pair = place.lazy.filter_map { |index| (other = forms.find { |_, target, words| target == last && same?(list, words, index) }) && [index, other] }.first or next
      [name, head, pair[1][0], words(list, pair[1][2], summary.places.keys), summary.places.keys[list[pair[0]][1]]]
    end
  end

  def text = found.map { |_, head, other, words, last| "#{head}{ VALUE kept = #{other}(#{words.join(", ")}); return kept == (VALUE)#{@undef} ? #{last} : kept; }" }.join("\n")

  private

  def form(name)
    last, list = nil, nil
    while (summary = @summaries.of(nil, last || name)) && summary.whole? && summary.roads.size == 1 && (road = summary.roads[0]).steps == [road.told]
      step = road.told
      break unless step[0] == :call && step[2].is_a?(String) && step.drop(3).all? { |item| item.is_a?(Integer) || (item.is_a?(Array) && item[0] == :given) }

      list = step.drop(3).map { |item| item.is_a?(Array) && list ? list[item[1]] : item }
      last = step[2]
    end
    [last, list] if last && last != name
  end

  def same?(list, words, place)
    list.size == words.size && words[place] == @undef && list.each_with_index.all? { |item, index| index == place || item.is_a?(Array) == words[index].is_a?(Array) && (item.is_a?(Array) || item == words[index]) } && (kept = words.grep(Array)) == kept.uniq
  end

  def words(list, words, names) = words.zip(list).filter_map { |word, item| [word[1], names[item[1]]] if word.is_a?(Array) }.sort.map(&:last)

  def returned?(name, place, seen = [])
    return true if seen.include?([name, place])

    summary = @summaries.of(nil, name) or return false
    own = [:given, place]
    summary.whole? && summary.roads.any? { |road| road.told == own || road.steps.any? } && summary.roads.all? do |road|
      road.known.none? { |told, _| holds?(told, own) } && road.steps.all? do |step|
        next !holds?(step, own) unless step[0] == :call

        step.drop(3).each_with_index.all? { |item, index| item == own ? step[2].is_a?(String) && returned?(step[2], index, seen + [[name, place]]) : !(item.is_a?(Array) && item[0] != :call && holds?(item, own)) }
      end
    end
  end

  def holds?(item, own) = item == own || (item.is_a?(Array) && item[0] != :call && item.any? { |inner| holds?(inner, own) })
end
