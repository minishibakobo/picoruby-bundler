require_relative "answer"
require_relative "unit"

class Maker
  attr_reader :source

  def initialize(source) = @source = source

  ALLOCATE = /\b(?:MRB_OBJ_ALLOC|mrb_obj_alloc)\z/

  def machine = @machine ||= Dir.glob(File.join(@source, "mrbgems", "**", "src", "vm.c")).map { |file| File.dirname(file) }.min_by(&:size)

  def made
    @made ||= begin
      pieces = Dir.glob(File.join(machine, "*.c")).sort.flat_map { |file| File.binread(file).gsub(%r{/\*.*?\*/}m, "").gsub(/^\s*#.*$/, "").scan(/^(\w+)\s*(\((?:[^(){};]|\([^(){};]*\))*\))\s*\{(.*?)^\}/m) }
      routes = pieces.flat_map { |name, head, body| Answer.calls(body).flat_map { |given, list| found(given, list) }.map { |type, home| [name, head, type, home] } }
      open = routes.filter_map { |name, head, type, home| (place = words(head).index(home)) && [name, place, type] }
      loop do
        more = pieces.flat_map { |name, head, body| Answer.calls(body).flat_map { |given, list| open.filter_map { |inner, place, type| (at = words(head).index(list[place].to_s.strip)) && [name, at, type] if inner == given } } }
        break if (more - open).empty?

        open |= more
      end
      types = pieces.flat_map { |_, head, body| Answer.calls(body).flat_map { |given, list| open.filter_map { |inner, place, type| type if inner == given && type.match?(/\AMRB_TT_\w+\z/) && list[place] && !words(head).include?(list[place].strip) && list[place].strip != "NULL" } } }
      texts = Dir.glob(File.join(machine, "*.c")).sort.map { |file| File.binread(file).gsub(%r{/\*.*?\*/}m, "") }
      fields = texts.flat_map { |text| Answer.calls(text.gsub("\\\n", " ")).flat_map { |name, list| found(name, list).filter_map { |_, home| home[/\A\(?mrb\)?\s*->\s*(\w+)\z/, 1] } } } | instant
      [fields.uniq.sort, types.uniq.sort]
    end
  end

  def instant
    @instant ||= File.binread(File.join(machine, "..", "include", "mruby", "class.h"))[/^mrb_class\s*\(.*?^\}/m].to_s.scan(/return\s+mrb\s*->\s*(\w+)\s*;/).flatten.uniq
  end

  def named
    texts = Dir.glob(File.join(machine, "*.c")).sort.map { |file| File.binread(file) }
    instant.filter_map { |field| (name = texts.lazy.filter_map { |text| text[/mrb->#{field}\s*=[^;]*?\bMRB_SYM\s*\(\s*(\w+)\s*\)/, 1] }.first) && [name, field] }.to_h
  end

  def givers(flags)
    @givers ||= Dir.glob(File.join(machine, "*.c")).sort.select { |file| File.binread(file).match?(/\b(?:#{named.values.join("|")})\b/) }.flat_map do |file|
      unit = Unit.preprocess(file, flags)
      kinds = unit.pieces.filter_map { |piece| piece.text.match(/\Atypedef\s+([\w\s]+?)\s+(\w+)\s*;\z/)&.captures }.to_h(&:reverse)
      unit.functions.flat_map do |piece|
        first, second, *more = Answer.parameters(piece.text)
        next [] if second.nil? || more.any? || !first.last.match?(/\bmrb_state\s*\*/) || piece.text.match?(/\A[^{]*\bstatic\b/)

        kind = second.last[/\A(.*?)\s*\b#{second.first}\z/m, 1].to_s.strip
        kind = kinds[kind] while kinds[kind]
        Answer.calls(piece.text[/\{.*/m]).flat_map { |name, list| found(name, list) }.filter_map { |_, home| (field = home[/->\s*(\w+)\z/, 1]) && [[field, kind], piece.name] }
      end
    end.reverse.to_h
  end

  def found(name, list) = name.match?(ALLOCATE) && list.size == 3 ? [[list[1].strip, list[2].strip]] : []

  def words(head) = head[1..-2].split(",").map { |item| item[/(\w+)\s*(?:\[\s*\])?\s*\z/, 1] }
end
