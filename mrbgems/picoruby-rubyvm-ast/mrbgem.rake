MRuby::Gem::Specification.new("picoruby-rubyvm-ast") do |spec|
  spec.license = "MIT"
  spec.author = "minishibakobo"
  spec.summary = "RubyVM::AbstractSyntaxTree that says it can do nothing, on a VM without RubyVM"

  spec.add_dependency "picoruby-mruby"
end
