require_relative "answer"

class Indexed
  Reader = Struct.new(:piece, :kind, :count)
  Found = Struct.new(:klass, :id, :given, :number, :index)

  def initialize(units, machine, types)
    @types = types
    inner = machine.flat_map(&:functions).uniq(&:name)
    inner.each do |piece|
      found = indexed(piece) or next
      calls = units.flat_map(&:functions).flat_map { |other| other.body.calls.filter_map { |call| other.tree.of(call.given.last) if call.called == piece.name } }.uniq
      readers = readers(inner, found) if calls.one?
      write(units, piece, found, readers, calls.first, inner) if readers&.any?
    end
  end

  private

  def indexed(piece)
    own = piece.parameters
    piece.body.calls.each do |call|
      *given, last = call.given
      next unless given.size == 4 && given.first(2).all? { |item| own.any? { |one| item.to?(one) } }

      room = given[3].kids[0]&.home if given[3].address?
      next unless room&.init&.kind == :InitListExpr && last.kind == :DeclRefExpr

      fields = @types.records[@types.tag(room.type)]&.kids.to_a.select { |kid| kid.kind == :FieldDecl }.zip(room.init.kids.flat_map { |kid| kid.kind == :InitListExpr ? kid.kids : [kid] })
      values = room.init.each.select { |node| own.any? { |one| node.to?(one) } }
      next unless values.size == 2

      index = @types.records[@types.tag(room.type)].all(:FieldDecl).find { |field| field.type == "unsigned int" } or next
      return Found.new(given[0].name, given[1].name, *values.partition { |node| node.type != "unsigned int" }.flatten.map(&:name), index.name) if fields.any?
    end
    nil
  end

  def reading(piece, found) = piece.body.all(:VarDecl).find { |decl| decl.type == "unsigned int" && decl.init&.kind == :MemberExpr && decl.init.name == found.index }

  def readers(inner, found)
    names = inner.select { |piece| reading(piece, found) }.to_h { |piece| [piece.name, piece] }
    inner.flat_map do |piece|
      next [] unless piece.node.names.any? { |name| names[name] }

      piece.body.all(:SwitchStmt).flat_map { |node| node.kids[1].kids.slice_before { |kid| %i[CaseStmt DefaultStmt].include?(kid.kind) }.to_a }.filter_map do |steps|
        next unless steps[0].kind == :CaseStmt

        calls = steps.flat_map(&:calls)
        name = calls.map(&:called).find { |word| names[word] }
        count = steps[0].kids.last.then { |call| call.given[1].value if call.called && call.given.size == 3 }
        Reader.new(names[name], piece.tree.of(steps[0].kids[0]), count) if name && count
      end
    end.uniq(&:kind)
  end

  def body(reader, found)
    piece = reader.piece
    kept = piece.body.kids[0].then { |step| step.kids[0] if step.kind == :DeclStmt && step.kids[0].type == "VALUE" } or return
    from = kept.init&.kids&.first if kept.init&.kind == :MemberExpr
    return unless from && from.to?(piece.parameters[1]) && piece.parameters.size == reader.count + 2

    pen = Pen.new(piece.tree)
    pen.put(piece.body.kids[0], "")
    pen.put(reading(piece, found).init, "root_index()")
    ["root_#{piece.name}", "static VALUE root_#{piece.name}(#{["VALUE #{kept.name}", *piece.parameters.drop(2).map { |item| piece.tree.of(item) }].join(", ")}) #{pen.of(piece.body)}", piece]
  end

  def write(units, piece, found, readers, open, inner)
    bodies = readers.to_h { |reader| [reader, body(reader, found)] }.compact
    needed = bodies.values.flat_map { |_, _, from| from.body.calls.map(&:called) }.uniq.select { |name| inner.any? { |other| other.name == name && other.shared? } }
    calls = ->(item) { item.body.calls.any? { |call| call.called == piece.name } }
    unit = units.find { |other| (needed - other.functions.map(&:name)).empty? && other.functions.any?(&calls) } or return
    origin = unit.functions.find(&calls).origin
    last = piece.given.last
    cases = bodies.map { |reader, (name, _)| "case #{reader.kind}: root_indexed(#{found.klass}, #{found.id}, (void *)#{name}, #{reader.count}, #{found.number}); return;" }
    bodies.each_value { |name, source| unit.add(source, :function, name, origin) }
    unit.add("#{piece.top}{ if (#{last} == #{open}) switch (#{found.given}) { #{cases.join(" ")} default: break; } absent(\"#{piece.name}\"); }", :function, piece.name, origin)
  end
end
