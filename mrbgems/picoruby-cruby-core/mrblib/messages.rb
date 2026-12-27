module CRubyCoreMessages
  CLASS_OF = Kernel.instance_method(:class)
  SINGLETON_METHODS_OF = Kernel.instance_method(:singleton_methods)

  def self.describe(object)
    return "nil" if nil.equal?(object)
    return "true" if true.equal?(object)
    return "false" if false.equal?(object)
    return "main" if MAIN.equal?(object)
    return "class #{object}" if Class === object
    return "module #{object}" if Module === object
    real_class = CLASS_OF.bind_call(object)
    return "#<#{real_class}:0x#{(object.__id__ * 8).to_s(16).rjust(16, "0")}>" unless SINGLETON_METHODS_OF.bind_call(object).empty?
    "an instance of #{real_class}"
  end

  def self.variable?(_name) = false

  def self.not_comparable(object, other)
    shown = other.nil? || Integer === other || Float === other || Symbol === other || true.equal?(other) || false.equal?(other) ? other.inspect : other.class
    raise ArgumentError, "comparison of #{object.class} with #{shown} failed: comparator returned nil"
  end

  def self.defined_for?(object, name)
    klass = begin
      class << object; self; end
    rescue ::TypeError
      object.class
    end
    klass.method_defined?(name) || klass.private_method_defined?(name) || klass.protected_method_defined?(name)
  end
end

CRubyCoreMessages.const_set(:MAIN, self)

class BasicObject
  private def method_missing(name, *args, &block)
    variable = ::CRubyCoreMessages.variable?(name)
    description = ::CRubyCoreMessages.describe(self)
    ::Kernel.raise ::NameError.new("undefined local variable or method '#{name}' for #{description}", name, receiver: self) if variable
    text = ::CRubyCoreMessages.defined_for?(self, name) ? "super: no superclass method '#{name}' for #{description}" : "undefined method '#{name}' for #{description}"
    ::Kernel.raise ::NoMethodError.new(text, name, args, receiver: self)
  end
end

class Hash
  alias __element []
  alias __element? key?

  def fetch(*args)
    unless args.size == 1 || args.size == 2
      raise ArgumentError, "wrong number of arguments (given #{args.size}, expected 1..2)"
    end
    key = args[0]
    return __element(key) if __element?(key)
    if block_given?
      warn("#{caller(0, 1).first.to_s[/\A.*?:\d+/]}: warning: block supersedes default value argument") if args.size == 2
      return yield(key)
    end
    return args[1] if args.size == 2
    raise KeyError.new("key not found: #{key.inspect}", receiver: self, key:)
  end
end

module Kernel
  alias __warn warn

  module_function def warn(*messages, uplevel: nil, category: nil)
    return if $VERBOSE.nil?
    if uplevel
      raise ArgumentError, "negative level (#{uplevel})" if uplevel.to_int < 0
      location = caller(uplevel.to_int, 1)&.first
      messages = ["#{location[/\A.*?:\d+/]}: warning: #{messages.flatten.join("\n")}"] if location && !messages.empty?
    end
    __warn(*messages, category:)
  end
end

module CRubyCoreDig
  def dig(key, *rest)
    value = self[key]
    return value if rest.empty? || value.nil?
    raise TypeError, "#{value.class} does not have #dig method" unless value.respond_to?(:dig)
    value.dig(*rest)
  end
end

[Array, Hash, Struct].each { |klass| klass.define_method(:dig, CRubyCoreDig.instance_method(:dig)) }

module Kernel
  def display(port = $stdout)
    port.write(self)
    nil
  end
end

module Comparable
  def <(other) = (self <=> other || CRubyCoreMessages.not_comparable(self, other)) < 0
  def <=(other) = (self <=> other || CRubyCoreMessages.not_comparable(self, other)) <= 0
  def >(other) = (self <=> other || CRubyCoreMessages.not_comparable(self, other)) > 0
  def >=(other) = (self <=> other || CRubyCoreMessages.not_comparable(self, other)) >= 0
end

class Struct
  def self.__new_with_keywords(arguments, keywords, &) = new(*arguments, **keywords, &)
end
