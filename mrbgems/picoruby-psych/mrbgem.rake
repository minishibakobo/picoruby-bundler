MRuby::Gem::Specification.new('picoruby-psych') do |spec|
  spec.license = 'MIT'
  spec.author  = 'minishibakobo'
  spec.summary = 'psych.so of CRuby over libyaml, for the psych library in Ruby of CRuby (mruby VM only)'

  spec.require_name = 'psych.so'

  spec.add_dependency 'picoruby-mruby'
  spec.add_dependency 'picoruby-yaml'

  build.linker.libraries << 'yaml'
end
