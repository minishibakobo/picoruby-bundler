require_relative "answer"

class Waits
  PIECE = /^(\w+)\s*\((?:[^(){};]|\([^(){};]*\))*\)\s*\{(.*?)^\}/m
  NAME = /\bMRB_SYM(?<kind>\w*)\s*\(\s*(?<name>\w+)\s*\)|"(?<text>[^"]+)"/
  MARKS = { "" => "", "_Q" => "?", "_B" => "!", "_E" => "=" }.freeze

  def initialize(source, border)
    @source = source
    @asked = File.read(border)[/\bparted\(void\)\s*\{\s*return\s+(\w+)\(/, 1]
  end

  def list = files.flat_map { |file| found(File.binread(file).gsub(%r{/\*.*?\*/}m, "")) }.uniq.sort

  private

  def files = Dir.glob(File.join(@source, "mrbgems", "**", "src", "**", "*.c")).sort.select { |file| File.binread(file).include?("#{@asked}(") }

  def found(text)
    calls = text.scan(PIECE).to_h { |name, body| [name, Answer.calls(body)] }
    words = text.scan(PIECE).to_h { |name, body| [name, body.scan(/\b(\w+)\s*\(/).flatten.uniq] }
    waiting = [@asked]
    while (more = words.keys.select { |name| !waiting.include?(name) && (words[name] & waiting).any? }).any?
      waiting |= more
    end
    homes = text.scan(/\b(\w+)\s*=\s*(\w+)(\([^;]*\))\s*;/).to_h { |place, name, round| [place, Answer.split(round[1..-2]).filter_map { |item| named(item) }.first] }
    calls.values.flatten(1).filter_map do |_, items|
      at = items.index { |item| waiting.include?(item.strip) } or next
      name = items.first(at).filter_map { |item| named(item) }.last or next

      home = items.first(at).map(&:strip).filter_map { |item| homes[item] || fields[item[/\Amrb\s*->\s*(\w+)\z/, 1]] }.first
      [home, name] if home
    end
  end

  def fields
    @fields ||= Dir.glob(File.join(@source, "mrbgems", "**", "src", "*.c")).sort.map { |file| File.binread(file) }.flat_map { |text| text.scan(/\bmrb->(\w+)\s*=\s*([^;]*);/) }.filter_map { |field, value| (name = named(value)) && [field, name] }.reverse.to_h
  end

  def named(item)
    found = NAME.match(item) or return
    found[:text] || (mark = MARKS[found[:kind]]) && "#{found[:name]}#{mark}"
  end
end
