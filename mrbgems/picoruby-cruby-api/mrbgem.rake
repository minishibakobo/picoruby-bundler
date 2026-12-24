MRuby::Gem::Specification.new('picoruby-cruby-api') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "The part of CRuby's C API that the C extensions of gems built into PicoRuby call, on mruby"

  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)
end
