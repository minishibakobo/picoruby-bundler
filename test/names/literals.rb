require "prism"

class Literals
  LIMIT = 10_000

  def initialize(tree)
    @written = {}
    @reading = []
    read(tree)
  end

  def known?(node) = value(node) != :unknown

  def value(node)
    case node
    when Prism::StringNode then node.unescaped.scrub
    when Prism::SymbolNode then node.unescaped.scrub.to_sym
    when Prism::IntegerNode then node.value
    when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then joined(node.parts)
    when Prism::EmbeddedStatementsNode then value(node.statements)
    when Prism::StatementsNode, Prism::ParenthesesNode then node.compact_child_nodes.then { |nodes| nodes.one? ? value(nodes.first) : :unknown }
    when Prism::ArrayNode then all(node.elements)
    when Prism::CallNode then called(node)
    when Prism::ConstantReadNode, Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then held(node.name)
    else :unknown
    end
  end

  private

  def read(node)
    case node
    when Prism::ConstantWriteNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
      @written[node.name] = @written.key?(node.name) ? nil : node.value
    when Prism::LocalVariableTargetNode, Prism::LocalVariableOperatorWriteNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode
      @written[node.name] = nil
    end
    node.compact_child_nodes.each { |child| read(child) }
  end

  def held(name)
    node = @written[name]
    return :unknown if node.nil? || @reading.include?(name)

    @reading << name
    value(node).tap { @reading.pop }
  end

  def all(nodes)
    values = nodes.map { |node| value(node) }
    values.include?(:unknown) ? :unknown : values
  end

  def joined(nodes)
    values = all(nodes)
    values == :unknown ? values : values.join
  end

  def plain(result)
    case result
    when String then result.encode("UTF-8", invalid: :replace, undef: :replace).scrub
    when Array then result.map { |part| plain(part) }
    else result
    end
  end

  def called(node)
    return :unknown if node.receiver.nil? || node.block

    receiver = value(node.receiver)
    arguments = all(node.arguments&.arguments.to_a)
    return :unknown if receiver == :unknown || arguments == :unknown || [receiver, *arguments].flatten.any? { |part| part.is_a?(Integer) && part.abs > LIMIT }
    return :unknown unless receiver.class.instance_method(node.name).owner.then { |owner| owner != Kernel && owner != BasicObject && owner != Object }

    result = receiver.dup.public_send(node.name, *arguments)
    case result
    when String, Symbol, Array then plain(result)
    else :unknown
    end
  rescue StandardError
    :unknown
  end
end
