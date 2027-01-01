class Region
  def self.turned(piece)
    marks, leaps = %w[setjmp longjmp].map { |word| piece.body.calls.select { |node| node.called.end_with?(word) } }
    return if marks.empty? && leaps.empty?

    pen = piece.pen
    owns = marks.filter_map { |mark| mark.given[0].then { |place| place.kids[0].home if place.kind == :MemberExpr && !place[:arrow] } }.uniq
    owns.each { |own| kept(piece, pen, own) }
    marks.each do |mark|
      place = mark.given[0]
      next unless place.kind == :MemberExpr && owns.any? { |own| place.kids[0].to?(own) }

      room = "#{place.kids[0].name}_room"
      pen.put(mark, "root_region(#{room}, root_mark(root_region_begin(#{room}, ", place, ")))")
    end
    piece.body.each do |node|
      node.kids.each_cons(2) do |set, leap|
        next unless leaps.include?(leap) && set.assign? && set.kids[1].kind == :DeclRefExpr

        pen.put(leap, "root_leap(", leap.given[0], ", ", set.kids[1], ")")
        leaps -= [leap]
      end
    end
    leaps.each { |leap| pen.put(leap, "absent(\"#{piece.name}\")") }
  end

  def self.kept(piece, pen, own)
    room = "#{own.name}_room"
    left = piece.body.each.select { |node| node.assign? && node.kids[0].kind == :MemberExpr && node.kids[0][:arrow] && node.kids[1].kind == :MemberExpr && node.kids[1].kids[0].to?(own) }
    held = piece.body.all(:DeclStmt).find { |node| node.kids.include?(own) }
    raise "where #{own.name} begins and ends is not read in: #{piece.top}" if held.nil? || left.empty?

    pen.put(held, held, " long #{room}[64];")
    left.each { |node| pen.put(node, node, "; root_region_end(#{room})") }
  end
end
