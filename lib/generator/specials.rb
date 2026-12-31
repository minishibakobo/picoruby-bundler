require_relative "answer"

class Specials
  LETTER = /case\s*'(?<letter>\\?.)'\s*:/
  READ = /#{LETTER}\s*\w+\s*=\s*(?<body>\w+)\s*\(\s*(?<held>\w+)\s*\)\s*;\s*break\s*;/
  ASKS = /(?:#{LETTER}|(?<rest>default)\s*:)\s*(?<gen>\w+)\s*\(\s*\w+\s*,\s*\w+\s*\(\s*(?<name>\w+)\s*\)\s*,\s*(?<count>-?\d+)\s*\)\s*;\s*break\s*;/

  attr_reader :text

  def initialize(told, compilers, heads)
    @lines, @entries = [], []
    told.each_value do |source|
      reads = matches(source, READ)
      next if reads.size < 2 || reads.map { |found| found[:held] }.uniq.size > 1

      compilers.each { |compiler| join(source, reads, compiler) if @entries.empty? }
    end
    @text = <<~C
      #{@lines.join("\n").scan(/\b[a-z]\w*(?=\()/).uniq.filter_map { |name| heads[name] && "extern #{heads[name]};" }.join("\n")}
      #{@lines.join("\n")}
      const struct root_special { const char *name; void *body; int argc; } root_specials[] = { #{@entries.join}{ 0, 0, 0 } };
    C
  end

  private

  def matches(text, pattern) = text.to_enum(:scan, pattern).map { $~ }

  def join(source, reads, compiler)
    asks = matches(compiler, ASKS).slice_when { |one, two| two.begin(0) != one.end(0) + two.pre_match[one.end(0)..][/\A\s*/].size }.find { |list| list.filter_map { |found| found[:letter] }.then { |letters| letters.any? && (letters - reads.map { |found| found[:letter] }).empty? } && list.size == reads.size } or return
    numbered = asks.find { |found| found[:count] == "0" }
    count = source.match(/=\s*(\w+)\s*\(\s*\(int\)[^;]*,\s*#{reads.first[:held]}\s*\)\s*;/)
    add(numbered[:name], "#{count[1]}((int)rb_num2long(n), self)", true) if numbered && count
    asks.each do |found|
      read = reads.find { |item| found[:rest] ? asks.none? { |ask| ask[:letter] == item[:letter] } : item[:letter] == found[:letter] }
      add(found[:name], "#{read[:body]}(self)", false) unless count && found.equal?(numbered)
    end
  end

  def add(name, call, counted)
    @lines << "static VALUE special_#{@entries.size}(VALUE self#{", VALUE n" if counted}) { return #{call}; }"
    @entries << "{ \"#{name}\", (void *)special_#{@entries.size}, #{counted ? 1 : 0} }, "
  end
end
