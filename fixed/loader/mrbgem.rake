MRuby::Gem::Specification.new("cruby-loader") do |spec|
  spec.license = "MIT"
  spec.authors = "minishibakobo"
  spec.linker.libraries << "dl"
end
