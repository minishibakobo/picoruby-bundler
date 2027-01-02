require_relative "tree"

class Syntax
  def self.file(path, flags) = Tree.file(path, flags).map { |node| new(node) }

  attr_reader :node

  def initialize(node) = @node = node

  def kind = @node["kind"]

  def name = @node["name"] || @node.dig("referencedDecl", "name")

  def type = @node.dig("type", "qualType")

  def parts = @parts ||= Tree.inner(@node).map { |inner| Syntax.new(inner) }

  def all = [self, *parts.flat_map(&:all)]

  def calls = all.select { |part| part.kind == "CallExpr" }

  BOUND = %w[IfStmt ForStmt WhileStmt SwitchStmt ConditionalOperator BinaryConditionalOperator].freeze

  def free = [self, *loose.flat_map(&:free)]

  def loose
    return parts.take(1) if kind == "BinaryOperator" && %w[&& ||].include?(@node["opcode"])
    return parts unless BOUND.include?(kind)

    kind == "IfStmt" && parts.first.calls.any? { |call| call.called.to_s.match?(/\A_*(?:builtin_)?(?:sig)?setjmp\z/) } ? parts.take(2) : parts.take(1)
  end

  def called = parts.first&.bare&.then { |part| part.name if part.kind == "DeclRefExpr" }

  def given = parts.drop(1)

  def bare = (found = Tree.bare(@node)).equal?(@node) || found.nil? ? self : Syntax.new(found)

  def body = parts.find { |part| part.kind == "CompoundStmt" }
end
