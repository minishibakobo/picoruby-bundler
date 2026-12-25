MRuby::Gem::Specification.new('picoruby-scale') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "Class#subclasses and the load path search of require, for programs with hundreds of thousands of objects and hundreds of load paths"

  spec.add_dependency 'mruby-class-ext'
  spec.add_dependency 'mruby-io'
  spec.add_dependency 'picoruby-require'
end
