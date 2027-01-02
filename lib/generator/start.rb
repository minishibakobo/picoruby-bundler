require "json"
require "open3"
require_relative "rules"
require_relative "syntax"
require_relative "tree"
require_relative "unit"

class Start
  NAME = "root_before"
  PRELUDE = "gem_prelude"

  attr_reader :left

  def self.add(units)
    functions = units.flat_map { |_, unit| unit.functions.map { |piece| [piece, unit] } }
    found = functions.select { |piece, _| piece.text.include?(PRELUDE.dump) }.map(&:first)
    abort("the source of CRuby does not run #{PRELUDE}") if found.empty?
    seen = found.map(&:name)
    while (called = found.shift)
      functions.each do |piece, unit|
        next if seen.include?(piece.name) || !piece.text.match?(/\b#{called.name}\s*\(/)

        made = new(unit, piece.name, called.name)
        return made.place(piece) if made.maker
        seen << piece.name
        found << piece
      end
    end
    abort("no function of CRuby with settings runs #{PRELUDE}")
  end

  def initialize(unit, name, prelude)
    @unit, @name, @prelude = unit, name, prelude
  end

  def maker
    @maker ||= takers.select { |_, kind| own.include?(kind) }.find { |name, kind| tree(name)&.dig("type", "qualType") == "#{kind} *(#{kind} *)" && settings["type"]["qualType"] == "#{kind} *" }&.first
  end

  def place(piece)
    @unit.pieces << Unit::Piece.new(text, :function, NAME, piece.origin)
    @left
  end

  def text
    made = Rules.rule_start(@prelude, lines(body(function)["inner"]).join("\n")).split("\n").map { |line| line.split("\t", 2) }
    abort("#{@name}: #{made.first.last}") if made.first&.first == "error"
    @left = made.filter_map { |kind, text| text if kind == "left" }
    type, name = settings["type"]["qualType"], settings["name"]
    "void #{NAME}(void) { #{type.sub(/\s*\*\z/, "")} held; #{type}#{name} = #{maker}(&held); #{handed(type).map { |given| "#{given}(#{name});" }.join(" ")} #{made.filter_map { |kind, text| text if kind == "run" }.join(" ")} }"
  end

  private

  def handed(type)
    kind, own = type[/\w+/], @unit.functions.map(&:name)
    names = @unit.functions.select { |piece| (piece.source || piece.text).match?(/\b#{kind}\b/) }.map(&:name)
    Tree.of(@unit, names).flat_map do |name, node|
      calls, free = Syntax.new(node).body.then { |body| [body.calls, body.free.map(&:node)] }
      calls.each_with_index.filter_map do |call, index|
        next if own.include?(call.called) || !call.parts.first.bare.node.dig("referencedDecl", "type", "qualType").to_s.match?(/[(,] ?(?:const )?#{kind} \*/)

        plain = call.type == "void" && call.given.size == 1 && free.any? { |one| one.equal?(call.node) } && calls.drop(index).any? { |later| leads?(later.called) }
        plain ? call.called : abort("#{name} gives the settings to #{call.called} in a way that no rule reads")
      end
    end.uniq
  end

  def leads?(name, seen = [])
    return true if name == @name
    return false if name.nil? || seen.include?(name)

    piece = @unit.functions.find { |one| one.name == name } or return false
    (piece.source || piece.text)[/\{.*/m].scan(/\b(\w+)\s*\(/).flatten.uniq.any? { |inner| leads?(inner, seen << name) }
  end

  def source = @source ||= @unit.text

  def own = @own ||= @unit.functions.find { |piece| piece.name == @name }.text[/\A[^{]*/].scan(/(\w+)\s*\*\s*\w+\s*[,)]/).flatten

  def takers = @unit.functions.filter_map { |piece| [piece.name, $1] if piece.text =~ /\A[^{]*\b(\w+)\s*\*\s*#{piece.name}\s*\(\s*\1\s*\*\s*\w+\s*\)\s*\{/ }

  def function = @function ||= tree(@name) || abort("the source of CRuby has no body of #{@name}")

  def settings = function["inner"].find { |node| node["kind"] == "ParmVarDecl" && own.any? { |kind| node["type"]["qualType"] == "#{kind} *" } } || { "type" => {} }

  def body(node) = node["inner"].find { |inner| inner["kind"] == "CompoundStmt" }

  def tree(name)
    text, error, = Open3.capture3("clang", "-x", "c", "-w", "-fsyntax-only", "-Xclang", "-ast-dump=json", "-Xclang", "-ast-dump-filter=#{name}", "-", stdin_data: source)
    found = text.split(/^(?=\{$)/).map { |part| JSON.parse(part) if part.start_with?("{") }.compact.find { |node| node["kind"] == "FunctionDecl" && node["name"] == name && node["inner"] && body(node) }
    abort("clang does not read the source around #{name}\n#{error}") if found.nil? && !error.empty?
    found
  end

  def lines(nodes, depth = 0)
    nodes.select { |node| node["kind"] }.flat_map do |node|
      name = node["name"] || node.dig("referencedDecl", "name") || ""
      ["#{depth}\t#{node["kind"]}\t#{name}\t#{depth.zero? ? written(node) : ""}", *lines(node["inner"] || [], depth + 1)]
    end
  end

  def written(node)
    from, to = node["range"].values_at("begin", "end")
    "#{source.byteslice(from["offset"]...(to["offset"] + to["tokLen"])).gsub(/^#.*$/, "").gsub(/\s+/, " ").strip}#{";" unless node["kind"] == "IfStmt" && source.getbyte(to["offset"]) == 125}"
  end
end
