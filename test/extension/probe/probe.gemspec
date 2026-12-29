Gem::Specification.new("probe", "1.0.0") do |spec|
  spec.summary = spec.author = "The functions of the C API that no gem of the other tests calls"
  spec.files = Dir.glob("{lib,ext}/**/*", base: __dir__)
  spec.extensions = ["ext/probe/extconf.rb"]
end
