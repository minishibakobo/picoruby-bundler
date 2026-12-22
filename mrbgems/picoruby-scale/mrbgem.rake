MRuby::Gem::Specification.new('picoruby-scale') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = "The symbol lookup, Class#subclasses and the load path search of require, for programs with tens of thousands of symbols, hundreds of thousands of objects and hundreds of load paths"

  spec.add_dependency 'mruby-class-ext'
  spec.add_dependency 'mruby-io'
  spec.add_dependency 'picoruby-require'

  replaced = objfile("#{build.build_dir}/mrbgems/picoruby-mruby/lib/mruby/src/symbol")
  build.libmruby_objs.delete(replaced) or abort "picoruby-scale: #{replaced} is not in the build"
  cc.include_paths << "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/src"
end
