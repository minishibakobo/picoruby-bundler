require "json"
require "open3"

class Tree
  READER = File.join(__dir__, "reader.h")
  COMMAND = ["clang", "-std=gnu17", "-w", "-ferror-limit=0", "-fno-caret-diagnostics", "-fsyntax-only", "-Xclang", "-ast-dump=json", "-include", READER, "-x", "c", "-"].freeze
  FOLDED = %w[ImplicitCastExpr ParenExpr ConstantExpr FullExpr].to_h { |name| [name, true] }.freeze
  BARE = %w[BuiltinType PointerType ElaboratedType RecordType TypedefType ConstantArrayType FunctionProtoType FunctionNoProtoType ParenType QualType VectorType EnumType IncompleteArrayType DecayedType AttributedType VariableArrayType TypeOfExprType TypeOfType ComplexType BuiltinAttr FullComment].to_h { |name| [name, true] }.freeze
  FIELDS = { "BinaryOperator" => "opcode", "CompoundAssignOperator" => "opcode", "UnaryOperator" => "opcode" }.freeze
  NONE = [].freeze

  class Node
    attr_accessor :kind, :from, :upto, :name, :type, :held, :home
    attr_writer :kids, :outer

    def kids = @kids || NONE

    def outer = @outer || from

    def outest = held && held[:outest] || upto

    def each(&block)
      return enum_for(:each) unless block

      yield(self)
      @kids&.each { |kid| kid.each(&block) }
    end

    def trail(above = [], &block)
      yield(self, above)
      return if @kids.nil?

      inner = [*above, self]
      @kids.each { |kid| kid.trail(inner, &block) }
    end

    def all(*kinds) = each.select { |node| kinds.include?(node.kind) }

    def [](key) = held && held[key]

    def hold(key, value) = (@held ||= {})[key] = value

    def value = self[:value]

    def call? = kind == :CallExpr

    def called = call? && kids.first.kind == :DeclRefExpr ? kids.first.name : nil

    def given = kids.drop(1)

    def takes = kids[0].bare.type.to_s[/\((.*)\)\z/, 1].to_s.split(", ")

    def names = each.filter_map { |node| node.name if node.kind == :DeclRefExpr }.uniq

    def calls = each.select { |node| node.called }

    def to?(decl) = kind == :DeclRefExpr && !decl.nil? && home.equal?(decl)

    def assign? = kind == :BinaryOperator && name == "="

    def writes? = assign? || kind == :CompoundAssignOperator || (kind == :UnaryOperator && %w[++ --].include?(name))

    def address? = kind == :UnaryOperator && name == "&"

    def cast? = kind == :CStyleCastExpr

    def bare = cast? ? kids[0].bare : self

    def steps = kind == :CompoundStmt ? kids : [self]

    def terms(word) = kind == :BinaryOperator && name == word ? [*kids[0].terms(word), *kids[1].terms(word)] : [self]

    def calls_through = all(:CallExpr)

    def refers?(name) = kind == :DeclRefExpr && self.name == name

    def body = kind == :FunctionDecl ? kids.find { |kid| kid.kind == :CompoundStmt } : nil

    def given_names = parameters.map(&:name)

    def init = self[:init] && kids.reverse.find { |kid| !kid.kind.end_with?("Attr") }

    def parameters = kids.select { |kid| kid.kind == :ParmVarDecl }

    def result = type[0...Type.opening(type)].strip

    def final? = self[:final] || kids.any? { |kid| kid.kind.to_s.include?("NoReturn") }

    def marked?(kind) = kids.any? { |kid| kid.kind == kind }
  end

  module Type
    module_function

    def opening(text)
      level = 0
      (text.size - 1).downto(0) do |place|
        level += 1 if text[place] == ")"
        level -= 1 if text[place] == "("
        return place if level.zero? && text[place] == "(" && !text[0...place].end_with?("__attribute__")
      end
      text.size
    end

    def words(text) = (@words ||= {})[text] ||= text.tr("^A-Za-z0-9_", " ").split.freeze

    def pointed(text)
      bare = text.delete_suffix("const").delete_suffix("restrict").rstrip
      return unless bare.end_with?("*")

      inner = bare.delete_suffix("*").rstrip
      inner.include?("*") || inner.include?("(") || inner.include?("[") ? nil : bare(inner)
    end

    def bare(text) = (words(text) - %w[const volatile]).join(" ")
  end

  attr_reader :text
  attr_accessor :tops

  def self.compiler = @compiler ||= File.join(File.realpath(Open3.capture2("gcc", "-print-file-name=include").first.chomp), "")

  def self.read(text, name = "the source of C", &apart)
    told, error, status = Open3.capture3(*COMMAND, stdin_data: text, binmode: true)
    wrong = error.b.lines.select { |line| line.include?(": error: ") && !line.start_with?(compiler) && !apart&.call(line.split(":", 2)[0]) }
    abort("#{name} is not read\n#{wrong.first(5).join}#{error if wrong.empty?}") if wrong.any? || told.empty? || status.signaled?
    new(text, JSON.parse(told, max_nesting: false))
  end

  def initialize(text, told)
    @text = text
    @file, @line, @depth = nil, nil, 0
    @homes, @names, @inside = {}, {}, []
    goes, ends = %w[reader_goes reader_ends].map { |name| told["inner"].find { |item| item["name"] == name }["type"]["qualType"] }
    @final = ends.delete_prefix(goes)
    @tops = told["inner"].filter_map { |item| node(item) }.select { |top| top.from && !top[:isImplicit] && top[:origin] != READER }
    @tops.each { |top| top.each { |one| bind(one) } }
    @homes = @names = @inside = nil
  end

  def cut(from, upto)
    part = @text.byteslice(from...upto)
    return part unless part.include?("\n")

    part.split("\n", -1).chunk_while { |_, line| !line.start_with?("#") && !line.start_with?("\n") }.map { |lines| lines.first.start_with?("#") ? [lines.first.start_with?("#pragma") ? "\n#{lines.first}\n" : " ", *lines.drop(1)].join(" ") : lines.join(" ") }.join
  end

  def of(node) = cut(node.from, node.upto)

  def whole(node) = cut(node.outer, node.outest)

  private

  def bind(one)
    return unless one.home

    home = @homes[one.home]
    case one.kind
    when :DeclRefExpr then one.home = home && home[:near] ? home : nil
    when :MemberExpr
      one.hold(:in, home[:in]) if home
      one.home = nil
    else one.home = nil
    end
  end

  def node(item)
    here = place(item["loc"])
    origin = @file
    range = item["range"]
    from, = place(range["begin"]) if range
    upto = place(range["end"])&.sum if range
    kind = item["kind"]
    inner = item["inner"] unless kind == "FunctionDecl" && origin&.start_with?(Tree.compiler)
    record = %w[RecordDecl EnumDecl].include?(kind)
    @inside.push(item["name"] || @inside.last) if record
    @depth += 1
    kids = inner ? inner.filter_map { |kid| kid.empty? ? blank : node(kid) } : NONE
    @depth -= 1
    @inside.pop if record
    return if kind.nil? || BARE[kind]

    return folded(item, kids.first, from, upto) if FOLDED[kind] && kids.size == 1

    made = Node.new
    made.kind = (@names[kind] ||= kind.to_sym)
    made.from, made.upto = from, upto
    made.name = word(item[FIELDS[kind] || "name"])
    made.type = word(item.dig("type", "qualType"))
    ended(made) if kind == "FunctionDecl"
    made.kids = kids unless kids.empty?
    made.hold(:at, here[0]) if here && @depth.zero?
    made.hold(:origin, word(origin)) if here && @depth.zero?
    made.hold(:unread, true) if kind == "FunctionDecl" && !inner && item["inner"]&.any? { |kid| kid["kind"] == "CompoundStmt" }
    held(made, item, kind)
    @homes[item["id"]] = made
    made
  end

  def folded(item, only, from, upto)
    if item["kind"] == "ParenExpr"
      only.outer = from
      only.hold(:outest, upto)
    elsif item["value"] && !only.value then only.hold(:value, Integer(item["value"]))
    end
    only
  end

  def ended(made)
    return unless made.type.end_with?(@final)

    made.type = word(made.type.delete_suffix(@final))
    made.hold(:final, true)
  end

  def blank = Node.new.tap { |made| made.kind = :None }

  def word(text) = text && (@names[text] ||= text.dup.freeze)

  def held(made, item, kind)
    case kind
    when "DeclRefExpr"
      decl = item["referencedDecl"]
      made.name, made.home = word(decl["name"]), decl["id"]
      made.hold(:of, @names[decl["kind"]] ||= decl["kind"].to_sym)
    when "MemberExpr"
      made.home = item["referencedMemberDecl"]
      made.hold(:arrow, true) if item["isArrow"]
    when "FieldDecl" then made.hold(:in, word(@inside.last))
    when "VarDecl", "ParmVarDecl" then made.hold(:near, true) if @depth.positive?
    when "IntegerLiteral", "CharacterLiteral" then made.hold(:value, Integer(item["value"]))
    when "StringLiteral", "FloatingLiteral" then made.hold(:value, word(item["value"]))
    when "UnaryOperator" then made.hold(:after, true) if item["isPostfix"]
    when "UnaryExprOrTypeTraitExpr" then made.hold(:asked, word(item.dig("argType", "qualType")))
    when "RecordDecl", "EnumDecl"
      made.hold(:tag, word(item["tagUsed"] || "enum"))
      made.hold(:full, true) if item["completeDefinition"] || kind == "EnumDecl"
    when "OffsetOfExpr" then made.hold(:asked, word(cut(made.from, made.upto).split("(", 2)[1].split(",", 2)[0].strip))
    when "AliasAttr" then made.hold(:value, word(item["aliasee"]))
    when "GotoStmt", "LabelStmt" then made.hold(:to, item["targetLabelDeclId"] || item["declId"])
    end
    made.hold(:store, item["storageClass"].to_sym) if item["storageClass"]
    %w[init tls isBitfield inline variadic isImplicit isGNURange hasElse].each { |key| made.hold(key.to_sym, true) if item[key] }
  end

  def place(spot)
    return if spot.nil? || spot.empty?

    if spot.key?("spellingLoc")
      place(spot["spellingLoc"])
      place(spot["expansionLoc"])
      return
    end
    @file = spot["file"] if spot["file"]
    @file = spot["presumedFile"] if spot["presumedFile"]
    [spot["offset"], spot["tokLen"]] if spot["offset"]
  end
