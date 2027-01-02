require_relative "answer"

class Indexed
  Reader = Struct.new(:piece, :kind, :count)

  def initialize(units, machine, &seen)
    inner = machine.flat_map(&:functions).uniq(&:name)
    inner.each do |piece|
      next unless piece.text.size < 1000 && (found = seen.call("part_indexed", Answer.plain(piece.text)))

      calls = units.flat_map(&:functions).flat_map { |other| Answer.calls(Answer.plain(other.text)).filter_map { |name, list| list.last if name == piece.name } }.uniq
      readers = readers(inner, found) if calls.one?
      write(units, piece, found, readers, calls.first, inner) if readers&.any?
    end
  end

  private

  def readers(inner, found)
    names = inner.select { |piece| piece.text.size < 1000 && Answer.plain(piece.text).match?(index(found)) }.to_h { |piece| [piece.name, piece] }
    inner.flat_map do |piece|
      next [] unless names.keys.any? { |name| piece.text.include?(name) }

      Answer.plain(piece.text).split(/(?= case \w+ : )/).filter_map do |part|
        kind, count = part.match(/\A case (\w+) : \w+ \( \w+ , (\d+) , \w+ \) ;/)&.captures
        name = names.keys.find { |word| part.match?(/\b#{word} \(/) }
        Reader.new(names[name], kind, count.to_i) if kind && name
      end
    end.uniq(&:kind)
  end

  def index(found) = /\bunsigned int (?<name>\w+) = [^;{}]* \. #{found[:index]} ;/

  def body(reader, found)
    text = Answer.plain(reader.piece.text)
    kept, from = text.match(/\A\{ VALUE (\w+) = (\w+) -> \w+ ;/)&.captures
    names = Answer.parameters(reader.piece.text)
    return unless names.map(&:first).index(from) == 1 && names.size == reader.count + 2

    text = text.sub(/\A\{ VALUE \w+ = \w+ -> \w+ ;/, "{").sub(index(found)) { "unsigned int #{$~[:name]} = root_index();" }
    ["root_#{reader.piece.name}", "static VALUE root_#{reader.piece.name}(#{["VALUE #{kept}", *names.drop(2).map(&:last)].join(", ")}) #{text}"]
  end

  def write(units, piece, found, readers, open, inner)
    bodies = readers.to_h { |reader| [reader, body(reader, found)] }.compact
    needed = bodies.values.flat_map { |_, text| text.scan(/\b(\w+) \(/).flatten }.uniq.select { |name| inner.any? { |other| other.name == name && other.origin.to_s.end_with?(".h") } }
    unit = units.find { |other| (needed - other.functions.map(&:name)).empty? && other.functions.any? { |item| item.text.match?(/\b#{piece.name}\s*\(/) } } or return
    origin = unit.functions.find { |item| item.text.match?(/\b#{piece.name}\s*\(/) }.origin
    last = Answer.parameters(piece.text).last.first
    cases = bodies.map { |reader, (name, _)| "case #{reader.kind}: root_indexed(#{found[:klass]}, #{found[:id]}, (void *)#{name}, #{reader.count}, #{found[:number]}); return;" }
    text = "#{piece.text[/\A[^{]*/]}{ if (#{last} == #{open}) switch (#{found[:given]}) { #{cases.join(" ")} default: root_said(#{found[:klass]}, #{found[:id]}); break; } absent(\"#{piece.name}\"); }"
    bodies.each_value { |name, source| unit.pieces << Unit::Piece.new(source, :function, name, origin) }
    unit.pieces << Unit::Piece.new(text, :function, piece.name, origin)
  end
end
