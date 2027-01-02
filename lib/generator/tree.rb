require "json"
require "open3"

module Tree
  QUIET = %w[ImplicitCastExpr ParenExpr CStyleCastExpr ConstantExpr]

  def self.of(unit, names)
    return {} if names.empty?

    lines, text = {}, +""
    unit.pieces.each do |piece|
      from = text.count("\n") + 1
      own = piece.source || piece.text
      kept = piece.kind != :function || names.include?(piece.name)
      text << (kept ? own : "#{own[/\A[^{]*/]};").gsub(/^#.*$/, "") << "\n"
      lines[piece.name] = from..text.count("\n") if kept && piece.kind == :function
    end
    told, error, = Open3.capture3("clang", "-x", "c", "-w", "-fsyntax-only", "-ferror-limit=0", "-Xclang", "-ast-dump=json", "-", stdin_data: text)
    yield(text) if block_given?
    wrong = error.scan(/^<stdin>:(\d+):\d+: (?:fatal )?error:/).flatten.map(&:to_i)
    found = JSON.parse(told, max_nesting: false)["inner"].select { |node| node["kind"] == "FunctionDecl" && names.include?(node["name"]) && body(node) }.to_h { |node| [node["name"], node] }
    left = names.reject { |name| found[name] && lines[name] && wrong.none? { |line| lines[name].cover?(line) } }
    abort("clang does not read #{left.join(" ")}\n#{error}") if left.any?
    found
  end

  def self.file(path, flags)
    told, error, status = Open3.capture3("clang", *flags.grep(/\A-[ID]/), "-w", "-fsyntax-only", "-Xclang", "-ast-dump=json", path)
    abort("clang does not read #{path}\n#{error.lines.first(5).join}") unless status.success?
    JSON.parse(told, max_nesting: false)["inner"].select { |node| node["kind"] == "FunctionDecl" && body(node) }
  end

  def self.body(node) = inner(node).find { |one| one["kind"] == "CompoundStmt" }

  def self.inner(node) = node["inner"].to_a.select { |one| one["kind"] }

  def self.all(node) = [node, *inner(node).flat_map { |one| all(one) }]

  def self.bare(node)
    node = inner(node).last while node && QUIET.include?(node["kind"])
    node
  end

  def self.parameters(node) = inner(node).select { |one| one["kind"] == "ParmVarDecl" }

  def self.type(node) = node.dig("type", "qualType").to_s
end
