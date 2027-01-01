class Ceded
  WRITES = /\Aglobal_variable_(?:\w+_)?write_node\z/

  attr_reader :names

  def initialize(functions, scripts)
    names = functions.flat_map { |piece| piece.body.calls.filter_map { |call| fixed(call) } }.uniq
    trees = scripts.map { |file| Ruby::Prism.parse_file(file).value }.to_h { |tree| [tree, walk(tree).filter_map { |node| node.name.to_s if node.type.match?(WRITES) }] }.reject { |_, list| (list & names).empty? }
    @names = trees.values.flatten.uniq.sort
  end

  private

  def fixed(call)
    word = call.given[0]&.value
    return unless word.is_a?(String) && (call.called == "rb_define_readonly_variable" || (call.called == "rb_define_virtual_variable" && call.given[2].value == 0))

    Ruby::Prism.parse(word).value.statements.body[0].unescaped
  end

  def walk(node) = node.is_a?(Ruby::Prism::DefNode) ? [] : [node, *node.compact_child_nodes.flat_map { |child| walk(child) }]
end
