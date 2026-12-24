MRuby::Gem::Specification.new('picoruby-gem-engines') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'What gems that ask for RUBY_ENGINE need to take the Ruby code they have'

  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
end
