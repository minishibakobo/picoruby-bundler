require "etc"
require "open3"
require "prism"
require "tmpdir"

class Hand
  HOLE = "hole"
  KIND = "hole_kind"
  SHAPES = [["", ""], ["", ";"], ["void around(void) {\n", "\n}"], ["void around(void) {\n", "\n;}"], ["void around", ""]].freeze
  PAIRS = { "(" => ")", "[" => "]", "{" => "}" }.freeze
  SYNTAX = /error: (?:expected|unknown type name|extraneous|type specifier missing|a type specifier|must use|unterminated|missing terminating|invalid (?:preprocessing|suffix|digit)|variable has incomplete type 'void'|stray|unexpected|illegal|parameter list without types)/
  ACTS = %w[equal l_brace].freeze

  Written = Data.define(:file, :parts) do
    def lines = parts.reject(&:last).flat_map { |part, line, _| part ? part.lines.each_with_index.reject { |text, _| text.strip.empty? }.map { |_, index| line + index } : [] }.uniq

    def text(holes)
      index = -1
      body = parts.map { |part,| part || holes[index += 1] || HOLE }.join
      body.lines.map { |line| line.strip.delete(";").split.then { |words| words.any? && words.all? { |word| [HOLE, KIND].include?(word) } && body.lines.size > 1 } ? "\n" : line }.join
    end

    def holes = parts.count { |part,| part.nil? }

    def each_line = parts.chunk_while { |one, _| !one[0].to_s.end_with?("\n") }.map { |list| with(parts: list) }
  end

  def self.count(root) = new(root).then { |hand| [hand.fixed, hand.inside.size] }

  def initialize(root)
    @root = root
  end

  def fixed = Dir.glob("fixed/**/*", base: @root).map { |file| File.join(@root, file) }.select { |file| File.file?(file) }.sum { |file| File.readlines(file).size }

  def inside
    @inside ||= Dir.mktmpdir do |work|
      prepare(work)
      queue = strings.each_with_index.to_a
      found = []
      Array.new(Etc.nprocessors) do |number|
        Thread.new do
          while (item, = queue.shift)
            place = File.join(work, number.to_s)
            found.concat(c?(item, place) ? [item] : item.each_line.then { |lines| lines.one? ? [] : lines.select { |line| c?(line, place) } })
          end
        end
      end.each(&:join)
      found.flat_map { |item| item.lines.map { |line| [item.file, line] } }.uniq.sort
    end
  end

  def strings
    Dir.glob("{bin,lib}/**/*", base: @root).select { |file| File.file?(File.join(@root, file)) && (file.end_with?(".rb") || File.open(File.join(@root, file), &:gets).to_s.match?(/\A#!.*ruby/)) }.sort.flat_map do |file|
      gather(Prism.parse_file(File.join(@root, file)).value, file)
    end
  end

  private

  def gather(node, file, names = {})
    names = written(node) if node.is_a?(Prism::DefNode)
    own = Written.new(file, parts(node, names)) if node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode)
    inner = node.is_a?(Prism::InterpolatedStringNode) ? node.parts.grep_v(Prism::StringNode) : node.compact_child_nodes
    [*own, *inner.flat_map { |child| gather(child, file, names) }]
  end

  def written(node)
    found = node.is_a?(Prism::LocalVariableWriteNode) ? { node.name => node.value } : {}
    node.compact_child_nodes.reduce(found) { |all, child| all.merge(written(child)) }
  end

  def parts(node, names, given = false)
    return [[node.unescaped, node.content_loc.start_line, given]] if node.is_a?(Prism::StringNode)

    node.parts.flat_map do |part|
      next [[part.unescaped, part.location.start_line, given]] if part.is_a?(Prism::StringNode)

      held = part.statements&.body&.first if part.is_a?(Prism::EmbeddedStatementsNode)
      value = names[held.name] if held.is_a?(Prism::LocalVariableReadNode)
      value.is_a?(Prism::StringNode) || value.is_a?(Prism::InterpolatedStringNode) ? parts(value, names.except(held.name), true) : [[nil, part.location.start_line, given]]
    end
  end

  def prepare(work)
    @head = File.join(work, "head.h")
    File.write(@head, "#include <ruby.h>\ntypedef int #{KIND};\n")
    @flags = ["-w", "-I#{RbConfig::CONFIG.fetch("rubyhdrdir")}", "-I#{RbConfig::CONFIG.fetch("rubyarchhdrdir")}"]
    system("clang", *@flags, "-x", "c-header", "-o", "#{@head}.pch", @head, exception: true)
  end

  def c?(item, place)
    return false unless acts?(item.text([]), place)

    guesses = [[], [KIND], [KIND] * item.holes, [""] * item.holes].uniq
    guesses.any? { |holes| SHAPES.any? { |before, after| reads?(before, closed(item.text(holes)), after, place) } }
  end

  def closed(text)
    open = tokens(text).each_with_object([]) { |mark, list| PAIRS.key?(mark) ? list << mark : (list.pop if PAIRS.value?(mark) && PAIRS[list.last] == mark) }
    open.empty? ? text : "#{text} #{HOLE} #{open.reverse.map { |mark| PAIRS[mark] }.join}"
  end

  def tokens(text) = text.gsub(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/m, "").scan(/[()\[\]{}]/)

  def reads?(before, text, after, place, known = [])
    File.write("#{place}.c", "#{known.map { |name| "extern int #{name};" }.join}\n#{before}#{text}#{after}\n")
    _, told, = Open3.capture3("clang", *@flags, "-include-pch", "#{@head}.pch", "-fsyntax-only", "-ferror-limit=0", "#{place}.c")
    return false if told.b.match?(SYNTAX)

    more = told.b.scan(/use of undeclared identifier '(\w+)'/).flatten.uniq - known
    more.empty? || reads?(before, text, after, place, known + more)
  end

  def acts?(text, place)
    File.write("#{place}.c", text)
    _, told, = Open3.capture3("clang", "-w", "-fsyntax-only", "-Xclang", "-dump-tokens", "#{place}.c")
    kinds = told.b.lines.filter_map { |line| line[/\A(\w+) '/, 1] }
    (kinds & ACTS).any? || kinds.each_cons(2).any? { |one, two| %w[identifier r_paren].include?(one) && two == "l_paren" }
  end
end

if $PROGRAM_NAME == __FILE__
  hand = Hand.new(File.expand_path(ARGV.fetch(0, File.join(__dir__, "..", ".."))))
  puts "fixed #{hand.fixed}", "strings #{hand.inside.size}"
  hand.inside.each { |file, line| puts "#{file}:#{line}" }
end