end

class Pen
  Node = Tree::Node

  def initialize(tree)
    @tree = tree
    @puts = []
  end

  attr_reader :tree

  def put(node, *parts) = @puts << [node.from, node.upto, node, parts]

  def put?(node) = @puts.any? { |_, _, other, _| other.equal?(node) }

  def any? = @puts.any?

  def words = @puts.flat_map { |_, _, _, parts| parts.grep(String).flat_map { |part| part.scan(/[A-Za-z_]\w*/) } }.uniq

  def left(node)
    _, _, _, parts = @puts.find { |_, _, other, _| other.equal?(node) }
    return [node, *node.kids.flat_map { |kid| left(kid) }] if parts.nil? || parts.any? { |part| part.equal?(node) }

    parts.grep(Node).flat_map { |part| left(part) }
  end

  def text(from, upto, past = nil)
    inner = @puts.select { |start, stop, node, _| start >= from && stop <= upto && !node.equal?(past) && (past.nil? || start > past.from || stop < past.upto) }
    return @tree.cut(from, upto) if inner.empty?

    done, place = +"", from
    inner.sort_by { |start, stop, _| [start, -stop] }.each do |start, stop, node, parts|
      next if start < place

      done << @tree.cut(place, start) << parts.map { |part| part.is_a?(String) ? part : part.equal?(node) ? text(part.from, part.upto, node) : whole(part) }.join
      place = stop
    end
    done << @tree.cut(place, upto)
  end

  def of(node) = text(node.from, node.upto)

  def join(parts) = parts.map { |part| part.is_a?(String) ? part : part.from ? whole(part) : "" }.join

  def whole(node) = text(node.outer, node.outest)
end
