require_relative "finding"
require_relative "scan_ruby"

class TextScan
  HUNK = /^@@ -\d+(?:,\d+)? \+\d+(?:,\d+)? @@/

  def initialize(text, file:, cruby:, picoruby:)
    @text, @file, @cruby, @picoruby = text, file, cruby, picoruby
  end

  def findings = hunks + rows + lines + runs + quoted + embedded

  private

  def hunks
    @text.each_line.with_index(1).filter_map { |line, number| Finding.new(@file, number, "line of a source replaced", line.strip) if line.match?(HUNK) }
  end

  def rows
    found = @text.each_line.with_index(1).filter_map do |line, number|
      names = row(line)
      Finding.new(@file, number, "table of names", names.join(" ")) if names.any?
    end
    found.size > 1 ? found : found.select { |finding| finding.detail.split.any? { |name| @cruby.function?(name) || @cruby.qualified?(name) } }
  end

  def row(line)
    fields = line.strip.delete_prefix("- ").split(/[\s,:=|;"'`\[\]{}()<>]+/).reject(&:empty?)
    names = fields.select { |field| @cruby.name?(field) || @cruby.qualified?(field) }
    return names if fields.any? && names.size == fields.size

    exact = names.select { |name| @cruby.function?(name) || @cruby.qualified?(name) }
    exact |= [fields.first] if fields.any? && @cruby.name?(fields.first) && line.match?(/\A\W*#{Regexp.escape(fields.first)}["'`]?\s*[:=|,\t]/)
    exact
  end

  def runs
    @text.each_line.with_index(1).filter_map do |line, number|
      names = line.split(/[\s;]+/).chunk_while { |*pair| pair.all? { |word| @cruby.name?(word) } }.find { |words| words.size > 1 && words.all? { |word| @cruby.name?(word) } }
      Finding.new(@file, number, "table of names", names.join(" ")) if shell? && names && @cruby.table?(names) && (names.size > 2 || line.match?(/\bin\s/))
    end
  end

  def shell? = @file.end_with?("sh") || @text.match?(/\A#!.*sh\b/)

  def quoted
    return [] unless shell?

    @text.to_enum(:scan, /'([^']*)'|"((?:\\.|[^"\\])*)"|<<-?\s*['"]?(\w+)['"]?.*?\n(.*?)^\s*\3$/m).flat_map do
      match = Regexp.last_match
      line = match.pre_match.count("\n") + 1
      text = match.captures.values_at(0, 1, 3).compact.first
      pieces = [text, *text.split(%r{(?<!\\)[/|#,]})]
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

  def lines
    @text.each_line.with_index(1).filter_map { |line, number| Finding.new(@file, number, "line of PicoRuby named", line.strip) if @picoruby.line?(line) }
  end
end
