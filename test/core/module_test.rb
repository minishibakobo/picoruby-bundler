require_relative "check"

module ModuleTestPlain
  def hi = :plain
end

module ModuleTestCustom
  def self.append_features(base)
    super
  end

  def hi = :custom
end

module ModuleTestConcern
  def self.append_features(base)
    (@bases ||= []) << base.inspect
    super
  end

  def self.bases = @bases

  def concern = :concern
end

module ModuleTestOwner
  class << self
    include ModuleTestConcern
  end
end

module ModuleTestOuter
  module Inner
    X = 1
  end
  Y = 2
end

[ModuleTestPlain, ModuleTestCustom].each do |mod|
  check("Module#append_features #{mod} into the singleton class of a class", mod == ModuleTestPlain ? :plain : :custom) do
    owner = Class.new
    owner.singleton_class.include(mod)
    owner.hi
  end
  check("Module#append_features #{mod} into the singleton class of a module", mod == ModuleTestPlain ? :plain : :custom) do
    owner = Module.new
    owner.singleton_class.include(mod)
    owner.hi
  end
  check("Module#append_features #{mod} into the singleton class of an object", mod == ModuleTestPlain ? :plain : :custom) do
    owner = Object.new
    owner.singleton_class.include(mod)
    owner.hi
  end
end
check("Module#append_features in class << self", [:concern, true, false]) { [ModuleTestOwner.concern, ModuleTestOwner.singleton_class.include?(ModuleTestConcern), ModuleTestOwner.respond_to?(:hi)] }
check("Module#append_features base", ["#<Class:ModuleTestOwner>"]) { ModuleTestConcern.bases }
check("Module#append_features into a class", [:custom, true]) do
  klass = Class.new { include ModuleTestCustom }
  [klass.new.hi, klass.include?(ModuleTestCustom)]
end
check("Module#append_features returns", [ModuleTestPlain, ModuleTestPlain]) do
  [ModuleTestPlain.send(:append_features, Class.new), ModuleTestPlain.send(:append_features, Object.new.singleton_class)]
end
check_raises("Module#append_features of a non-module", TypeError) { ModuleTestPlain.send(:append_features, 1) }

["ModuleTestOuter", "::ModuleTestOuter", "::ModuleTestOuter::Inner", "::ModuleTestOuter::Inner::X", "ModuleTestOuter::Y", "::String"].each do |name|
  check("Module#const_get #{name}", [true, true]) { [Object.const_get(name) == eval(name), Object.const_defined?(name)] }
end
check("Module#const_get from a module with a leading ::", [2, ModuleTestOuter::Inner]) { [ModuleTestOuter.const_get("::ModuleTestOuter::Y"), ModuleTestOuter::Inner.const_get("::ModuleTestOuter::Inner")] }
check("Module#const_get without inherit", [ModuleTestOuter::Inner, 1]) { [ModuleTestOuter.const_get("Inner", false), ModuleTestOuter.const_get("::ModuleTestOuter::Inner::X", false)] }
["", "::", "ModuleTestOuter::", "::ModuleTestOuter::::Inner", "ModuleTestOuter:Inner", ":ModuleTestOuter", "ModuleTestOuter::Inner::"].each do |name|
  check_raises("Module#const_get #{name.inspect}", NameError, "wrong constant name #{name}") { Object.const_get(name) }
  check_raises("Module#const_defined? #{name.inspect}", NameError, "wrong constant name #{name}") { Object.const_defined?(name) }
end
check_raises("Module#const_get ::ModuleTestOuter::Nope", NameError, "uninitialized constant ModuleTestOuter::Nope") { Object.const_get("::ModuleTestOuter::Nope") }
check_raises("Module#const_get ModuleTestOuter::Inner::X::Z", TypeError, "ModuleTestOuter::Inner::X::Z does not refer to class/module") { Object.const_get("ModuleTestOuter::Inner::X::Z") }
check("Module#const_defined? of a missing path", [false, false]) { [Object.const_defined?("::ModuleTestOuter::Nope"), Object.const_defined?("ModuleTestOuter::Inner::Nope")] }
check("Module#const_get with a Symbol", ModuleTestOuter) { Object.const_get(:ModuleTestOuter) }

class ModuleWithoutSuper < Module
  def initialize(name) = @name = name
  def add(name) = define_method(name) { name }
end

check("Module.new of a subclass whose initialize calls no super", :later) { mod = ModuleWithoutSuper.new("m"); host = Class.new { include mod }; mod.add(:later); host.new.later }

check_raises("Class.allocate", TypeError, "allocator undefined for Class") { Class.allocate }

check_finish
