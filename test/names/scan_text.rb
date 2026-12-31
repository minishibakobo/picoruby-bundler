require_relative "finding"
require_relative "scan_ruby"

class TextScan
  HUNK = /^@@ -\d+(?:,\d+)? \+\d+(?:,\d+)? @@/

  def initialize(text, file:, cruby:, picoruby:)
    @text, @file, @cruby, @picoruby = text, file, cruby, picoruby
  end

  def findings = hunks + rubygems + rows + runs + quoted + embedded

  private

  def hunks
    @text.each_line.with_index(1).filter_map { |line, number| Finding.new(@file, number, "line of a source replaced", line.strip) if line.match?(HUNK) }
  end

  def rubygems
    found = @text.each_line.with_index(1).filter_map do |line, number|
      name = line[/\A[\s"'\-]*([\w.-]+)(?=$|["'\s:,(=])/, 1]
      Finding.new(@file, number, "name of RubyGem", name) if name && @cruby.rubygem?(name)
    end
    found.map(&:detail).uniq.size > 1 ? found : []
  end

  def rows
    lines = @text.each_line.with_index(1).reject { |line, _| line.strip.empty? }
    found = lines.map { |line, number| [number, row(line)] }.reject { |_, names| names.empty? }
    names = found.flat_map(&:last).uniq
    sure = names.any? { |name| @cruby.function?(name) || @cruby.qualified?(name) }
    return [] unless sure || (found.size > 1 && @cruby.table?(names, found.size == lines.size ? names.size : nil))

    found.select { |_, row| row.any? { |name| @cruby.strong?(name) } || found.size == lines.size }.map { |number, row| Finding.new(@file, number, "table of names", row.join(" ")) }
  end

  def row(line)
    whole = line.split(/[\s,"'`()]+/).select { |word| @cruby.qualified?(word) }
    return whole if whole.any?

    fields = line.strip.delete_prefix("- ").split(/[\s,:=|;"'`\[\]{}()<>]+/).reject(&:empty?)
    names = fields.select { |field| @cruby.name?(field) || @cruby.qualified?(field) }
    return names if fields.any? && names.size == fields.size

    exact = names.select { |name| @cruby.function?(name) || @cruby.qualified?(name) }
    exact |= [fields.first] if fields.any? && @cruby.name?(fields.first) && line.match?(/\A\W*#{Regexp.escape(fields.first)}["'`]?\s*[:=|,\t]/)
    exact
  end

  def runs
    return [] unless shell?

    @text.each_line.with_index(1).filter_map do |line, number|
      listed = line[/\bin\s+([^;]*)/, 1].to_s.split
      runs = line.split(/[\s;]+/).chunk_while { |*pair| pair.all? { |word| @cruby.name?(word) } }
      names = [listed, *runs].find { |words| words.all? { |word| @cruby.name?(word) } && @cruby.table?(words.uniq, words.equal?(listed) ? words.uniq.size : nil) }
      Finding.new(@file, number, "table of names", names.join(" ")) if names
    end
  end

  def shell? = @file.end_with?("sh") || @text.match?(/\A#!.*sh\b/)

  def quoted
    return [] unless shell?

    @text.to_enum(:scan, /'([^']*)'|"((?:\\.|[^"\\])*)"|<<-?\s*['"]?(\w+)['"]?.*?\n(.*?)^\s*\3$/m).flat_map do
      match = Regexp.last_match
      line = match.pre_match.count("\n") + 1
      text = match.captures.values_at(0, 1, 3).compact.first
      pieces = text.scan(%r{\bs([/|#,])(.*?)(?<!\\)\1}).map(&:last)
      pieces.select { |piece| @picoruby.part?(piece) }.map { |piece| Finding.new(@file, line, "line of PicoRuby named", piece) } + ruby(text, line)
    end
  end

  def embedded
    parts = @text.scan(/<%[-=]?(.*?)-?%>/m).flatten
    parts.empty? ? [] : ruby(parts.join("\n"), 1)
  end

  def ruby(text, line)
    tree = RubyScan.tree(text) or return []
    facts = RubyFacts.new(@cruby).tap { |list| list.read(tree) }
    RubyScan.new(tree, file: @file, line: line, cruby: @cruby, picoruby: @picoruby, facts: facts).findings
  end
end
