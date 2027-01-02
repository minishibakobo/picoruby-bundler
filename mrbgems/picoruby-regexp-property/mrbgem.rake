MRuby::Gem::Specification.new('picoruby-regexp-property') do |spec|
  spec.license = 'MIT'
  spec.author  = 'minishibakobo'
  spec.summary = 'Every character property of CRuby for \p{...} of Regexp (mruby VM only)'

  spec.add_dependency 'picoruby-regexp'
  spec.add_dependency 'picoruby-regexp-ext'

  spec.cc.include_paths << "#{dir}/vendor"
  spec.cc.include_paths << "#{MRUBY_ROOT}/mrbgems/picoruby-regexp/lib"
end
