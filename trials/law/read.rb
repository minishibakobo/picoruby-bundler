# read.rb <units.bin> <out> : what the syntax tree tells of every function, and what CRuby declares
require "#{ENV["S"]}/link/gen/lib/generator/core"
require "etc"
units, machine = Marshal.load(File.binread(ARGV[0]))
one = ->(node) { Tree.bare(node) }
word = lambda do |node|
  node = one[node] or next [:none]
  case node["kind"]
  when "DeclRefExpr" then d = node["referencedDecl"]; [{ "ParmVarDecl" => :own, "FunctionDecl" => :function, "EnumConstantDecl" => :enum }.fetch(d["kind"], :name), d["name"]]
  when "IntegerLiteral", "CharacterLiteral" then [:number, node["value"].to_i]
  when "StringLiteral" then [:text, node["value"]]
  when "CallExpr", "StmtExpr" then (said = Tree.all(node).find { |part| part["kind"] == "StringLiteral" }) ? [:text, said["value"]] : [:call, node["kind"] == "CallExpr" ? word[Tree.inner(node).first]&.last : nil]
  when "UnaryOperator" then [:unary, node["opcode"], word[Tree.inner(node).first]]
  when "MemberExpr" then [:member, node["name"]]
  else (inside = Tree.all(node).filter_map { |part| part.dig("referencedDecl", "name") if part.dig("referencedDecl", "kind") == "FunctionDecl" }.uniq).any? ? [:choice, inside] : [:other, node["kind"]]
  end
end
result = Crew.map(units) do |object, unit|
  own = unit.functions.select { |piece| !piece.origin.to_s.include?("/include/") || piece.text.include?("{") }
  text = unit.pieces.map { |piece| (piece.source || piece.text).gsub(/^#.*$/, "") }.join("\n")
  told, = Open3.capture3("clang", "-x", "c", "-w", "-fsyntax-only", "-ferror-limit=0", "-Xclang", "-ast-dump=json", "-", stdin_data: text)
  top = JSON.parse(told, max_nesting: false)["inner"]; told = nil
  origin = unit.functions.to_h { |piece| [piece.name, piece.origin.to_s] }
  top.select { |node| node["kind"] == "FunctionDecl" && Tree.body(node) }.to_h do |node|
    calls, members, refs = [], [], []
    queue = [Tree.body(node)]
    while (part = queue.pop)
      kids = Tree.inner(part); queue.concat(kids)
      case part["kind"]
      when "CallExpr" then calls << [word[kids.first], kids.drop(1).map(&word), part.dig("type", "qualType")]
      when "MemberExpr" then members << [Tree.type(kids.first).delete_suffix("*").strip, part["name"]]
      when "DeclRefExpr" then refs << part["referencedDecl"]["name"] if part.dig("referencedDecl", "kind") == "FunctionDecl"
      end
    end
    [node["name"], { object:, origin: origin[node["name"]], static: node["storageClass"] == "static", type: Tree.type(node), list: Tree.parameters(node).map { |item| [item["name"], Tree.type(item)] }, calls:, members: members.uniq, refs: refs.uniq }]
  end
end
public = units.flat_map { |_, unit| unit.pieces.select { |piece| piece.kind == :prototype && piece.origin.to_s.include?("/include/ruby") && !piece.text.match?(/\bstatic\b/) }.map(&:name) }.uniq
File.binwrite(ARGV[1], Marshal.dump([units.map(&:first).zip(result).to_h, machine, public]))
puts "#{result.sum(&:size)} functions, #{public.size} public"
