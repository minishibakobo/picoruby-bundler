require_relative "telling"

class Walking < Telling
  Walk = Struct.new(:target, :method, :places, :order, :size, :next, :other)

  def initialize(summaries, owners, given, marks, yields)
    super(summaries, owners, given, marks)
    @one, @many = yields
  end

  def facts
    walks.group_by(&:target).filter_map do |name, found|
      each = found.find { |walk| walk.next == walk.other } or next
      away = found.find { |walk| walk.next == each.next && walk.other != each.next && stops(walk).any? && walk.places == each.places }
      piece = yield(each.method, name) or next
      next unless piece.source.match?(/\A[^{(]*\bvoid\b[^{(]*\(/)

      [piece, text(each, away, Answer.parameters(piece.source).map(&:first)), [each, away].compact.map(&:method)]
    end
  end

  def stops(walk)
    @ends ||= [].tap do |found|
      @summaries.each do |summary|
        next unless summary.kinds.any? { |kind| kind.include?("(*") }

        last = Hash.new { |all, value| all[value] = [] }
        summary.roads.select(&:ended).each do |road|
          calls = road.steps.select { |step| step[0] == :call && step[2].is_a?(Array) && step[2][0] == :given }
          road.known.each { |told, yes| last[told[3]] << (told[2] == calls.last) if yes && told.is_a?(Array) && told[0] == :op && told[1] == "==" && calls.include?(told[2]) }
        end
        found << last.transform_values(&:all?) if last.any?
      end
    end
    near = @ends.select { |ends| ends[walk.other] == false }
    near.flat_map(&:keys).uniq.select { |value| value.is_a?(Integer) && near.all? { |ends| ends.fetch(value, true) } }
  end

  def walks
    @walks ||= @owners.keys.sort.flat_map do |name|
      count = @owners[name]
      next [] if count < -1 || !(summary = @summaries.of(nil, name)) || !summary.whole?

      own = [:given, count == -1 ? 2 : 0]
      @at = @summaries.place(name)
      roads = summary.roads.select(&:ended)
      roads.flat_map { |road| road.steps.filter_map { |step| walk(name, road, step, own) } }.uniq
    end
  end

  private

  def walk(name, road, step, own)
    return unless step[0] == :call && step[2].is_a?(String) && step.size == 6 && (target = seen(step[2])) && target.result == "void"

    list = step.drop(3)
    self_at, step_at = list.index(own), target.kinds.index { |kind| kind.include?("(*") }
    return unless self_at && step_at && (step_name = list[step_at].then { |item| item[1] if item.is_a?(Array) && %i[name at].include?(item[0]) })
    return unless (body = seen(step_name)) && body.whole? && road.steps.all? { |item| item == step || item[0] == :put || quiet?(item[2]) || (item.size == 3 && seen(item[2]) && seen(item[2]).result != "void") || (item.drop(3) == [own] && seen(item[2])&.result == "void") }

    told = body.roads.select(&:ended).map { |part| turn(part, body.kinds.size - 1) }
    return unless told.any? && told.all? && told.map(&:first).uniq.size == 1

    falsy, truthy = [1, 2].map { |place| told.filter_map { |item| item[place] }.uniq }
    return unless falsy.size == 1 && truthy.size == 1 && (falsy != truthy || told.all?(&:last))

    Walk.new(step[2], name, [self_at, step_at, ([0, 1, 2] - [self_at, step_at])[0]], told[0][0], body.kinds.size, falsy[0], truthy[0])
  end

  def turn(road, size)
    yields, rest = road.steps.select { |step| step[0] == :call }.partition { |step| @one.include?(step[2]) || @many.include?(step[2]) }
    return unless yields.size == 1 && road.told.is_a?(Integer) && rest.all? { |step| quiet?(step[2]) || seen(step[2])&.result == "void" }

    step, = yields
    list = @one.include?(step[2]) ? [step[3]] : Array.new(step[3].is_a?(Integer) ? step[3] : 0) { |index| road.steps.find { |item| item[0] == :put && item[1][1] == "#{step[4][1]}[#{index}]" }&.last }
    order = list.map { |item| item[1] if item.is_a?(Array) && item[0] == :given }
    return unless order.size == size && order.all? && order.uniq == order

    [order, (road.told if holds?(road, step, @marks[:nil])), (road.told if holds?(road, step, THING)), rest.all? { |item| quiet?(item[2]) }]
  end

  def text(each, away, names)
    stops = away ? stops(away) : []
    own, step, data = each.places.map { |place| names[place] }
    labels = [each, away].compact.map { |walk| Answer.label(walk.method) }
    words = Array.new(each.size) { |place| (at = each.order.index(place)) ? "list[#{at}]" : "kept[1]" }
    many = each.order.size
    head = "(unsigned long one, unsigned long more, int count, const unsigned long *list, unsigned long block) { long *kept = (long *)(more & ~1UL);"
    gone = "if (told == #{away.other}) { kept[4] = (long)realloc((void *)kept[4], kept[2]); while (kept[3] < kept[2]) ((char *)kept[4])[kept[3]++] = 0; ((char *)kept[4])[kept[2] - 1] = 1; return #{@marks[:nil]}; }" if away
    turn = "unsigned long turn#{head} int told; #{"VALUE pair[#{many}]; if (count == 1) { for (count = 0; count < #{many}; count++) pair[count] = rb_ary_entry(one, count); list = pair; }" if many > 1} if (kept[5]) return #{@marks[:nil]}; told = ((int (*)(#{(["unsigned long"] * each.size).join(", ")}))kept[0])(#{words.join(", ")}); kept[2]++; if (told == #{each.next}) return #{@marks[:nil]}; #{gone} #{"if (#{stops.map { |value| "told == #{value}" }.join(" || ")}) { kept[5] = 1; return #{@marks[:nil]}; }" if stops.any?} absent(\"#{each.target}\"); }"
    left = "unsigned long left#{head} long at = kept[2]++; return at < kept[3] && ((char *)kept[4])[at] ? #{@marks[:true]} : #{@marks[:false]}; }"
    call = ->(label, body) { "root_with(#{label}, #{own}, 0, (const unsigned long[]){0}, (void *)#{body}, (unsigned long)kept | 1);" }
    walked = call[labels[0], "turn"]
    walked = "#{left} int state = 0; unsigned long whole(unsigned long given) { #{walked} return given; } rb_protect((void *)whole, #{@marks[:nil]}, &state); kept[2] = 0; if (kept[3]) #{call[labels[1], "left"]} free((void *)kept[4]); if (state) rb_jump_tag(state);" if away
    guard = labels.map { |label| "root_owned(#{label}, #{own})" }.join(" && ")
    "if (#{guard}) { long kept[6] = {(long)#{step}, (long)#{data}, 0, 0, 0, 0}; #{turn} #{walked} return; }"
  end
end
