require_relative "crew"
require_relative "syntax"
require_relative "unit"

class Marks
  Write = Data.define(:record, :field, :bits, :function, :condition, :step)
  Read = Data.define(:record, :field, :bits, :function, :place)
  Told = Data.define(:text, :cases)
  SETS = /(?:->|\.)\s*\w+[\s)]*(?:\|\s*=|=(?!\s*=))/
  KIND = "root_kind_here"
  PLACE = "root_mark_here_"

  def initialize(units, machine, &kept)
    @written = gather(machine, SETS, kept) { |name, tree, text| Writer.new(name, tree, text).list }.flatten(1)
    fields = /(?:->|\.)\s*(?:#{@written.map(&:field).uniq.join("|")})\b/
    words = @written.flat_map { |write| write.bits.grep(String) + (write.bits.grep(Integer).any? || write.bits.empty? ? [write.field] : []) }.uniq
    told = ->(piece) { words.any? { |word| (piece.source || piece.text).include?(word) } }
    @told = @written.empty? ? {} : gather(units, fields, told) { |name, tree, text| Reader.new(name, tree, text, @written).then { |reader| [name, [reader.list, reader.told]] if reader.list.any? } }.compact.to_h
    @carried = []
  end

  def steps(name)
    own = of(name)
    own.map(&:step).uniq if own.any? && own.all? { |write| write.condition && readers(write).any? }
  end

  def carry(name)
    of(name).map do |write|
      @carried |= [write]
      "#{number(write)} * !!(#{write.condition})"
    end.join(" | ")
  end

  def sets?(name) = of(name).any?

  def read(name, block)
    reads, told = @told[name]
    return unless reads&.any? { |one| number(one).positive? }

    other = told.cases.find { |_, names| names.include?(block) }&.first
    own = told.cases.find { |_, _, read| read }&.first
    return if told.text.include?(KIND) && !(other && own)

    text = told.text.gsub(KIND, "(root_marks(#{block}) ? #{own} : #{other})")
    reads.reduce(text) { |line, one| line.sub("#{PLACE}#{one.place}", "(root_marks(#{block}) & #{number(one)})") }
  end

  def left(made) = @carried.flat_map { |write| (readers(write) - made).map { |name| "#{write.function} sets what #{name} reads" } }.uniq

  private

  def of(name) = @written.select { |write| write.function == name }

  def readers(write) = @told.select { |_, (reads, _)| reads.any? { |read| same?(write, read) } }.keys

  def same?(write, read) = write.record == read.record && write.field == read.field && (write.bits == read.bits || (write.bits & read.bits).any?)

  def number(one) = @carried.each_with_index.sum { |write, index| same?(write, one) ? 2 << index : 0 }

  def gather(units, shape, kept)
    seen = {}
    work = units.filter_map do |unit|
      names = unit.functions.select { |piece| !seen[piece.name] && (piece.source || piece.text).match?(shape) && kept.call(piece) }.map(&:name).uniq
      names.each { |name| seen[name] = true }
      [unit, names] if names.any?
    end
    Crew.map(work) do |unit, names|
      read = nil
      Tree.of(unit, names) { |text| read = text }.map { |name, tree| yield(name, Syntax.new(tree), read) }
    end.flatten(1)
  end

  class Seen
    def initialize(name, tree, text) = (@name, @tree, @text = name, tree, text)

    private

    def source(part) = @text.byteslice(*range(part).then { |from, to| [from, to - from] })

    def range(part) = part.node["range"].then { |range| [range.dig("begin", "offset"), range.dig("end", "offset") + range.dig("end", "tokLen")] }

    def member(part)
      found = part.bare
      return unless found.kind == "MemberExpr" && (own = found.parts.first)

      words = (own.node.dig("type", "desugaredQualType") || own.type).delete("*").split - %w[const volatile struct]
      [words.join(" "), found.name]
    end

    def truth?(part) = part.bare.type.to_s.match?(/\A(?:_Bool|bool)\z/)

    def bits(part)
      found = part.bare
      case found.kind
      when "IntegerLiteral" then found.node["value"].to_i.then { |value| (0...value.bit_length).select { |at| value[at] == 1 } }
      when "DeclRefExpr" then found.node.dig("referencedDecl", "kind") == "EnumConstantDecl" ? [found.name] : []
      when "BinaryOperator"
        first, second = found.parts
        case found.node["opcode"]
        when "|" then bits(first) | bits(second)
        when "<<" then second.bare.kind == "IntegerLiteral" ? bits(first).grep(Integer).map { |at| at + second.bare.node["value"].to_i } : []
        else []
        end
      else []
      end
    end
  end

  class Writer < Seen
    def list = walk(@tree.body, [], nil)

    private

    def walk(part, asked, step)
      case part.kind
      when "IfStmt"
        condition, way, other = part.parts
        whole = step || (part if other.nil? && only?(way))
        walk(way, [*asked, condition], whole) + (other ? walk(other, [*asked, nil], nil) : [])
      when "ForStmt", "WhileStmt", "DoStmt", "SwitchStmt", "LabelStmt" then part.parts.flat_map { |inner| walk(inner, [*asked, nil], nil) }
      when "CompoundStmt" then part.parts.flat_map { |inner| walk(inner, asked, step) }
      else
        found = write(part) or return part.parts.flat_map { |inner| walk(inner, [*asked, nil], nil) }
        place, set, more = found
        [Write.new(record: place.first, field: place.last, bits: set, function: @name, condition: condition([*asked, *more]), step: step ? source(step) : source(part))]
      end
    end

    def only?(part) = part.kind == "CompoundStmt" ? part.parts.all? { |inner| only?(inner) } : !write(part).nil?

    def write(part)
      first, second = part.parts
      place = first && member(first)
      return unless place

      if part.kind == "CompoundAssignOperator" then part.node["opcode"] == "|=" ? set(place, second) : nil
      elsif part.kind == "BinaryOperator" && part.node["opcode"] == "="
        value = second.bare
        own = value.parts.index { |one| member(one) == place } if value.kind == "BinaryOperator" && value.node["opcode"] == "|"
        if own then set(place, value.parts[1 - own])
        elsif truth?(first) then [place, [], [second]]
        end
      end
    end

    def set(place, value)
      found = value.bare
      if found.kind == "ConditionalOperator"
        asked, way, other = found.parts
        other.bare.kind == "IntegerLiteral" && other.bare.node["value"] == "0" && bits(way).any? ? [place, bits(way), [asked]] : nil
      else
        bits(found).any? ? [place, bits(found), []] : nil
      end
    end

    def condition(list)
      return if list.any?(&:nil?) || list.flat_map(&:all).any? { |part| part.kind == "DeclRefExpr" && !%w[ParmVarDecl EnumConstantDecl].include?(part.node.dig("referencedDecl", "kind")) }

      list.empty? ? "1" : list.map { |part| "(#{source(part)})" }.then { |parts| parts.size == 1 ? source(list.first) : parts.join(" && ") }
    end
  end

  class Reader < Seen
    def initialize(name, tree, text, written)
      super(name, tree, text)
      @fields = written.group_by { |write| [write.record, write.field] }
      @list, @edits = [], []
      look(@tree.body)
    end

    attr_reader :list

    def told
      spare
      cases = kinds
      from, to = range(@tree.body)
      edits = @edits.reject { |one| @edits.any? { |other| !other.equal?(one) && other[0] <= one[0] && other[1] >= one[1] } }.sort_by(&:first).reverse
      text = edits.reduce(@text.byteslice(from, to - from)) { |line, (first, last, word)| line.byteslice(0, first - from) + word + line.byteslice(last - from..) }
      Told.new(text: text, cases: cases)
    end

    private

    def look(part)
      found = read(part)
      return part.parts.each { |inner| look(inner) } unless found

      @list << Read.new(record: found[0].first, field: found[0].last, bits: found[1], function: @name, place: @list.size)
      @edits << [*range(part), "#{PLACE}#{@list.size - 1}", part]
    end

    def read(part)
      if part.kind == "BinaryOperator" && part.node["opcode"] == "&"
        own = part.parts.index { |one| @fields[member(one)] } or return
        set = bits(part.parts[1 - own])
        [member(part.parts[own]), set] if set.any?
      elsif part.kind == "MemberExpr" && @fields[member(part)]&.any? { |write| write.bits.empty? } then [member(part), []]
      end
    end

    def spare
      inside = @edits.flat_map { |_, _, _, part| part.all }.select { |part| part.kind == "DeclRefExpr" }.map(&:name).tally
      every = @tree.body.all.select { |part| part.kind == "DeclRefExpr" }.map(&:name).tally
      @tree.body.all.select { |part| part.kind == "DeclStmt" && part.parts.size == 1 && inside[part.parts.first.name] && inside[part.parts.first.name] == every[part.parts.first.name] }.each { |part| @edits << [*range(part), "", part] }
    end

    def kinds
      ways = @tree.body.all.select { |part| part.kind == "SwitchStmt" }.find { |part| @edits.any? { |edit| within?(edit, part) } } or return []
      @edits << [*range(ways.parts.first), KIND, ways.parts.first]
      groups = ways.body.parts.slice_before { |part| %w[CaseStmt DefaultStmt].include?(part.kind) }.select { |first, *| first.kind == "CaseStmt" }
      groups.map { |group| [source(group.first.parts.first), group.flat_map(&:all).select { |part| part.kind == "DeclRefExpr" }.map(&:name).uniq, group.any? { |part| @edits.any? { |edit| within?(edit, part) } }] }
    end

    def within?(edit, part) = range(part).then { |from, to| edit[0] >= from && edit[1] <= to }
  end
end
