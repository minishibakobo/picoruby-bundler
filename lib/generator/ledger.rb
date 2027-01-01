require "fileutils"

class Ledger
  CONVERTED = "converted"
  ANSWERED = "answered by PicoRuby"
  FAILS = "raises an error with its name"
  OUT = "not in the output"

  Entry = Data.define(:origin, :name, :kind, :rule, :detail)

  def initialize(cruby, read, units, facts, ends)
    @cruby, @read, @units, @facts, @ends = cruby, read, units, facts, ends
    @finished = units.flat_map { |object, unit| unit.functions.select(&:source).map { |piece| [[object, piece.origin.to_s, piece.name], piece] } }.to_h
  end

  def entries = @entries ||= @read.flat_map { |object, unit| inside(object, unit) }.uniq.sort_by { |entry| entry.to_h.values }

  def faults(unread, symbols)
    found = entries.select { |entry| entry.kind.nil? }.map { |entry| "#{entry.name} of #{entry.origin} has no destination" }
    found += @finished.keys.map(&:first).uniq.reject { |object| @read.any? { |name, unit| name == object && inside(object, unit).any? } }.map { |object| "no function of #{object} was read" }
    found += unread.filter_map do |line|
      object, name, kind, text = line.split("\t", 4)
      case kind
      when "left" then "the copy of #{name.delete_suffix(Half::SUFFIX)} in #{object} leaves out: #{text}"
      when "rule" then "the rule that answers #{name} in #{object} does not compile: #{@facts[name]&.rule}"
      end
    end
    found + symbols.flat_map { |object, names| names.map { |name| [name, object] } }.group_by(&:first).select { |_, places| places.size > 1 }.map { |name, places| "#{name} has two destinations: #{places.map(&:last).join(" ")}" }
  end

  def write(path, unread, symbols, asked)
    @asked = asked
    faults = faults(unread, symbols)
    counts = entries.group_by { |entry| [entry.kind || "no destination", entry.rule] }.transform_values(&:size).sort_by { |(kind, rule), size| [kind, -size, rule.to_s] }
    lines = faults.map { |fault| "fault\t#{fault}" }
    lines += counts.map { |(kind, rule), size| "rule\t#{kind}\t#{rule}\t#{size}" }
    lines += entries.map { |entry| ["function", *entry.to_h.values].join("\t") }
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#{lines.join("\n")}\n")
    faults
  end

  private

  def inside(object, unit)
    machine = unit.pieces.any? { |piece| @cruby.machine?(piece.origin) }
    unit.functions.select { |piece| piece.nodes && piece.origin.to_s.start_with?(@cruby.root) }.map do |piece|
      kind, rule, detail = told(object, piece, machine)
      Entry.new(origin: piece.origin.to_s.delete_prefix("#{@cruby.root}/"), name: piece.name, kind:, rule: rule.to_s, detail: detail.to_s)
    end
  end

  def told(object, piece, machine)
    made = @finished[[object, piece.origin.to_s, piece.name]]
    return finished(made) if made

    unless piece.static?
      rule, kind = @ends.find { |_, _, names| names[piece.name] }
      return [kind, rule] if rule
    end
    return [OUT, "the part of CRuby that PicoRuby has in its own way"] if @cruby.replaced?(piece.origin)
    return [OUT, "the unit of the VM of CRuby, which nothing in the output calls"] if machine

    return [OUT, "a static function that nothing in the output calls"] if piece.static? && !@asked.fetch(object).include?(piece.name)

    [nil, nil]
  end

  def finished(piece)
    fact = @facts[piece.name]
    fact = nil unless fact && fact.source == piece.source && piece.text.include?(fact.text)
    return [ANSWERED, fact.rule, also(fact)] if fact&.whole
    return [FAILS, piece.rule] if piece.closed?

    parts = piece.state.is_a?(Array) ? piece.state.count(&:lost) : 0
    [CONVERTED, fact ? fact.rule : "convert", [also(fact), ("#{parts} statements raise an error with its name" if parts.positive?)].compact.join("; ")]
  end

  def also(fact) = fact && fact.more.any? ? "also fits #{fact.more.join(" ")}" : nil
end
