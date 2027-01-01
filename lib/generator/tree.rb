require "json"
require "open3"

module Tree
  QUIET = %w[ImplicitCastExpr ParenExpr CStyleCastExpr ConstantExpr]

  def self.of(unit, names)
    return {} if names.empty?

    text = unit.pieces.map { |piece| piece.kind == :function && !names.include?(piece.name) ? "#{(piece.source || piece.text)[/\A[^{]*/]};\n" : "#{piece.source || piece.text}\n" }.join
    told, error = read(text)
    told = told.select { |node| node["kind"] == "FunctionDecl" && names.include?(node["name"]) && body(node) }.to_h { |node| [node["name"], node] }
    left = names - told.keys
    abort("clang does not read #{left.join(" ")}\n#{error}") if left.any?
    told
  end

  def self.read(text)
    told, error, = Open3.capture3("clang", "-x", "c", "-w", "-fsyntax-only", "-ferror-limit=0", "-Xclang", "-ast-dump=json", "-", stdin_data: text)
    [JSON.parse(told, max_nesting: false)["inner"], error]
  end

  def self.body(node) = inner(node).find { |one| one["kind"] == "CompoundStmt" }

  def self.inner(node) = node["inner"].to_a.select { |one| one["kind"] }

  def self.bare(node)
    node = inner(node).last while node && QUIET.include?(node["kind"])
    node
  end

  def self.parameters(node) = inner(node).select { |one| one["kind"] == "ParmVarDecl" }

  def self.type(node) = node.dig("type", "qualType").to_s
end
