require_relative "answer"

class Waits
  PIECE = /^(\w+)\s*\((?:[^(){};]|\([^(){};]*\))*\)\s*\{(.*?)^\}/m
  NAME = /\bMRB_SYM(?<kind>\w*)\s*\(\s*(?<name>\w+)\s*\)|"(?<text>[^"]+)"/
  MARKS = { "" => "", "_Q" => "?", "_B" => "!", "_E" => "=" }.freeze

  TABLE = /\bmrb_mt_entry\s+(\w+)\s*\[\s*\]\s*=\s*\{(.*?)^\s*\}\s*;/m

  def self.parted(border) = File.read(border).scan(/\bparted\(void\)\s*\{\s*return\s+(\w+)\(/).flatten

  def self.frames(border) = File.read(border)[/^#define FRAMES (.*)$/, 1].scan(/\w+/)

  def initialize(source, asked) = (@source, @asked = source, asked)

  def list = files.flat_map { |file| found(File.binread(file).gsub(%r{/\*.*?\*/}m, "")) }.uniq.sort

  private

  def files = Dir.glob(File.join(@source, "mrbgems", "**", "src", "**", "*.c")).sort.select { |file| (text = File.binread(file)) && @asked.any? { |name| text.include?("#{name}(") } }

  def found(text)
    calls = text.scan(PIECE).to_h { |name, body| [name, Answer.calls(body)] }
    words = text.scan(PIECE).to_h { |name, body| [name, body.scan(/\b(\w+)\s*\(/).flatten.uniq] }
    waiting = [*@asked]
    while (more = words.keys.select { |name| !waiting.include?(name) && (words[name] & waiting).any? }).any?
      waiting |= more
    end
    homes = text.scan(/\b(\w+)\s*=\s*(\w+)(\([^;]*\))\s*;/).to_h { |place, name, round| [place, Answer.split(round[1..-2]).filter_map { |item| named(item) }.first] }
    places = text.scan(/\b(\w+)\s*=\s*mrb\s*->\s*(\w+)\s*;/).to_h.transform_values { |field| fields[field] }.merge(homes)
    listed(text, calls, waiting, places) + calls.values.flatten(1).filter_map do |_, items|
      at = items.index { |item| waiting.include?(item.strip) } or next
      name = items.first(at).filter_map { |item| named(item) }.last or next

      home = items.first(at).map(&:strip).filter_map { |item| homes[item] || fields[item[/\Amrb\s*->\s*(\w+)\z/, 1]] }.first
      [home, name] if home
    end
  end

  def listed(text, calls, waiting, places)
    text.scan(TABLE).flat_map do |table, rows|
      names = Answer.calls(rows).filter_map { |_, items| named(items[1].to_s) if waiting.include?(items.first.to_s.strip) }
      next [] if names.empty?

      items = calls.values.flatten(1).map { |_, list| list.map(&:strip) }.find { |list| list.include?(table) } or next []
      home = items.take(items.index(table)).filter_map { |item| places[item] || fields[item[/\Amrb\s*->\s*(\w+)\z/, 1]] }.first
      home ? names.map { |name| [home, name] } : []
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
