require "prism"

class Ceded
  FIXED = /\brb_define_(?:readonly_variable\s*\(\s*"(?<plain>(?:[^"\\]|\\.)+)"|virtual_variable\s*\(\s*"(?<made>(?:[^"\\]|\\.)+)"\s*,\s*\w+\s*,\s*0\s*\))/
  WRITES = [Prism::GlobalVariableWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode, Prism::GlobalVariableOperatorWriteNode].freeze

  attr_reader :names

  def initialize(sources, scripts)
    names = sources.flat_map { |source| source.to_enum(:scan, FIXED).map { ($~[:plain] || $~[:made]).gsub(/\\(.)/, '\1') } }.uniq
    trees = scripts.map { |file| Prism.parse_file(file).value }.to_h { |tree| [tree, walk(tree).filter_map { |node| node.name.to_s if WRITES.include?(node.class) }] }.reject { |_, list| (list & names).empty? }
    @names = trees.values.flatten.uniq.sort
  end

  private

  def walk(node) = node.is_a?(Prism::DefNode) ? [] : [node, *node.compact_child_nodes.flat_map { |child| walk(child) }]
end
