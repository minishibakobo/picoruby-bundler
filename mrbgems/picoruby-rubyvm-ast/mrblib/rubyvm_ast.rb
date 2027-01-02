class RubyVM
  module AbstractSyntaxTree
  end
end

class Object
  entry = remove_const(:RubyVM)

  define_singleton_method(:const_missing) do |name|
    name == :RubyVM ? entry : super(name)
  end
end
