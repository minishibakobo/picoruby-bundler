class Waits
  def initialize(built, asked) = (@built, @asked = built, asked)

  def list = @built.parts.flat_map { |part| found(part) }.uniq.sort

  private

  def found(part)
    functions = part.functions
    waiting = [*@asked]
    while (more = functions.select { |function| !waiting.include?(function.name) && function.words.intersect?(waiting) }.map(&:name)).any?
      waiting |= more
    end
    return [] if waiting.size == @asked.size

    calls = functions.flat_map(&:calls)
    listed(part, calls, waiting) + calls.filter_map do |_, items|
      at = items.index { |item| item&.first == :function && waiting.include?(item[1]) } or next
      name = items.first(at).filter_map { |item| item[1] if item&.first == :name }.last or next
      home = items.first(at).filter_map { |item| home(part, item) }.first
      [home, name] if home
    end
  end

  def listed(part, calls, waiting)
    part.tables.flat_map do |table, rows|
      names = rows.filter_map { |function, name| name if waiting.include?(function) }
      next [] if names.empty?

      items = calls.map(&:last).find { |list| list.any? { |item| item && item[1].to_s.split("/").last == table } } or next []
      home = items.take_while { |item| item.nil? || item[1].to_s.split("/").last != table }.filter_map { |item| home(part, item) }.first
      home ? names.map { |name| [home, name] } : []
    end
  end

  def home(part, item)
    return unless item

    kind, name = %i[near far].include?(item[0]) ? part.homes[item[1]] : item[0] == :field ? item : nil
    kind == :field ? fields[name] : name
  end

  def fields = @fields ||= @built.parts.flat_map(&:sets).reverse.to_h
end
