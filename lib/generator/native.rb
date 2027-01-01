require_relative "unit"

class Native
  INLINE = /\b(?:cexpr|cstmt|cconst)!\z/
  DOOR = "$__core"

  Edit = Struct.new(:from, :upto, :text)
  Method = Struct.new(:home, :name, :bodies, :direct)

  def self.label(file, name) = "#{file}/#{name}"

  attr_reader :context
  attr_writer :shut

  def initialize(units, machine, root, types)
    @root = root
    lost = machine.flat_map(&:functions).to_h { |piece| [piece.name, true] }
    @rows, @locals, @starts = {}, {}, {}
    functions = units.flat_map(&:functions)
    functions.each { |piece| load(piece) }
    bodies = @rows.values.flat_map(&:values).to_h { |name| [name, true] }
    functions.each { |piece| local(piece) if bodies[piece.name] }
    @context = context_of(functions, types, functions.lazy.filter_map { |piece| types.pointed(piece.parameters[0].type) if bodies[piece.name] && piece.parameters.any? }.first)
    @order = ordered(functions)
    @receiver, @opening = callers
    @order.reject! { |file| @rows.fetch(file, {}).any? && @starts[file] && lost[@starts[file]] }
  end

  def methods = @methods ||= @rows.keys.flat_map { |file| found(file, Ruby::Prism.parse_file(path(file)).value, nil, false) }

  def found(file, node, home, single)
    case node
    when Ruby::Prism::ClassNode, Ruby::Prism::ModuleNode then home = node.constant_path.slice.split("::").last
    when Ruby::Prism::SingletonClassNode then single = true
    when Ruby::Prism::DefNode
      @source, @file = File.read(path(file), encoding: "UTF-8"), file
      rows = calls(node).filter_map { |call| (name = named(call)) && [@rows[file][name.match?(INLINE) ? "_bi#{@source.byteslice(0, call.location.start_offset).b.count("\n") + 1}" : name], call] }.select(&:first)
      last = node.body.is_a?(Ruby::Prism::StatementsNode) ? node.body.body.reject { |item| item.is_a?(Ruby::Prism::CallNode) && named(item) == "attr!" } : []
      words = node.parameters ? [*node.parameters.requireds, *node.parameters.optionals].map { |item| item.name.to_s } : []
      direct = rows.size == 1 && last.size == 1 && last.first.equal?(rows.first.last) && (words.empty? || rows.first.last.arguments&.arguments.to_a.map(&:slice) == words) && !node.parameters&.keywords&.any?
      return [Method.new(home, [node.name.to_s, single || !node.receiver.nil?], rows.map(&:first).uniq, direct)]
    end
    node.compact_child_nodes.flat_map { |child| found(file, child, home, single) }
  end

  def texts = @order.map { |file| [file, text(file)] }

  private

  def path(file) = File.join(@root, "#{file}.rb")

  def load(piece)
    call = piece.body.calls.find { |node| node.given.size == 2 && node.given[0].kind == :StringLiteral && node.given[1].home&.init&.kind == :InitListExpr } or return
    file = call.given[0].value[1..-2]
    rows = call.given[1].home.init.kids.filter_map { |row| row(row) }
    return unless File.file?(path(file))

    @rows[file] = rows.to_h { |name, body, _| [name, body] }
    piece.pen.put(call, rows.map { |name, body, count| "root_native(\"#{Native.label(file, name)}\", (void *)#{body}, #{count})" }.join("; "))
    @starts[file] = piece.name
  end

  def row(row)
    words, places = %i[StringLiteral DeclRefExpr].map { |kind| row.each.find { |node| node.kind == kind && (kind == :StringLiteral || node[:of] == :FunctionDecl) } }
    return unless words && places

    count = row.kids.select { |node| node.value.is_a?(Integer) && node.from > places.from }.min_by(&:from)
    [words.value[1..-2], places.name, count.value]
  end

  def local(piece)
    found = piece.body.all(:VarDecl).select { |decl| decl.init&.kind == :ArraySubscriptExpr && decl.init.kids[0].kind == :MemberExpr && decl.init.kids[0].kids[0].kind == :MemberExpr && decl.init.kids[1].then { |index| index.kind == :UnaryOperator && index.name == "-" } }
    return if found.empty?

    @locals[piece.name] = found.map(&:name)
    found.each_with_index { |decl, index| piece.pen.put(decl.init, "root_local(#{index})") }
  end

  def context_of(functions, types, kind) = kind && functions.select { |piece| !piece.static? && piece.parameters.empty? && types.pointed(piece.result.split.then { |words| (words - %w[static inline]).join(" ") }) == kind }.map(&:name).min

  def ordered(functions)
    idle = functions.select { |piece| piece.body.kids.empty? }.map(&:name)
    calls = functions.map { |piece| piece.body.each.flat_map { |node| node.kids.each_cons(2).filter_map { |step, call| call.called if step.kind == :DeclStmt && call.called && step.kids[0].kind == :FunctionDecl && step.kids[0].name == call.called && call.given.empty? } } }
    calls.map { |list| (list - idle).filter_map { |name| known(name) } }.max_by(&:size).to_a.uniq
  end

  def known(name) = (name.split("_").each_index.map { |index| name.split("_").drop(index).join("_") }.find { |part| @rows[part] || rows?(part) })

  def rows?(file) = File.file?(path(file)) && File.file?("#{path(file)}inc")

  def text(file)
    source = File.read(path(file), encoding: "UTF-8")
    @source, @file, @edits = source, file, []
    visit(Ruby::Prism.parse(source).value, nil, false)
    source = source.b
    @edits.each_with_index.sort_by { |edit, index| [-edit.from, -edit.upto, index] }.each { |edit, _| source[edit.from...edit.upto] = edit.text.b }
    source.force_encoding(Encoding::UTF_8)
  end

  def edit(from, upto, text) = @edits << Edit.new(from, upto, text)

  def visit(node, given, held)
    case node
    when Ruby::Prism::DefNode
      return edit(node.location.start_offset, node.location.end_offset, "nil") if !held && shut?(node)

      given = define(node, held)
    when Ruby::Prism::ClassNode, Ruby::Prism::ModuleNode
      outer = node.constant_path.parent if node.constant_path.is_a?(Ruby::Prism::ConstantPathNode)
      edit(node.location.end_offset, node.location.end_offset, " if defined?(#{outer.slice})") if outer
    when Ruby::Prism::AliasMethodNode
      guard(node, node.new_name.unescaped, false)
    when Ruby::Prism::CallNode
      return if primitive(node, given)

      held = true
    when Ruby::Prism::StatementsNode
      held = false
    end
    node.compact_child_nodes.each { |child| visit(child, given, held) }
  end

  def shut?(node)
    return false unless @shut&.any? && node.body.is_a?(Ruby::Prism::StatementsNode)

    node.body.body.any? { |item| item.is_a?(Ruby::Prism::CallNode) && (name = named(item)) && @shut.include?(@rows.fetch(@file, {})[name.match?(INLINE) ? "_bi#{@source.byteslice(0, item.location.start_offset).b.count("\n") + 1}" : name]) }
  end

  def guard(node, name, single)
    edit(node.location.start_offset, node.location.start_offset, "(")
    edit(node.location.end_offset, node.location.end_offset, ") unless #{DOOR}.__held(self, #{name.to_sym.inspect}, #{single})")
  end

  def define(node, held)
    guard(node, node.name, !node.receiver.nil?) unless held
    return unless asks?(node.body)

    given = node.parameters&.block
    return given.name.to_s if given

    if node.parameters then edit(node.parameters.location.end_offset, node.parameters.location.end_offset, ", &__given")
    elsif node.rparen_loc then edit(node.rparen_loc.start_offset, node.rparen_loc.start_offset, "&__given")
    else edit(node.name_loc.end_offset, node.name_loc.end_offset, "(&__given)")
    end
    "__given"
  end

  def callers
    found = @order.flat_map { |file| calls(Ruby::Prism.parse_file(path(file)).value).filter_map { |node| mark(node, @rows.fetch(file, {}).keys) } }
    [:constant, :bare].map { |kind| found.filter_map { |own, word| word if own == kind }.tally.max_by(&:last)&.first }
  end

  def calls(node) = [*(node if node.is_a?(Ruby::Prism::CallNode)), *node.compact_child_nodes.flat_map { |child| calls(child) }]

  def mark(node, rows)
    name = node.name.to_s
    if node.receiver.is_a?(Ruby::Prism::ConstantReadNode) then [:constant, node.receiver.name] if rows.include?(name)
    elsif node.receiver.nil? then (row = rows.find { |item| name.size > item.size && name.end_with?(item) }) && [:bare, name.delete_suffix(row)]
    end
  end

  def asks?(node) = node && ((node.is_a?(Ruby::Prism::CallNode) && named(node)&.!=("attr!")) || node.compact_child_nodes.any? { |child| asks?(child) })

  def named(node)
    if node.receiver.is_a?(Ruby::Prism::ConstantReadNode) && node.receiver.name == @receiver then node.name.to_s
    elsif node.receiver.nil? && @opening && node.name.start_with?(@opening) then node.name.to_s.delete_prefix(@opening)
    end
  end

  def primitive(node, given)
    name = named(node) or return
    list = node.arguments&.arguments.to_a
    from, upto = node.location.start_offset, node.location.end_offset
    pass = ", &#{given}" if given
    case name
    when "arg!"
      word = list.first.unescaped
      edit(from, upto, word == "self" ? word : "binding.local_variable_get(:#{word})")
    when "attr!", "cinit!" then edit(from, upto, "nil")
    when "mandatory_only?" then edit(from, upto, "false")
    when "unset!" then edit(from, upto, "#{DOOR}.__unset")
    when INLINE
      row = "_bi#{@source.byteslice(0, from).b.count("\n") + 1}"
      words = @locals.fetch(@rows.fetch(@file, {})[row], [])
      edit(from, upto, "#{DOOR}.__native(#{[Native.label(@file, row).to_sym.inspect, "self", *words].join(", ")}#{pass})")
    else
      start = Native.label(@file, name).to_sym.inspect
      if list.empty? then edit(from, upto, "#{DOOR}.__native(#{start}, self#{pass})")
      else
        edit(from, list.first.location.start_offset, "#{DOOR}.__native(#{start}, self, ")
        edit(list.last.location.end_offset, upto, "#{pass})")
        list.each { |item| visit(item, given, true) }
      end
    end
    true
  end
end
