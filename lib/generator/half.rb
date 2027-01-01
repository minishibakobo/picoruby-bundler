require_relative "unit"

class Half
  SUFFIX = "_half"

  def initialize(units, given, types)
    @given, @types = given, types
    @piece, @public = {}, {}
    units.each do |unit|
      unit.functions.each { |piece| @piece[piece.name] = piece }
      unit.pieces.each { |piece| (@public[piece.name] ||= []) << piece if piece.kind == :prototype }
    end
    @maker = maker
    @words = @piece.transform_values { |piece| piece.node.names.select { |word| @piece[word] || word == @maker } }
    near = @words.select { |_, words| words.include?(@maker) }.keys
    @makers = @words.keys.select { |name| reach(name).intersect?(near) }
    @whole = whole
    @tag = tag
  end

  def narrowed = [@tag, *kept.keys].uniq

  def kept = @kept ||= parts.to_h { |tag| [tag, members(tag) & read] }.reject { |_, names| names.empty? }

  def narrow(piece) = Half.narrow(piece, kept)

  def self.narrow(piece, kept)
    names = kept[piece.record&.name] or return
    pen = Pen.new(piece.tree)
    piece.record.all(:FieldDecl).each { |field| pen.put(field, "") if names.include?(field.name) }
    piece.text = "#{pen.of(piece.node)}#{piece.rest}"
  end

  def lend(unit)
    @given.each_key do |name|
      core = only(name)&.called
      next if name == @whole || !@piece[core] || !makes?(reach(core))

      piece = unit.functions.find { |item| item.name == core } or next
      first = piece.parameters[0]
      kept = piece.body.kids.last.then { |step| step.kids[0]&.home if step.kind == :ReturnStmt } or next
      inner = @words[core].select { |word| @piece[word]&.result.to_s.split.last == "VALUE" && makes?(reach(word)) }
      sets = piece.body.each.select { |node| node.assign? && node.kids[0].to?(kept) && inner.include?(node.kids[1].called) && node.kids[1].given[0]&.to?(first) }
      next if sets.empty?

      piece.pen.put(around(piece.body, sets), "#{kept.name} = #{name}(#{first.name});".then { |text| sets.include?(around(piece.body, sets)) ? text.delete_suffix(";") : text })
      piece.body.all(:CStyleCastExpr).select { |node| node.type == "void" }.each do |node|
        call = node.calls.find { |item| inner.include?(item.called) && item.given.size == 1 } or next
        piece.pen.put(node, "(void)#{name}(", call.given[0], ")")
      end
      lent = sets.map { |node| node.kids[1].called }
      unit.functions.select { |item| lent.include?(item.name) && alone?(item) }.each { |item| item.pen.put(item.body, "{ return #{name}(#{item.given[0]}); }") }
    end
  end

  def divide(unit)
    whole = unit.functions.find { |piece| piece.name == @whole } or return
    core = only(@whole).called
    return unless @piece[core]&.static?

    names = near(core)
    others = unit.functions.select { |piece| piece.name != @whole && !@given[piece.name] && only(piece.name)&.called == core }
    others.each do |piece|
      call = only(piece.name)
      piece.pen.put(piece.body, "{ unsigned long made = #{@whole}(#{piece.given.join(", ")}); root_half_begin(#{piece.given.first}); return root_half_end(made, #{core}#{SUFFIX}(", *call.given.flat_map { |item| [item, ", "] }[0...-1], ")); }")
    end
    place = unit.pieces.index { |piece| piece.kind == :function && (piece.name == @whole || others.include?(piece)) }
    copies = names.map { |name| copy(unit.functions.find { |piece| piece.name == name }, names) }
    copies.each { |piece| unit.add(piece.top, :prototype, piece.name, piece.origin, place) }
    unit.pieces.push(*copies.each { |piece| piece.top = nil })
    pen = Pen.new(whole.tree)
    pen.put(only(@whole).kids[0], "#{core}#{SUFFIX}")
    head = whole.renamed("root_half")
    unit.add("#{head}#{pen.of(whole.body)}", :function, "root_half", whole.origin)
  end

  private

  def only(name)
    steps = @piece[name]&.body&.kids or return
    steps[0].kids[0] if steps.size == 1 && steps[0].kind == :ReturnStmt && steps[0].kids[0]&.called
  end

  def single(found, what)
    found.uniq.size == 1 ? found.first : abort("the source of CRuby does not tell #{what}: #{found.uniq.join(" ")}")
  end

  def maker
    found = @public.values.flatten.select { |piece| @given[piece.name] && piece.origin.to_s.end_with?(".h") && File.basename(File.dirname(piece.origin)) == "gc" }
    single(found.select { |piece| piece.result.split.last == "VALUE" && piece.parameters.any? { |item| item.name && item.type == "size_t" } }.map(&:name), "what allocates")
  end

  def whole
    found = @given.keys.select do |name|
      core = only(name)&.called
      core && @piece[core] && @piece[name].parameters.any? && makes?(reach(core)) && @piece.any? { |other, _| other != name && !@given[other] && only(other)&.called == core }
    end
    single(found, "what makes a class")
  end

  def tag
    names = reach(only(@whole).called)
    body = names.select { |name| @words[name].any? { |word| @piece[word]&.origin != @piece[name].origin && @makers.include?(word) } }
    found = body.flat_map { |name| @piece[name].node.each.flat_map { |node| node.kind == :VarDecl || node.kind == :ParmVarDecl || node.cast? ? [node.type] : [node[:asked]] }.compact.filter_map { |type| Tree::Type.bare(type).delete_suffix("*").split.then { |words| words[1] if words[0] == "struct" } || @types.pointed(type) } }.uniq & Casts.tags(@types, [Core.base])
    single(found.select { |tag| (found - [tag]).none? { |other| @types.records[tag].all(:FieldDecl).any? { |field| @types.plain(field.type) && @types.tag(field.type) == other } } }, "the content of a class")
  end

  def makes?(names) = names.any? { |name| name == @maker || @makers.include?(name) || (@words[name] || []).intersect?(@makers) }

  def alone?(piece) = piece.parameters.drop(1).none? { |item| piece.body.each.any? { |node| node.to?(item) } }

  def around(body, sets)
    chain = nil
    body.trail { |node, above| chain = (chain ? chain & [*above, node] : [*above, node]) if sets.any? { |set| set.equal?(node) } }
    chain = chain.reverse.take_while { |node| !node.equal?(body) }
    spans = chain.select { |node| node.kind == :IfStmt }
    return sets.first if spans.empty?

    spans.drop(1).reduce(spans.first) { |inner, outer| outer[:hasElse] || outer.kids[1].steps.size > 1 || !outer.kids[1].steps[0].equal?(inner) ? (break inner) : outer }
  end

  def copy(piece, names)
    pen = Pen.new(piece.tree)
    piece.body.all(:DeclRefExpr).each { |node| pen.put(node, "#{node.name}#{SUFFIX}") if names.include?(node.name) }
    head = piece.renamed("#{piece.name}#{SUFFIX}")
    Unit::Piece.new("#{head}#{pen.of(piece.body)}", :function, "#{piece.name}#{SUFFIX}", piece.origin).tap { |made| made.soft, made.top = true, "#{head};" }
  end

  def near(name)
    found = [name]
    found.each { |item| found.concat(@words[item].select { |word| @piece[word]&.static? && @piece[word].origin == @piece[name].origin && !found.include?(word) }) }
    found
  end

  def reach(name)
    found = [name]
    found.each { |item| found.concat((@words[item] || []).select { |word| @piece[word]&.static? && (@piece[word].shared? || @piece[word].origin == @piece[name]&.origin) && !found.include?(word) }) }
    found
  end

  def read = @read ||= @given.keys.select { |name| @piece[name] }.map { |name| reach(name) }.reject { |names| makes?(names) }.flatten.uniq.flat_map { |name| @piece[name].pen.left(@piece[name].body).filter_map { |node| node.name if node.kind == :MemberExpr } }.uniq

  def parts
    outer = @types.records.values.select { |node| node.all(:FieldDecl).any? { |field| @types.plain(field.type) && @types.tag(field.type) == @tag } }
    [@tag, *outer.flat_map { |node| node.kids.select { |kid| kid.kind == :FieldDecl && @types.plain(kid.type) }.filter_map { |kid| @types.tag(kid.type) } }].uniq.select { |tag| @types.records[tag] }
  end

  def members(tag) = @types.records[tag].all(:FieldDecl).select { |field| field.type.end_with?("*", "VALUE") || @types.function?(field.type) }.map(&:name)
end
