class Specials
  Read = Struct.new(:letter, :body, :held)

  attr_reader :text

  def initialize(told, asks, heads, marks)
    @one, @step = marks[:one], (marks[:many] - marks[:one]) / 999
    @lines, @entries, @used = [], [], []
    told.each_value do |piece|
      reads = reads(piece)
      next if reads.size < 2 || reads.map(&:held).uniq(&:object_id).size > 1

      asks.each { |rows| join(piece, reads, rows) if @entries.empty? }
    end
    @text = <<~C
      #{@used.uniq.filter_map { |name| heads[name] && "extern #{heads[name]};" }.join("\n")}
      #{@lines.join("\n")}
      const struct root_special { const char *name; void *body; int argc; } root_specials[] = { #{@entries.join}{ 0, 0, 0 } };
    C
  end

  private

  def reads(piece)
    piece.body.all(:SwitchStmt).flat_map { |node| node.kids[1].kids.each_cons(2).to_a }.filter_map do |one, two|
      next unless one.kind == :CaseStmt && two.kind == :BreakStmt && one.kids.last.assign? && (call = one.kids.last.kids[1]).called && call.given.size == 1 && call.given[0].home

      Read.new(one.kids[0].value, call.called, call.given[0].home)
    end
  end

  def join(piece, reads, rows)
    letters = rows.filter_map(&:first)
    return unless letters.any? && (letters - reads.map(&:letter)).empty? && rows.size == reads.size

    numbered = rows.find { |row| row[3].zero? }
    count = piece.body.each.find { |node| node.assign? && node.kids[1].called && node.kids[1].given.size == 2 && node.kids[1].given[0].cast? && node.kids[1].given[0].type == "int" && node.kids[1].given[1].to?(reads[0].held) }&.kids&.at(1)
    add(numbered[2], count.called, "(int)(((long)n - #{@one}) / #{@step} + 1), ", true) if numbered && count
    rows.each do |row|
      read = reads.find { |item| row[0] ? item.letter == row[0] : rows.none? { |other| other[0] == item.letter } }
      add(row[2], read.body, "", false) unless count && row.equal?(numbered)
    end
  end

  def add(name, body, given, counted)
    @used << body
    @lines << "static VALUE special_#{@entries.size}(VALUE self#{", VALUE n" if counted}) { return #{body}(#{given}self); }"
    @entries << "{ \"#{name}\", (void *)special_#{@entries.size}, #{counted ? 1 : 0} }, "
  end
end
