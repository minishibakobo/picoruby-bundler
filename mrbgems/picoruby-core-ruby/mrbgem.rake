MRuby::Gem::Specification.new('picoruby-core-ruby') do |spec|
  spec.license = 'Ruby'
  spec.author  = 'minishibakobo'
  spec.summary = 'Core methods that CRuby itself writes in Ruby, where PicoRuby has none'

  spec.add_dependency 'picoruby-mruby'
end
