require "prism"

class Literals
  LIMIT = 10_000
  UNKNOWN = Object.new.freeze

  def initialize(tree)
    @written = {}
    @reading = []
    read(tree)
  end

  def known?(node) = value(node) != UNKNOWN

  def value(node)
    case node
    when Prism::StringNode then node.unescaped.scrub
    when Prism::SymbolNode then node.unescaped.scrub.to_sym
    when Prism::IntegerNode then node.value
    when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then joined(node.parts)
    when Prism::EmbeddedStatementsNode then value(node.statements)
    when Prism::StatementsNode, Prism::ParenthesesNode then node.compact_child_nodes.then { |nodes| nodes.one? ? value(nodes.first) : UNKNOWN }
    when Prism::ArrayNode then all(node.elements)
    when Prism::CallNode then called(node)
    when Prism::ConstantReadNode, Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then held(node.name)
    else UNKNOWN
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
    return UNKNOWN if node.nil? || @reading.include?(name)

    @reading << name
    value(node).tap { @reading.pop }
  end

  def all(nodes)
    values = nodes.map { |node| value(node) }
    values.include?(UNKNOWN) ? UNKNOWN : values
  end

  def joined(nodes)
    values = all(nodes)
    values.equal?(UNKNOWN) ? values : values.join
  end

  def plain(result)
    case result
    when String then result.encode("UTF-8", invalid: :replace, undef: :replace).scrub
    when Array then result.map { |part| plain(part) }
    else result
    end
  end

  def called(node)
    return UNKNOWN if node.receiver.nil? || node.block

    receiver = value(node.receiver)
    arguments = all(node.arguments&.arguments.to_a)
    return UNKNOWN if receiver.equal?(UNKNOWN) || arguments.equal?(UNKNOWN) || [receiver, *arguments].flatten.any? { |part| part.is_a?(Integer) && part.abs > LIMIT }
    method = receiver.class.instance_method(node.name)
    return UNKNOWN if Object.method_defined?(node.name) && Object.instance_method(node.name).owner.equal?(method.owner)

    result = receiver.dup.public_send(node.name, *arguments)
    case result
    when String, Symbol, Array then plain(result)
    else UNKNOWN
    end
  rescue StandardError
    UNKNOWN
  end
end
