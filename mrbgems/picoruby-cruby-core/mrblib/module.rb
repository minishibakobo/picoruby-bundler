class Module
  alias_method :__append_features_engine, :append_features
  alias_method :__extend_object_engine, :extend_object
  alias_method :__const_get_engine, :const_get
  alias_method :__const_defined_engine, :const_defined?

  def const_get(name, inherit = true)
    return __const_get_engine(name, inherit) unless String === name
    mod, path = __const_path(name)
    mod.__const_get_engine(path, inherit)
  end

  def const_defined?(name, inherit = true)
    return __const_defined_engine(name, inherit) unless String === name
    mod, path = __const_path(name)
    mod.__const_defined_engine(path, inherit)
  end

  private

  def append_features(base)
    return __append_features_engine(base) unless Class === base && base.singleton_class?
    __extend_object_engine(base.attached_object)
    self
  end

  def __const_path(name)
    mod = self
    path = name
    if path.size > 2 && path.start_with?("::")
      mod = Object
      path = path[2..]
    end
    if path.empty? || path.split("::", -1).any? { it.empty? || it.include?(":") }
      raise NameError.new("wrong constant name #{name}", name)
    end
    [mod, path]
  end
end

module CRubyCoreModuleSubclass
  INITIALIZE = Module.instance_method(:initialize)

  def new(...)
    mod = allocate
    INITIALIZE.bind_call(mod)
    mod.__send__(:initialize, ...)
    mod
  end
end

def Class.allocate = raise(TypeError, "allocator undefined for Class")

class Module
  def self.inherited(subclass)
    super
    subclass.extend(CRubyCoreModuleSubclass) if subclass.superclass == Module
  end
end
