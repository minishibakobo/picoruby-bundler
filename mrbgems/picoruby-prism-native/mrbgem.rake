MRuby::Gem::Specification.new('picoruby-prism-native') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'PrismNative, the serialization functions of the Prism built into mruby-compiler, SyntaxError with the message of Prism, and aliases of global variables'

  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'picoruby-sandbox'
  spec.add_dependency 'picoruby-prism'
  spec.add_dependency 'picoruby-cruby-core', gemdir: File.expand_path('../picoruby-cruby-core', __dir__)

  spec.rbfiles = %w[syntax_error global_alias ripper].map { |name| "#{dir}/mrblib/#{name}.rb" }

  compiler = build.gems['mruby-compiler']
  cc.include_paths << "#{compiler.dir}/lib/prism/include"
  cc.include_paths << "#{build.build_root}/prism/include"
end
