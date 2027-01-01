require_relative "answer"

class Twin
  attr_reader :text, :told, :made

  def initialize(told, given, lost, entered, checks = {})
    @told, @given, @entered, @checks = told, given, entered, checks
    kinds = told.select { |name, _| given[name] }.values.group_by { |piece| piece.parameters.size }
    @made = []
    @text = (lost & told.keys).sort.filter_map do |name|
      piece = told[name]
      own = piece.parameters
      body =
        if (framed = Answer.framed(piece)) then "return #{framed};"
        elsif own.empty? && (checked = checked(piece)) then "#{checked}();"
        elsif (asked = asked(piece)) then asked
        elsif (aside = aside(piece)) then aside
        elsif own.size > 1
          open = plain(piece, own.drop(1), own.first)
          other = kinds.fetch(own.size - 1, []).find { |item| plain(item, item.parameters) == open }
          "return #{other.name}(#{piece.given.drop(1).join(", ")});" if other
        end
      next unless body

      @made << name
      "#{piece.head}{ #{body} }"
    end.join("\n")
  end

  private

  def tail(piece)
    step, *more = piece.body.kids
    step.kids[0] if more.empty? && step&.kind == :ReturnStmt && step.kids[0]&.called
  end

  def asked(piece)
    own = piece.parameters
    call = tail(piece)
    return unless call && own.size == 3 && own.all? { |item| call.given.any? { |one| one.to?(item) } } && call.given.size > 3

    method = @entered.find do |name, _|
      other = @told[name]
      next unless other && other != piece && (found = tail(other)) && found.called == call.called && found.given.size == call.given.size

      call.given.zip(found.given).all? do |one, two|
        at = own.index { |item| one.to?(item) }
        next two.to?(other.parameters[at]) if at

        Answer.canon(one, nil) == Answer.canon(two, nil) || (one.value.is_a?(Integer) && two.calls.any? { |inner| inner.given.empty? })
      end
    end
    names = piece.given
    "return rb_funcall_passing_block(#{names[2]}, rb_intern(#{method.last.dump}), #{names[0]}, #{names[1]});" if method
  end

  def checked(piece, depth = 3)
    return unless piece.result.split.last == "void"

    piece.body.calls.select { |call| call.given.size == 1 && call.given[0].kind == :DeclRefExpr && call.called != piece.name }.each do |call|
      same = @checks[call.called] || (depth.positive? && @told[call.called] && checked(@told[call.called], depth - 1)) and return same
    end
    nil
  end

  def aside(piece)
    names = piece.parameters.to_h { |item| [item, item.name] }.compare_by_identity
    while (call = tail(piece)) && (inner = @told[call.called]) && !@given[call.called]
      pen = pen(piece, names)
      names = inner.parameters.zip(call.given.map { |item| "(#{pen.whole(item)})" }).to_h.compare_by_identity
      piece = inner
    end
    hold, test, *more = piece.body.kids
    decl = hold.kids[0] if hold&.kind == :DeclStmt
    return unless more.empty? && decl&.init&.called && decl.type.end_with?("*") && test&.kind == :IfStmt && test[:hasElse] && test.kids[0].terms("&&")[0].to?(decl) && !@given[decl.init.called]

    pen(piece, names).whole(test.kids[2])
  end

  def pen(piece, names)
    Pen.new(piece.tree).tap { |pen| piece.body.all(:DeclRefExpr).each { |node| pen.put(node, names[node.home]) if names[node.home] && names[node.home] != node.name } }
  end

  def plain(piece, names, first = nil)
    marks = names.each_with_index.to_h { |item, index| [item, "@#{index}"] }.compare_by_identity
    marks[first] = "@now" if first
    now = first ? nil : piece.body.calls.find { |call| call.given.size == 1 && call.given[0].value == 1 }
    shown(piece.body, marks, now && shown(now, marks, nil, 0), 8)
  end

  def shown(node, marks, now, depth)
    return marks[node.home] if node.kind == :DeclRefExpr && marks[node.home]

    if node.called && depth.positive? && (inner = @told[node.called]) && inner.parameters.size == node.given.size && (step = inner.body.kids).size == 1 && step[0].kind == :ReturnStmt && step[0].kids[0]
      words = inner.parameters.zip(node.given.map { |item| shown(item, marks, now, depth) }).to_h.compare_by_identity
      return shown(step[0].kids[0], words, now, depth - 1)
    end
    text = "(#{node.kind} #{node.name} #{node.value} #{node.type if node.cast?} #{node.kids.map { |kid| shown(kid, marks, now, depth) }.join(" ")})"
    now && text == now ? "@now" : text
  end
end
