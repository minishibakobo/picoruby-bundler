class Maker
  ALLOCATE = "mrb_obj_alloc"

  def initialize(built) = @built = built

  def made
    @made ||= begin
      functions = @built.machine.flat_map { |part| part.functions.select { |function| function.told == true } }
      routes = functions.flat_map { |function| function.calls.filter_map { |name, list| [function.name, *list[1, 2]] if name == ALLOCATE } }
      open = routes.filter_map { |name, type, home| [name, home[1], type] if home&.first == :given && type }
      loop do
        more = functions.flat_map { |function| function.calls.flat_map { |name, list| open.filter_map { |inner, place, type| [function.name, list[place][1], type] if inner == name && list[place]&.first == :given } } }
        break if (more - open).empty?

        open |= more
      end
      types = functions.flat_map { |function| function.calls.flat_map { |name, list| open.filter_map { |inner, place, type| type[1] if inner == name && type[0] == :far && list[place] && list[place][0] != :given } } }
      fields = routes.filter_map { |_, _, home| home[1] if home&.first == :field } | instant
      [fields.uniq.sort, types.uniq.sort]
    end
  end

  def instant = @instant ||= @built.machine.flat_map(&:functions).select { |function| function.name == "mrb_class" }.flat_map { |function| function.told.is_a?(Array) ? function.told : [] }.uniq

  def named = @named ||= instant.filter_map { |field| (name = @built.machine.flat_map(&:sets).assoc(field)&.last) && [name, field] }.to_h

  def givers
    @givers ||= @built.machine.flat_map(&:functions).select { |function| function.told == true && !function.static && function.kinds.size == 2 && function.kinds[0] == "struct mrb_state *" }.flat_map do |function|
      function.calls.filter_map { |name, list| [[list[2][1], function.kinds[1]], function.name] if name == ALLOCATE && list[2]&.first == :field }
    end.reverse.to_h
  end
end
