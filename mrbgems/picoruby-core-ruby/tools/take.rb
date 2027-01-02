require "prism"

source, output = ARGV
found = Hash.new { |all, path| all[path] = [] }

names = lambda do |node|
  own = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::CallNode) ? [node.name.to_s] : []
  own + node.compact_child_nodes.flat_map(&names)
end
constants = lambda do |node|
  return [node.slice] if node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

  node.compact_child_nodes.flat_map(&constants)
end
inside = ->(node) { names.(node).any? { |name| name == "Primitive" || name.start_with?("__builtin") } }

walk = lambda do |node, path|
  case node
  when Prism::ClassNode, Prism::ModuleNode
    walk.(node.body, path + [node.constant_path.slice]) if node.body
  when Prism::SingletonClassNode
    nil
  when Prism::DefNode
    found[path] << [node.name, node.slice, constants.(node).uniq] unless path.empty? || node.receiver || inside.(node)
  when Prism::AliasMethodNode
    new, old = [node.new_name, node.old_name].map(&:unescaped)
    found[path] << [new, "alias #{new} #{old}", [], old] unless path.empty?
  else
    node.compact_child_nodes.each { |child| walk.(child, path) }
  end
end

Dir[File.join(source, "*.rb")].sort.each do |file|
  text = File.binread(file).force_encoding("UTF-8")
  walk.(Prism.parse(text).value, []) if text.match?(/\bPrimitive\b|\b__builtin/)
end

File.open(output, "w") do |file|
  found.each do |path, methods|
    name = path.join("::")
    file.puts "if Object.const_defined?(#{name.inspect})", "#{name}.class_eval do"
    methods.each do |method, text, needs, old|
      file.puts "unless method_defined?(:#{method}) || private_method_defined?(:#{method})" +
                needs.map { |need| " || !Object.const_defined?(#{need.inspect})" }.join +
                (old ? " || !method_defined?(:#{old})" : ""), text, "end"
    end
    file.puts "end", "end"
  end
end
