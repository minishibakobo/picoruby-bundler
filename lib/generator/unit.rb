require "json"
require "open3"
require_relative "tree"

class Unit
  class Piece
    attr_accessor :text, :kind, :name, :origin, :state, :source, :soft, :nodes, :tree, :top, :rest, :cast, :rule

    def initialize(text, kind, name, origin, nodes = nil, tree = nil, rest = "")
      @text, @kind, @name, @origin, @nodes, @tree, @rest = text, kind, name, origin, nodes, tree, rest
      @top = head if kind == :function && node
    end

    def lead(word)
      @lead = "#{word} "
      @text = "#{@lead}#{text}"
      @top &&= "#{@lead}#{top}"
    end

    def node = nodes&.last

    def body = node&.body

    def closed? = state == :absent

    def static? = node[:store] == :static

    def shared? = origin.to_s.end_with?(".h")

    def record = nodes&.find { |one| one[:full] }

    def names = nodes ? nodes.map(&:name).compact : [name].compact

    def pen = @pen ||= Pen.new(tree)

    def head = tree.cut(nodes.map(&:from).min, body.from)

    def renamed(other) = "#{tree.cut(node.from, node[:at])}#{other}#{tree.cut(node[:at] + name.bytesize, body.from)}"

    def without(words, kinds = [])
      pen = Pen.new(tree)
      node.kids.each { |kid| pen.put(kid, "") if kinds.include?(kid.kind) && kid.from && kid.upto > kid.from }
      "#{(pen.text(node.from, node[:at]).split(" ") - words).join(" ")} #{pen.text(node[:at], body ? body.from : node.upto)}"
    end

    def parameters = node.parameters

    def given = @given ||= node.given_names

    def result = @result ||= node.result

    def settle = @pen && (@text = "#{@lead}#{pen.text(nodes.map(&:from).min, nodes.map(&:upto).max)}#{rest}")
  end

  Segment = Struct.new(:text, :plain, :level, :guard, :role, :nodes, :lost, :bare, :value) do
    def words = @words ||= nodes.flat_map { |node| node.each.flat_map { |one| [one.name, *(Tree::Type.words(one.type) if one.type), *(Tree::Type.words(one[:asked]) if one[:asked])] } }.compact.to_h { |name| [name, true] }

    def calls = @calls ||= nodes.flat_map(&:calls).to_h { |node| [node.called, true] }
  end

  HEADS = %i[if while for switch].freeze
  LEADS = [*HEADS, :else, :do, :label].freeze
  LOUD = ["-Werror=implicit-function-declaration", "-Werror=int-conversion", "-Werror=incompatible-pointer-types", "-fdiagnostics-format=json", "-fsyntax-only", "-x", "c", "-"].freeze

  attr_reader :pieces
  attr_accessor :guided, :gone

  def self.preprocess(file, flags, place = Dir.pwd, &apart)
    text, error, status = Open3.capture3(*flags, "-E", file, binmode: true, chdir: place)
    abort("#{file} does not preprocess\n#{error}") unless status.success?
    new(text, file, &apart)
  end

  def initialize(text, name, &apart)
    @pieces = split(Tree.read(text, name, &apart))
  end

  def reread(name, &apart)
    pieces.each(&:settle)
    done = Unit.new(pieces.map { |piece| "# 1 \"#{piece.origin}\"\n#{piece.text}\n" }.join, name, &apart)
    soft = pieces.select(&:soft).to_h { |piece| [piece.name, true] }
    done.functions.each { |piece| piece.soft = true if soft[piece.name] }
    done
  end

  def functions = pieces.select { |piece| piece.kind == :function }

  def add(text, kind, name, origin, place = pieces.size) = pieces.insert(place, Piece.new(text, kind, name, origin))

  def text = pieces.each_with_index.map { |piece, index| "# 1 \"piece#{index}\"\n#{piece.text}\n" }.join

  def segment(piece)
    piece.source = piece.text
    plain = Pen.new(piece.tree)
    piece.state = [Segment.new(piece.top, piece.top, 9, nil, :head, [piece.node]), *Unit.segments(piece.body).map { |role, nodes, parts| write(Segment.new(nil, nil, 0, nil, role, nodes, nodes.any? { |node| node.calls.any? { |call| call.called == "absent" } }), plain, parts) }]
    piece.state.each { |part| part.plain = part.text }
  end

  def write(part, pen, parts)
    part.text = pen.join(parts)
    part.bare, part.value = bare(part.nodes[0], pen) if part.role == :decl
    part
  end

  def rewrite(piece, pen)
    Unit.segments(piece.body).each_with_index { |(role, _, parts), index| write(piece.state[index + 1], pen, parts) unless role == :label }
  end

  def redo(piece, at) = write(piece.state[at], piece.cast, Unit.segments(piece.body)[at - 1].last)

  def assemble(piece)
    piece.text = piece.state.map { |part| part.guard ? shielded(piece.name, part) : part.text }.join("\n")
  end

  def shielded(name, part)
    return guarded(name, part.text) unless part.role == :decl

    decl, = vars = part.nodes[0].kids
    return part.text if part.value.nil? || vars.size > 1 || decl[:store] == :static || decl.type.end_with?("]")

    fixed = decl.type.start_with?("const ") && !decl.type.include?("*") || decl.type.end_with?("const")
    guarded(name, fixed ? "__builtin_memcpy((void *)&#{decl.name}, &(__typeof__(#{decl.name})){#{part.value}}, sizeof(#{decl.name}));" : "#{decl.name} = #{part.value};", part.bare)
  end

  def guarded(name, text, head = "") = "#{head} { long guard[64]; if (!root_mark(root_guard(guard))) { #{text} } root_unguard(guard, \"#{name}\"); }"

  def trim(flags)
    wrong = nil
    40.times do
      wrong = errors(flags)
      return self if wrong.empty?

      last = wrong.find { |place| place.last }&.first
      wrong = wrong.reject { |place| last && place.first > last }.map { |place| place[0, 3] }
      wrong.group_by(&:first).each do |index, places|
        piece = pieces.fetch(index)
        if piece.state.is_a?(Array) then places.each { |_, line, name| spread(piece, line, name, "trim") }
        else drop(piece)
        end
      end
    end
    abort("a part of the source of CRuby does not settle\n#{wrong.map { |index, line, name| "#{pieces[index].origin}: #{pieces[index].name}: #{[name, pieces[index].text.split("\n", -1)[line]].compact.join(": ")}" }.join("\n")}")
  end

  def whole
    functions.each { |piece| close(piece, "whole") if piece.state.is_a?(Array) && !yield(piece) && hopeless?(piece, &:lost) }
  end

  def hopeless?(piece, through = [])
    blocks = []
    fresh = true
    before = nil
    piece.state.drop(1).each do |part|
      return true if blocks.size.positive? && blocks.all? && fresh && yield(part)
      return false if %i[return goto].include?(part.role)

      if part.role == :open then blocks << (blocks.empty? || through.include?(before))
      elsif part.role == :close then blocks.pop
      end
      fresh = !LEADS.include?(part.role)
      before = part.role
    end
    false
  end

  def errors(flags)
    source = text
    _, error, = Open3.capture3(*flags, *LOUD, stdin_data: source, binmode: true)
    lines = nil
    JSON.parse(error.lines.find { |line| line.start_with?("[") } || "[]").select { |item| item["kind"].end_with?("error") }.filter_map do |item|
      spot = item["locations"].first or next
      index, line = spot["caret"].values_at("file", "line")
      next unless index.start_with?("piece")

      lines ||= text_lines
      place = [index.delete_prefix("piece").to_i, line - 1]
      name = lines.fetch(place[0])[line - 1].b.byteslice((spot["caret"]["column"] - 1)...(spot["finish"] || spot["caret"])["column"]) if item["message"].include?("undeclared") && item["option"].nil?
      [*place, name, item["message"].start_with?("expected ") || nil]
    end.uniq
  end

  def text_lines = pieces.map { |piece| piece.text.split("\n", -1) }

  def soften
    return if pieces.none?(&:soft)

    lost = functions.select { |piece| piece.closed? || (piece.state.is_a?(Array) && piece.state.any?(&:lost)) }.to_h { |piece| [piece.name, true] }
    loop do
      more = functions.reject(&:soft).select { |piece| piece.state.is_a?(Array) && !lost[piece.name] && hopeless?(piece, %i[for if]) { |part| part.calls.keys.any? { |name| lost[name] } } }
      break if more.empty?

      more.each { |piece| lost[piece.name] = true }
    end
    loop do
      changed = pieces.select { |piece| piece.soft && piece.state.is_a?(Array) }.sum do |piece|
        piece.state.each_index.count { |index| index.positive? && piece.state.is_a?(Array) && piece.state[index].level < 4 && !piece.state[index].lost && piece.state[index].words.keys.any? { |name| lost[name] } && damage(piece, index, "soften") }
      end
      return if changed.zero?
    end
  end

  def spread(piece, line, name, rule)
    return unless piece.state.is_a?(Array)
    named = name ? piece.state.each_index.select { |index| index >= line && piece.state[index].words[name] } : []
    (named.empty? ? [line] : named).each { |index| damage(piece, index, rule) }
  end

  def drop(piece)
    piece.kind = :gone
    piece.text = ""
  end

  def close(piece, rule)
    piece.rule = rule
    piece.text = "#{piece.top}{ absent(\"#{piece.name}\"); }"
    piece.state = :absent
  end

  def damage(piece, line, rule)
    return unless piece.state.is_a?(Array)

    part = piece.state[line]
    return close(piece, rule) if part.nil? || part.level > 3 || line.zero?

    if part.text != part.plain && part.level.zero?
      part.text = part.plain
      part.level = 1
    else
      part.level = [part.level, 1].max + 1
      part.text = (piece.soft ? softened(part) : broken(piece.name, part)) or return close(piece, rule)
      part.lost = !piece.soft && part.text != ";"
    end
    assemble(piece)
  end

  def self.segments(body) = [].tap { |list| step(body, list) }

  def self.step(node, list)
    kids = node.kids
    case node.kind
    when :CompoundStmt
      list << [:open, [], ["{"]]
      kids.each { |kid| step(kid, list) }
      list << [:close, [], ["}"]]
    when :IfStmt
      list << [:if, [kids[0]], ["if (", kids[0], ")"]]
      step(kids[1], list)
      return unless node[:hasElse]

      list << [:else, [], ["else"]]
      step(kids[2], list)
    when :WhileStmt, :SwitchStmt
      word = node.kind == :WhileStmt ? :while : :switch
      list << [word, [kids[0]], ["#{word} (", kids[0], ")"]]
      step(kids[1], list)
    when :DoStmt
      list << [:do, [], ["do"]]
      step(kids[0], list)
      list << [:while, [kids[1]], ["while (", kids[1], ")"]] << [:empty, [], [";"]]
    when :ForStmt
      first, _, test, turn, inner = kids
      list << [:for, [first, test, turn], ["for (", first, (";" unless first.kind == :DeclStmt), " ", test, "; ", turn, ")"].compact]
      step(inner, list)
    when :LabelStmt
      list << [:label, [], ["#{node.name}:"]]
      step(kids[0], list)
    when :CaseStmt
      *marks, inner = kids
      list << [:label, marks, ["case ", marks[0], *([" ... ", marks[1]] if marks[1]), ":"]]
      step(inner, list)
    when :DefaultStmt
      list << [:label, [], ["default:"]]
      step(kids[0], list)
    when :NullStmt then list << [:empty, [], [";"]]
    when :DeclStmt then list << [:decl, [node], [node]]
    else
      role = { ReturnStmt: :return, GotoStmt: :goto, IndirectGotoStmt: :goto, BreakStmt: :leave, ContinueStmt: :leave }.fetch(node.kind, :plain)
      list << [role, [node], [node, *(";" unless node.kind == :AttributedStmt && kids.last.kind == :NullStmt)]]
    end
  end

  private

  def bare(node, pen)
    place, done, value = node.from, +"", nil
    node.kids.each do |decl|
      next unless decl[:init]

      given = decl.init
      before = pen.text(place, given.outer).rstrip
      abort("where a variable begins is not read in: #{before}") unless before.end_with?("=")
      value = pen.whole(given) unless given.kind == :InitListExpr
      done << before.delete_suffix("=")
      place = given.outest
    end
    value || place != node.from ? [done << pen.text(place, node.upto), value] : nil
  end

  def softened(part)
    case part.role
    when :if, :while, :switch then "#{part.role} (0)"
    when :for then "for (; 0; )"
    when :decl then part.level < 3 && part.bare || ";"
    when *LEADS, :open, :close, :head then nil
    else ";"
    end
  end

  def broken(name, part)
    call = "absent(\"#{name}\")"
    case part.role
    when :if, :while, :switch then "#{part.role} ((#{call}, 0))"
    when :for then "for (#{call}; 0; )"
    when :decl
      return "#{call};" if part.level > 2

      part.bare ? "#{part.bare} #{call};" : ";"
    when *LEADS, :open, :close, :head then nil
    else "#{call};"
    end
  end

  def split(tree)
    groups = []
    tree.tops.sort_by.with_index { |top, index| [top.from, index] }.each do |top|
      last = groups.last
      last && top.from < last[1] ? (last[0] << top; last[1] = [last[1], top.upto].max) : groups << [[top], top.upto]
    end
    found = []
    lead = ""
    groups.each_with_index do |(nodes, upto), index|
      after = groups[index + 1]&.first&.first&.from || tree.text.bytesize
      nodes.sort_by!(&:upto)
      stop = nodes.last.body || nodes.last[:unread] || nodes.last.kind == :EmptyDecl ? upto : tree.text.byteindex(";", nodes.flat_map { |node| [node, *node.kids.select { |kid| kid.kind.end_with?("Attr") && kid.upto }] }.map(&:upto).max) + 1
      found << describe(tree, nodes, upto, tree.cut(upto, stop), lead)
      marks, code = tree.text.byteslice(stop...after).lines.partition { |line| line.start_with?("#") }
      lead = code.map(&:strip).reject(&:empty?).join(" ")
      marks.each { |line| found << Piece.new(line.chomp, :pragma, nil, nodes.last[:origin]) if line.start_with?("#pragma") }
    end
    tree.tops = nil
    found
  end

  def describe(tree, nodes, upto, rest, lead)
    node = nodes.last
    kind =
      case node.kind
      when :TypedefDecl then :type
      when :FunctionDecl then node.body ? :function : node[:unread] ? :sealed : :prototype
      when :RecordDecl, :EnumDecl then :tag
      when :VarDecl then :variable
      when :FileScopeAsmDecl, :StaticAssertDecl, :EmptyDecl then :other
      else abort("a #{node.kind} at the top of #{node[:origin]} is not read")
      end
    Piece.new("#{tree.cut(nodes.map(&:from).min, upto)}#{rest}", kind, node.name, node[:origin], nodes, tree, rest).tap { |piece| piece.lead(lead) unless lead.empty? }
  end
end
