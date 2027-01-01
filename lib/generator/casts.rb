require_relative "unit"

class Types
  attr_reader :records, :names

  def initialize(units)
    @records, @names, @texts, @enums = {}, {}, {}, []
    units.each do |unit|
      unit.pieces.each do |piece|
        piece.nodes&.each do |node|
          @enums.concat(node.all(:EnumDecl)) if %i[EnumDecl RecordDecl].include?(node.kind)
          if node.kind == :RecordDecl && node[:full] && node.name && !@records[node.name] then @records[node.name], @texts[node.name] = node, piece
          elsif node.kind == :TypedefDecl && !@names[node.name] then @names[node.name], @records[node.name] = piece.nodes.find { |one| one.kind == :RecordDecl && one[:full] && one.name.nil? } ? [node.type, piece.record] : [node.type, nil]
          end
        end
      end
    end
    @records.compact!
  end

  def constant(name)
    @constants ||= @enums.each_with_object({}) do |node, all|
      last = -1
      node.kids.each { |kid| all[kid.name] ||= last = kid.kids.find { |one| one.value.is_a?(Integer) }&.value || last + 1 if kid.kind == :EnumConstantDecl }
    end
    @constants[name]
  end

  def text(tag) = @texts[tag]&.then { |piece| "#{piece.tree.of(@records[tag])};" }

  def tag(type)
    bare = Tree::Type.bare(type)
    return bare.delete_prefix("struct ") if bare.start_with?("struct ")

    inner = @names[bare] or return
    @records[bare] ? bare : plain(inner) && tag(inner)
  end

  def pointed(type)
    inner = Tree::Type.pointed(type)
    inner && tag(inner)
  end

  def first_of(type)
    bare = Tree::Type.bare(type)
    bare = @names[bare] while plain(type) && @names[bare] && @names[bare] != bare
    return bare if plain(type)

    tag = pointed(type)
    tag ? "struct #{tag} *" : type
  end

  def function?(type)
    return false if type.include?("(unnamed ") || type.include?("(anonymous ")
    return true if type.include?("(")

    bare = type.delete_suffix("*").strip
    @names[bare] && !bare.start_with?("struct ") ? function?(@names[bare]) : false
  end

  def array?(type)
    return true if type.end_with?("]")

    @names[type] ? array?(@names[type]) : false
  end

  def members(tag) = (@members ||= {})[tag] ||= @records[tag].then { |record| record ? record.kids.select { |kid| kid.kind == :FieldDecl && kid.name }.map { |kid| [kid.name, pointed(kid.type), kid] } : [] }

  def first(tag) = @records[tag]&.kids&.find { |kid| kid.kind == :FieldDecl }

  def plain(type) = !type.match?(/[*(\[]/)
end

class Casts
  def self.tags(types, base)
    found = base.to_h { |name| [name, true] }
    loop do
      size = found.size
      types.records.each_key { |name| (first = types.first(name)) && types.plain(first.type) && found[types.tag(first.type)] && found[name] = true }
      types.names.each { |name, type| found[name] = true if types.plain(type) && found[types.tag(type)] }
      return found.keys if found.size == size
    end
  end

  def self.marked(units, types)
    makers = units.flat_map(&:functions).select { |piece| piece.result.split.last == "VALUE" }.to_h { |piece| [piece.name, true] }
    casts = units.flat_map { |unit| unit.functions.flat_map { |piece| piece.body.all(:CStyleCastExpr).filter_map { |cast| types.pointed(cast.type) if makers[cast.kids[0].called] } } }.uniq
    casts.select { |tag| (first = types.first(tag)) && first.name == "flags" && Tree::Type.bare(first.type) == "VALUE" }
  end

  def self.heads(types, tags, base) = tags.filter_map { |tag| (first = types.first(tag)) && types.plain(first.type) && types.tag(first.type) == base && first.name }.uniq

  def initialize(tags, noted, hidden = [], heads = [])
    @tags, @noted, @hidden, @heads = [tags, noted, hidden, heads].map { |list| list.to_h { |name| [name, true] } }
  end

  def rewrite(piece, pen)
    above = {}.compare_by_identity
    marks = piece.body.all(:CaseStmt).flat_map { |node| node.kids[0...-1].flat_map { |kid| kid.each.to_a } }.to_h { |node| [node, true] }.compare_by_identity
    piece.body.trail { |node, list| above[node] = list.last }
    above.each_key { |node| turn(node, above[node], pen) if node.cast? && !marks.key?(node) }
  end

  private

  def content(type) = Tree::Type.pointed(type)&.delete_prefix("struct ")&.then { |tag| tag if @tags[tag] }

  def value?(node) = node.kind == :DeclRefExpr && %w[ParmVarDecl VarDecl].include?(node[:of].to_s) && Tree::Type.bare(node.type) == "VALUE" && !node.type.include?("*")

  def turn(node, up, pen)
    given = node.kids[0]
    head = pen.tree.cut(node.from, given.outer).strip
    if (tag = content(node.type))
      return if number?(given)

      size = @hidden[tag] ? 0 : up && up.kind == :MemberExpr && @heads[up.name] ? "sizeof(struct #{Core.base})" : "sizeof(#{node.type.delete_suffix("const").rstrip.delete_suffix("*").rstrip})"
      pen.put(node, "(#{head}#{@noted[tag] ? "root_note" : "root_view"}((unsigned long)(", given, "), #{size}))")
    elsif node.type == "VALUE"
      pen.put(node, "root_name((unsigned long)(", given, "))") unless number?(given)
    elsif Tree::Type.pointed(node.type).then { |kind| %w[char unsigned\ char].include?(kind) } && value?(given)
      pen.put(node, "(#{head}root_view(", given, ", sizeof(struct #{Core.base}) + 1))")
    elsif value?(given) && up&.kind == :BinaryOperator && up.name == "+" && up.kids[0].equal?(node) && beyond?(up.kids[1])
      pen.put(node, "(#{head}root_view(", given, ", ", up.kids[1], " + 1))")
    elsif node.type.end_with?(" *") && Tree::Type.bare(node.type) == "void" && up&.kind == :VarDecl && (tag = content(up.type))
      kind = up.type.delete_suffix("const").delete_suffix("restrict").rstrip
      pen.put(node, "((#{kind})#{@noted[tag] ? "root_note" : "root_view"}((unsigned long)(", given, "), #{@hidden[tag] ? 0 : "sizeof(#{kind.delete_suffix("*").rstrip})"}))") unless number?(given)
    end
  end

  def number?(node) = node.kind == :IntegerLiteral || (node.kind == :UnaryOperator && node.name == "-" && node.kids[0].kind == :IntegerLiteral)

  def beyond?(node)
    asked = node[:asked]
    asked && @tags[Tree::Type.bare(asked).delete_prefix("struct ")]
  end
end
