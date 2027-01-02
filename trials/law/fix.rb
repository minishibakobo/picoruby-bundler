t=File.read("#{__dir__}/read.rb")
t.sub!('  else [:other, node["kind"]]') { %q(  else (inside = Tree.all(node).filter_map { |part| part.dig("referencedDecl", "name") if part.dig("referencedDecl", "kind") == "FunctionDecl" }.uniq).any? ? [:choice, inside] : [:other, node["kind"]]) } or abort
File.write("#{__dir__}/read.rb",t)
