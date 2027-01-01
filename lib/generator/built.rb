require "json"
require "shellwords"
require_relative "unit"
require_relative "crew"

class Built
  Part = Struct.new(:file, :functions, :sets, :homes, :tables, :brings, :asks, :fields)
  Function = Struct.new(:name, :static, :kinds, :words, :calls, :told, :result)
  SYMBOL = "MRB_SYM"
  MARKS = { "" => "", "_Q" => "?", "_B" => "!", "_E" => "=" }.freeze

  attr_reader :parts

  def initialize(list)
    entries = JSON.parse(File.read(list)).select { |entry| entry["file"].end_with?(".c") }.uniq { |entry| entry["file"] }.sort_by { |entry| entry["file"] }
    @parts = Crew.map(entries) { |entry| Built.read(entry) }
    @parts.each { |part| part.brings = part.brings.filter_map { |called, name| openers[called] && [openers[called], name] }.uniq }
  end

  def machine = @machine ||= parts.find { |part| part.functions.any? { |function| allocate.include?(function.name) } }.then { |part| parts.select { |other| File.dirname(other.file) == File.dirname(part.file) } }

  def allocate = @allocate ||= own.values.select { |function| !function.static && function.kinds.size == 3 && function.kinds[1].start_with?("enum ") && function.kinds[2] == "struct RClass *" }.map(&:name)

  def openers
    @openers ||= own.each_value.select { |function| function.kinds[1] && !function.kinds[1].start_with?("struct ") && function.result == "struct RClass *" }.filter_map do |function|
      seen = [function.name]
      seen.each { |name| seen.concat(own[name].calls.map(&:first).select { |inner| own[inner]&.result == "struct RClass *" } - seen) }
      kinds = seen.flat_map { |name| own[name].calls.filter_map { |called, list| list[1][1] if allocate.include?(called) && list[1]&.first == :far } }.uniq
      [function.name, kinds.first[/[^_]+\z/].downcase] if kinds.size == 1
    end.to_h
  end

  def own = @own ||= parts.flat_map(&:functions).select { |function| function.told == true }.to_h { |function| [function.name, function] }

  def self.read(entry)
    words = Shellwords.split(entry["command"])
    at = words.index("-o")
    flags = words.each_with_index.reject { |word, index| index == at || index == at + 1 || %w[-c -MMD].include?(word) || File.expand_path(word, entry["directory"]) == entry["file"] }.map(&:first)
    Reading.new(Unit.preprocess(entry["file"], [*flags, "-DMRB_PRESYM_ENUM"], entry["directory"]), entry["file"]).part
  end

  class Reading
    def initialize(unit, file)
      @types = Types.new([unit])
      @functions = unit.functions.select { |piece| piece.nodes }
      @unit, @file = unit, file
    end

    def part
      held = @functions.map { |piece| function(piece) }
      nodes = @functions.select { |piece| piece.origin == @file }.flat_map { |piece| piece.body.each.map { |node| [piece, node] } }
      sets = nodes.filter_map { |piece, node| [node.kids[0].name, named(node.kids[1])] if node.assign? && state?(node.kids[0]) && named(node.kids[1]) }
      homes = nodes.filter_map { |piece, node| home(piece, node) }.to_h
      tables = @unit.pieces.select { |piece| piece.kind == :variable && piece.origin == @file && piece.node.init }.map { |piece| [piece.node] } + nodes.map { |_, node| [node] if node.kind == :VarDecl && node.init }.compact
      tables = tables.flatten.filter_map { |node| (rows = rows(node.init)).any? && [node.name, rows] }.to_h
      Part.new(@file, held, sets, homes, tables, brings(nodes), asks(nodes), @types.members("mrb_state").map { |name, _, field| [name, field.type] })
    end

    private

    def function(piece)
      own = piece.parameters
      calls = piece.body.calls.map { |call| [call.called, call.given.map { |item| term(item, piece, own) }] }.select { |_, list| list.any? }
      told = piece.body.all(:ReturnStmt).filter_map { |step| step.kids[0]&.bare&.name if step.kids[0] && state?(step.kids[0].bare) }.uniq
      Function.new(piece.name, piece.static?, own.map { |item| @types.first_of(item.type) }, piece.body.names, calls, piece.origin == @file || told, @types.first_of(piece.result))
    end

    def term(item, piece, own)
      one = item.bare
      if one.kind == :DeclRefExpr && (at = own.index(one.home)) then [:given, at]
      elsif (name = named(one)) then [:name, name]
      elsif one.kind == :DeclRefExpr then [one.home ? :near : one[:of] == :FunctionDecl ? :function : :far, one.home ? "#{piece.name}/#{one.name}" : one.name]
      elsif state?(one) then [:field, one.name]
      end
    end

    def state?(node) = node.kind == :MemberExpr && node[:arrow] && @types.pointed(node.kids[0].type) == "mrb_state"

    def named(node)
      node.each do |one|
        return one.value[1..-2] if one.kind == :StringLiteral
        return symbol(one.name) if one.kind == :DeclRefExpr && one[:of] == :EnumConstantDecl && symbol(one.name)
      end
      nil
    end

    def symbol(name)
      mark, word = name.split("__", 2)
      return unless word && mark.start_with?(SYMBOL)

      MARKS[mark.delete_prefix(SYMBOL)]&.then { |last| "#{word}#{last}" }
    end

    def home(piece, node)
      place, value = node.kind == :VarDecl ? [node, node.init] : node.assign? && node.kids[0].kind == :DeclRefExpr ? [node.kids[0].home || node.kids[0].name, node.kids[1]] : return
      value = value&.bare or return
      found = value.called ? value.given.filter_map { |item| named(item) }.first&.then { |name| [:name, name] } : ([:field, value.name] if state?(value))
      found && [place.is_a?(String) ? place : "#{piece.name}/#{place.name}", found]
    end

    def rows(list)
      return [] unless list.kind == :InitListExpr

      list.kids.filter_map do |row|
        next unless row.kind == :InitListExpr

        function = row.each.find { |one| one.kind == :DeclRefExpr && one[:of] == :FunctionDecl }&.name
        name = named(row)
        [function, name] if function && name
      end
    end

    def brings(nodes)
      nodes.filter_map do |_, node|
        name = named(node.given[1]) if node.called && node.given.size > 1
        [node.called, name] if name
      end.uniq
    end

    def asks(nodes)
      nodes.filter_map do |_, node|
        next unless node.kind == :SwitchStmt && node.kids[1].kind == :CompoundStmt

        rows = node.kids[1].kids.each_cons(2).filter_map do |one, two|
          next unless %i[CaseStmt DefaultStmt].include?(one.kind) && two.kind == :BreakStmt && one.kids.last.called && (list = one.kids.last.given).size == 3

          count = Answer.number(list[2])
          name = list[1].names.find { |word| word.include?("__") }&.split("__", 2)&.last
          [one.kind == :CaseStmt ? one.kids[0].value : nil, one.kids.last.called, name, count] if count && name
        end
        rows if rows.size > 1 && rows.size * 2 == node.kids[1].kids.size
      end
    end
  end
end
